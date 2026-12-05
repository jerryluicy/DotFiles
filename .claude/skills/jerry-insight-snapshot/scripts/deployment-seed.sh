#!/usr/bin/env bash
# Seeds local ES with deployment metricbeat data for FE/BE testing.
#
# Invoked automatically (backgrounded) by `make ech-local`: it waits for the
# backend to finish starting, then seeds. Can also be run standalone once the
# backend is up: make ech-seed
#
# Usage: [ECH_RESOURCE_ID=<32hex>] scripts/deployment-seed.sh
#
# Flow:
#   1. Register an organization with the insecure principal's org ID and capture the token.
#   2. Start the autoops-agent-deployment Docker container.
#   3. Print the ready URL.
#   4. Poll until the first documents land in ES.
#
# Requires: curl, jq, docker, python3

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# Every Docker command below (run, rm -f) must hit the local daemon, never a remote context or DOCKER_HOST.
[[ -z "${DOCKER_HOST:-}" || "${DOCKER_HOST}" == unix://* ]] || { echo "deployment-seed: DOCKER_HOST=$DOCKER_HOST is not a local socket; refusing to use a remote Docker daemon" >&2; exit 1; }
DOCKER_CTX_HOST=$(docker context inspect --format '{{.Endpoints.docker.Host}}' 2>/dev/null) || { echo "deployment-seed: cannot read the active Docker context; refusing to use Docker" >&2; exit 1; }
[[ "$DOCKER_CTX_HOST" == unix://* ]] || { echo "deployment-seed: the active Docker context points at $DOCKER_CTX_HOST, not a local socket; refusing to use it" >&2; exit 1; }

RID="${ECH_RESOURCE_ID:-cafebabe0000000000000000cafebabe}"
GATEWAY_URL="http://localhost:5540"
USER_MANAGEMENT_URL="http://localhost:5580"
ES_URL="http://localhost:9200"
METRICBEAT_IMAGE="docker.elastic.co/beats/metricbeat:9.4.8@sha256:d62425ebd145460c71d5956a136282173abad6458b0e96170d02376083c3aaaa"   # pinned by digest
CONTAINER_NAME="autoops-agent-deployment"
NETWORK="docker-compose_localenv"
READY_URL="https://local.console.qa.cld.elstc.co:5173/regions/aws-us-east-1/organizations/1003499231/deployments/${RID}/deployment"
MAX_WAIT=120
BACKEND_MAX_WAIT=300

# ── Step 1: wait for backend, then create account ─────────────────────────────
# ECH must use the insecure principal's org ID (1003499231) so the FE can find the cluster.
# Retry register-organization until it returns 200. This doubles as the readiness
# gate (the backend is still coming up under the foreground mvn) and the
# account-creation call — only the first 200 actually creates an account.
echo "deployment-seed: waiting for backend, then creating account ..."
EPOCH_MILLIS=$(python3 -c 'import time; print(int(time.time() * 1000))')
USERNAME="${USER:-$(id -un)}"
BODY_FILE=$(mktemp -t deployment-seed.XXXXXX)
trap 'rm -f "$BODY_FILE"' EXIT
TOKEN=""
ELAPSED=0
while true; do
    HTTP_CODE=$(curl -sS -o "$BODY_FILE" -w '%{http_code}' \
        -X POST "${USER_MANAGEMENT_URL}/accounts/register-organization" \
        -H 'Content-Type: application/json' \
        -d "{\"organizationId\":\"1003499231\",\"organizationName\":\"Deployment-Local-${USERNAME}-${EPOCH_MILLIS}\"}" \
        2>/dev/null) || HTTP_CODE="000"
    if [[ "$HTTP_CODE" == "200" || "$HTTP_CODE" == "201" ]]; then
        TOKEN=$(jq -r '.token // empty' "$BODY_FILE")
        [[ -n "$TOKEN" ]] && break
    fi
    if [[ $ELAPSED -ge $BACKEND_MAX_WAIT ]]; then
        echo "deployment-seed: backend not ready after ${BACKEND_MAX_WAIT}s (last HTTP ${HTTP_CODE})" >&2
        cat "$BODY_FILE" >&2
        exit 1
    fi
    sleep 3
    ELAPSED=$((ELAPSED + 3))
done
echo "deployment-seed: token acquired."

# ── Step 2: start the metricbeat agent ───────────────────────────────────────
echo "deployment-seed: starting ${CONTAINER_NAME} ..."
docker rm -f "${CONTAINER_NAME}" 2>/dev/null || true
docker run -d \
    --name "${CONTAINER_NAME}" \
    --network "${NETWORK}" \
    -v "${SCRIPT_DIR}/../docker-compose/metricbeat-ech.yml:/usr/share/metricbeat/metricbeat.yml:ro" \
    -e ES_HOST=http://es-customer:9200 \
    -e AUTOOPS_TOKEN="${TOKEN}" \
    -e ORGANIZATION_ID="1003499231" \
    -e AUTOOPS_RESOURCE_ID="${RID}" \
    "${METRICBEAT_IMAGE}" >/dev/null
echo ""
echo "  ✓ Ready: ${READY_URL}"
echo ""
echo "deployment-seed: agent started. Waiting for first documents in ES ..."

# ── Step 3: wait for ES docs ─────────────────────────────────────────────────
ELAPSED=0
while true; do
    COUNT=$(curl -s -G "${ES_URL}/acc-*/_count" \
        --data-urlencode "q=orchestrator.resource.id:${RID}" 2>/dev/null \
        | jq -r '.count // 0' 2>/dev/null) || COUNT=0
    if [[ "$COUNT" -gt 0 ]]; then
        echo "deployment-seed: ${COUNT} document(s) indexed. Data is ready."
        break
    fi
    if [[ $ELAPSED -ge $MAX_WAIT ]]; then
        echo "deployment-seed: WARNING — no documents after ${MAX_WAIT}s. Check agent logs:" >&2
        echo "  docker logs ${CONTAINER_NAME}" >&2
        break
    fi
    sleep 5
    ELAPSED=$((ELAPSED + 5))
done
