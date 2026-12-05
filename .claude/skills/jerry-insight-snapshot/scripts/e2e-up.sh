#!/usr/bin/env bash
# Brings up a clean local stack with no agent, for capturing analyzer fixtures from a real cluster: fresh Docker infra,
# warm-up, build, the insecure backend and cloud-ui. It then writes a filled-in copy of the agent config of the chosen
# kind (docker-compose/metricbeat-ech.yml or metricbeat-ccm.yml) and prints the command to run your own metricbeat with it.
# Both kinds only create the account here: the indexer registers the resource when your metricbeat's first data arrives
# (as DEPLOYMENT for ECH, from the config's orchestrator.resource.type; as CCM when the resource type is missing).
#
# Steps:
#   1. Check:   warn if /etc/hosts has no `kafka` entry; make docker-check.
#   2. Wipe:    docker compose down, then up (with COMPOSE_OVERRIDE on top of infra.yml when set, e.g. a node's heap or
#               roles); wait for the AutoOps ES and the monitored cluster.
#   3. Prepare: make warm-up; mvn clean install -DskipTests (skipped with SKIP_BUILD=1).
#   4. Start:   StartService --insecure and cloud-ui (npm run dev, loopback only) in the background.
#   5. Account: register-organization; the token comes from the response. No agent is started.
#   6. Config:  write $OUT_DIR/metricbeat-$KIND.yml with the cluster address, token and organization id filled in,
#               and $OUT_DIR/metricbeat.env with the resource id (read by scripts/e2e-metricbeat.sh).
#   7. Output:  pids, logs, stop commands, the UI link and the metricbeat command.
#
# WARNING: this WIPES ALL LOCAL DATA. It runs `docker compose down` then `up`, and the infra has no volumes:
# every Postgres row, Kafka topic and Elasticsearch index (AutoOps and customer clusters) is deleted.
#
# The backend and cloud-ui keep running after this script exits (Ctrl-C does not stop them); the stop commands are printed.
#
# Usage: [KIND=ech|ccm] [ES_HOST=http://localhost:9210] [RESOURCE_ID=<32 chars>] [SKIP_BUILD=1] [OUT_DIR=<dir>] [CLOUD_UI_DIR=../cloud-ui/autoops]
#        [COMPOSE_OVERRIDE=<compose file>] scripts/e2e-up.sh
set -euo pipefail
set -m   # every background job gets its own process group: Ctrl-C here does not reach it, and `kill -- -<pid>` stops its whole tree

KIND="${KIND:-ech}"
case "$KIND" in
  ech) RID="${RESOURCE_ID:-cafebabe0000000000000000cafebabe}"; UI_PATH="deployments/$RID/deployment" ;;
  ccm) RID="${RESOURCE_ID:-ccmlocal0000000000000000000000a1}"; UI_PATH="clusters/$RID/overview" ;;
  *) echo "e2e-up: KIND must be ech or ccm (got '$KIND')" >&2; exit 1 ;;
esac
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
COMPOSE=(docker compose -f docker-compose/infra.yml)
if [[ -n "${COMPOSE_OVERRIDE:-}" ]]; then
  [[ -f "$COMPOSE_OVERRIDE" ]] || { echo "e2e-up: COMPOSE_OVERRIDE file not found: $COMPOSE_OVERRIDE" >&2; exit 1; }
  COMPOSE+=(-f "$(cd "$(dirname "$COMPOSE_OVERRIDE")" && pwd)/$(basename "$COMPOSE_OVERRIDE")")
fi
ES_HOST="${ES_HOST:-http://localhost:9210}"
CLOUD_UI_DIR="${CLOUD_UI_DIR:-$ROOT/../cloud-ui/autoops}"
ORG_ID=1003499231
OUT_DIR="${OUT_DIR:-/tmp/autoops-e2e-$KIND}"
CONFIG="$OUT_DIR/metricbeat-$KIND.yml"
cd "$ROOT"
mkdir -p "$OUT_DIR"
rm -rf "$OUT_DIR/metricbeat-data"

