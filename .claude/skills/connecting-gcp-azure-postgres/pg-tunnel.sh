#!/usr/bin/env bash
# Tunnel localhost:<port> to the AutoOps Postgres behind a GCP/Azure hosted cluster via a jump pod.
#
#   pg-tunnel.sh <cluster> [local-port]   # forward (default 15432), reusing any running jump pod; Ctrl-C stops forwarding only
#   pg-tunnel.sh --down <cluster>         # delete your jump pod (the only way the script deletes it)
#   pg-tunnel.sh --list-clusters          # list clusters (and namespace) running user-management, i.e. the ones with Postgres
#   pg-tunnel.sh --get-cred <cluster>     # print the Postgres username and copy the password to the clipboard
#
# Prerequisite: `tsh login` to the Teleport proxy that owns <cluster> (staging for QA, production for prod).
set -euo pipefail

NS=autoops
POD="postgres-jump-${USER}"
SECRET=user-management-creds-postgres

die() { echo "ERROR: $*" >&2; exit 1; }
log() { echo "==> $*" >&2; }

usage() {
  sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
  exit 1
}

login() {
  log "Selecting cluster $1"
  tsh kube login "$1" >/dev/null || die "tsh kube login $1 failed — are you logged in to the right Teleport proxy?"
}

ensure_access() {
  if [[ "$(kubectl auth can-i create pods -n "$NS")" == yes &&
        "$(kubectl auth can-i create pods/portforward -n "$NS")" == yes ]]; then
    return
  fi
  log "Escalating with kubectl sudo --role cluster-admin (20 minutes)"
  kubectl sudo --role cluster-admin -y >/dev/null || die "kubectl sudo failed"
}

down() {
  login "$1"
  ensure_access
  kubectl -n "$NS" delete pod "$POD" --ignore-not-found
  kubectl -n "$NS" get pods -l "run=postgres-jump,owner=${USER}"
}

# Each job logs in with its own throwaway kubeconfig, so parallel logins don't race on the current
# context and the developer's kubeconfig is left untouched.
list_clusters_with_postgres() {
  # if it has user-management, then it has postgres
  # I think it always ends with -hosted, but let's not make that assumption
  tsh kube ls --format=json | jq -r '.[].kube_cluster_name' | xargs -P 16 -n 1 sh -c '
    kc=$(mktemp); trap "rm -f $kc" EXIT
    KUBECONFIG=$kc tsh kube login "$1" >/dev/null 2>&1 || { echo "$1: login failed" >&2; exit 0; }
    KUBECONFIG=$kc kubectl get svc -A --field-selector metadata.name=user-management \
      --no-headers --request-timeout=10s 2>/dev/null | awk -v c="$1" "{print c, \$1}"
  ' _ | sort
}

# Prints the username; the password only ever goes to the clipboard.
fetch_creds() {
  kubectl -n "$NS" get secret "$SECRET" -o jsonpath='{.data.username}' | base64 -d
  if command -v pbcopy >/dev/null; then
    kubectl -n "$NS" get secret "$SECRET" -o jsonpath='{.data.password}' | base64 -d | pbcopy
    log "Password copied to clipboard"
  else
    log "pbcopy not found; read the password with: kubectl -n $NS get secret $SECRET -o jsonpath='{.data.password}' | base64 -d"
  fi
}

get_cred() {
  login "$1"
  local user host
  user=$(fetch_creds)
  host=$(find_pg_host)
  echo "user=$user  database=postgres  host=${host:-unknown}  (password on clipboard)"
}

# The host is first looked up in the user-management logs (the JDBC URL at startup). That line rotates out of the
# logs, so fall back to the shared ConfigMaps that every service mounts at /etc/opex/conf: the host is
# `opster.databases.postgres.host` in region-config (region.conf). Only that one value is read and printed.
find_pg_host() {
  local host
  host=$(kubectl -n "$NS" logs deploy/autoops-user-management --tail=-1 2>/dev/null |
    grep -o -i -E 'jdbc:postgresql://[^:/ ?"]+' | head -1 | sed 's#.*://##' || true)
  if [[ -z "$host" ]]; then
    host=$(find_pg_host_from_config)
  fi
  echo "$host"
}

find_pg_host_from_config() {
  local cm
  for cm in region-config environment-config; do
    kubectl -n "$NS" get configmap "$cm" -o json 2>/dev/null | jq -r '.data // {} | .[]' 2>/dev/null |
      grep -o -E 'databases\.postgres\.host[[:space:]]*[:=][[:space:]]*"[^"]+"' | head -1 |
      sed -E 's/.*"([^"]+)"/\1/' || true
  done | head -1
}