wait_for() { # wait_for <description> <command...>
  local what=$1; shift
  for _ in $(seq 1 100); do "$@" >/dev/null 2>&1 && return; sleep 3; done
  echo "e2e-up: timed out waiting for $what" >&2; exit 1
}

grep -Eq '^[^#]*[[:space:]]kafka([[:space:]]|$)' /etc/hosts || echo "e2e-up: WARNING: add '127.0.0.1 kafka' to /etc/hosts, or metricbeat on the host cannot publish" >&2
make docker-check
"${COMPOSE[@]}" down --remove-orphans   # --remove-orphans: nodes an earlier override added are not in this run's files
"${COMPOSE[@]}" up -d
wait_for "Elasticsearch" curl -fsS "http://localhost:9200/_cluster/health?wait_for_status=yellow&timeout=1s"
wait_for "the monitored cluster at $ES_HOST" curl -fsS "$ES_HOST/_cluster/health?wait_for_status=yellow&timeout=1s"
make warm-up
[[ -n "${SKIP_BUILD:-}" ]] || mvn clean install -DskipTests

MAVEN_OPTS="${MAVEN_OPTS:-} -XX:-OmitStackTraceInFastThrow -Duser.timezone=UTC" nohup \
  mvn exec:java -pl start -Dexec.mainClass=co.elastic.autoops.start.StartService -Dexec.args=--insecure \
  </dev/null > "$OUT_DIR/backend.log" 2>&1 &
BACKEND_PID=$!
# Not `make ui-local`: cloud-ui's vite config sets server.host=true, which would expose this unauthenticated stack to the network.
[[ -d "$CLOUD_UI_DIR/node_modules" ]] || { echo "e2e-up: cloud-ui with dependencies not found at $CLOUD_UI_DIR (see make ui-local)" >&2; exit 1; }
(cd "$CLOUD_UI_DIR" && exec nohup npm run dev -- --host 127.0.0.1 </dev/null > "$OUT_DIR/ui.log" 2>&1) &
UI_PID=$!

# The first 200 from register-organization doubles as the backend readiness check; only that call creates the account.
TOKEN=""
for _ in $(seq 1 200); do
  TOKEN=$(curl -fsS -X POST http://localhost:5580/accounts/register-organization -H 'Content-Type: application/json' \
    -d "{\"organizationId\":\"$ORG_ID\",\"organizationName\":\"E2E-$KIND-${USER:-local}-$(date +%s)\"}" 2>/dev/null | jq -r '.token // empty') && [[ -n "$TOKEN" ]] && break
  sleep 3
done
[[ -n "$TOKEN" ]] || { echo "e2e-up: the backend did not come up, see $OUT_DIR/backend.log" >&2; exit 1; }

python3 -c '
import sys
es_host, token, org_id = sys.argv[1:]
sys.stdout.write(sys.stdin.read().replace("${ES_HOST}", es_host).replace("${AUTOOPS_TOKEN}", token).replace("${ORGANIZATION_ID}", org_id))
' "$ES_HOST" "$TOKEN" "$ORG_ID" < "docker-compose/metricbeat-$KIND.yml" > "$CONFIG"
echo "AUTOOPS_RESOURCE_ID=$RID" > "$OUT_DIR/metricbeat.env"

cat <<EOF

  Kind:     $KIND (resource id $RID)
  Override: ${COMPOSE_OVERRIDE:-none}
  Backend:  pid $BACKEND_PID, log $OUT_DIR/backend.log, stop with: kill -- -$BACKEND_PID
  cloud-ui: pid $UI_PID, log $OUT_DIR/ui.log, stop with: kill -- -$UI_PID
  UI:       https://local.console.qa.cld.elstc.co:5173/regions/aws-us-east-1/organizations/$ORG_ID/$UI_PATH
  Config:   $CONFIG

  Run metricbeat (AUTOOPS_RESOURCE_ID is read from the environment only, never from the config):
    AUTOOPS_RESOURCE_ID=$RID metricbeat -e -c $CONFIG --path.data $OUT_DIR/metricbeat-data
EOF