create_pod() {
  local pg_host=$1
  sed -e "s|__PG_HOST__|${pg_host}|" -e "s|__USER__|${USER}|" -e "s|__POD__|${POD}|" <<'EOF' | kubectl -n "$NS" apply -f - >/dev/null
apiVersion: v1
kind: Pod
metadata:
  name: __POD__
  labels:
    run: postgres-jump
    owner: __USER__
spec:
  imagePullSecrets:
  - name: elastic-docker-registry
  affinity:
    nodeAffinity:
      requiredDuringSchedulingIgnoredDuringExecution:
        nodeSelectorTerms:
        - matchExpressions:
          - key: infra.k8s.elastic.co/hardware-profile
            operator: In
            values: ["general-purpose"]
          - key: infra.k8s.elastic.co/schedulable-for-hardware-profile
            operator: In
            values: ["true"]
  containers:
  - name: socat
    image: docker.elastic.co/opex/alpine/alpine:latest
    env:
    - name: PG_HOST
      value: "__PG_HOST__"
    command:
    - /bin/sh
    - -c
    - |
      apk update && apk add socat && \
      echo "Starting socat: listening on :5432 -> ${PG_HOST}:5432" && \
      socat tcp-listen:5432,fork,reuseaddr "tcp:${PG_HOST}:5432"
    volumeMounts:
    - mountPath: /ecp-internal-cas
      name: ecp-internal-cas
      readOnly: true
  volumes:
  - name: ecp-internal-cas
    configMap:
      name: ecp-internal-cas
  dnsPolicy: ClusterFirst
  restartPolicy: Always
EOF
}

wait_for_socat() {
  kubectl -n "$NS" wait --for=condition=Ready "pod/$POD" --timeout=180s >/dev/null ||
    die "jump pod not Ready — check: kubectl -n $NS describe pod $POD"
  for _ in $(seq 1 30); do
    kubectl -n "$NS" logs "$POD" 2>/dev/null | grep -q 'Starting socat' && return
    sleep 2
  done
  die "socat did not start — check: kubectl -n $NS logs $POD"
}

find_existing_jump_pod() {
  local running
  running=$(kubectl -n "$NS" get pods -l run=postgres-jump --field-selector=status.phase=Running \
    -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null || true)
  if grep -qx "$POD" <<<"$running"; then
    echo "$POD"
  else
    head -1 <<<"$running"
  fi
}

on_exit() {
  trap - INT TERM
  echo >&2
  log "Stopped forwarding. Jump pod $FWD_POD left running."
  [[ "$FWD_POD" == "$POD" ]] && log "Remove it with: $0 --down $CLUSTER"
  exit 0
}

up() {
  CLUSTER=$1
  local port=$2
  [[ "$port" =~ ^[0-9]+$ ]] || die "port must be a number: $port"
  if lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; then
    die "localhost:$port is already in use — pick another port"
  fi

  login "$CLUSTER"
  ensure_access

  FWD_POD=$(find_existing_jump_pod)
  if [[ -n "$FWD_POD" ]]; then
    log "Reusing running jump pod $FWD_POD (assuming it is set up correctly)"
  elif kubectl -n "$NS" get pod "$POD" >/dev/null 2>&1; then
    FWD_POD=$POD
    log "Jump pod $POD exists but is not Running yet; waiting for it"
    wait_for_socat
  else
    FWD_POD=$POD
    local pg_host
    pg_host=$(find_pg_host)
    [[ -n "$pg_host" ]] || die "could not find the Postgres host in autoops-user-management logs"
    log "Database host: $pg_host"
    log "Creating jump pod $POD"
    create_pod "$pg_host"
    wait_for_socat
  fi

  local user
  user=$(fetch_creds)

  cat >&2 <<EOF

Connect with:  host=localhost  port=$port  database=postgres  user=$user  (password on clipboard)
  or:          PGPASSWORD="\$(pbpaste)" psql -h localhost -p $port -U $user -d postgres

Forwarding localhost:$port -> $FWD_POD. Ctrl-C to stop (the jump pod is kept; use --down to delete it).
EOF

  trap on_exit INT TERM
  while true; do
    kubectl -n "$NS" port-forward --address 127.0.0.1 "pod/$FWD_POD" "$port:5432" >/dev/null || true
    log "port-forward dropped; reconnecting"
    ensure_access
    sleep 2
  done
}

case "${1:-}" in
  --down) [[ -n "${2:-}" ]] || usage; down "$2" ;;
  --list-clusters) list_clusters_with_postgres ;;
  --get-cred) [[ -n "${2:-}" ]] || usage; get_cred "$2" ;;
  ""|-h|--help) usage ;;
  *) up "$1" "${2:-15432}" ;;
esac
