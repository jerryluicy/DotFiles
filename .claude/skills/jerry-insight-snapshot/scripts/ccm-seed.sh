#!/usr/bin/env bash
# Seeds local ES with CCM (Cloud Connected Mode / self-managed) metricbeat data for FE/BE testing.
#
# Invoked automatically (backgrounded) by `make ccm-local`: it waits for the
# backend to finish starting, creates an account, starts metricbeat, prints
# the ready URL, and polls ES. Can also be run standalone once the backend is up:
#   make ccm-seed
#
# Usage: [CCM_RESOURCE_ID=<32hex>] scripts/ccm-seed.sh
#
# Note: this uses the same lazy auto-register path as serverless-seed.sh —
# register-organization only. The agent's metricbeat config intentionally omits
# orchestrator.resource.type, matching real CCM agents: ResourceHelper.extractResourceType
# treats a missing/blank resource type as CCM (indexer/.../ResourceHelper.java). The cluster
# is auto-appended as ResourceType.CCM when the indexer first sees data for this resourceId
# (see indexer/.../IndexingStream.java -> AppendClusterService.appendNewCluster).
#
# There is also an older, now-deprecated temp-resource-id handshake flow
# (docker-compose/metricbeat-cloud-connect.yml, InstallationWizardResource#
# createTemporalResource, tracked for removal in #5853) that real production
# CCM onboarding currently uses via the OTel-agent install wizard. Its ITest
# (CloudConnectedIndexerITest) is @Disabled, so it was NOT used as the basis
# for this script — this script exercises the same ResourceType.CCM registration
# and analyzer code paths through the simpler, already-working lazy-register flow.
#
# Requires: curl, jq, docker, python3

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

RID="${CCM_RESOURCE_ID:-c3c3c3c30000000000000000c3c3c3c3}"
USER_MANAGEMENT_URL="http://localhost:5580"
ES_URL="http://localhost:9200"
METRICBEAT_IMAGE="docker.elastic.co/beats/metricbeat:9.4.8@sha256:d62425ebd145460c71d5956a136282173abad6458b0e96170d02376083c3aaaa"   # pinned by digest
CONTAINER_NAME="autoops-agent-ccm"
NETWORK="docker-compose_localenv"
# Verified against the actual frontend (not ResourceType.CCM.getLink(), which uses the
# unrelated "connected-clusters/<resourceId>" path for a different, non-region/org-scoped link).
READY_URL="https://local.console.qa.cld.elstc.co:5173/regions/aws-us-east-1/organizations/1003499231/clusters/${RID}/overview"
MAX_WAIT=120
BACKEND_MAX_WAIT=300

# ── Step 1: wait for backend, then create account ─────────────────────────────
# CCM must use the insecure principal's org ID (1003499231) so the FE can find the account.
# Retry register-organization until it returns 200. This doubles as the readiness
# gate (the backend is still coming up under the foreground mvn) and the
# account-creation call — only the first 200 actually creates an account.
echo "ccm-seed: waiting for backend, then creating account ..."
EPOCH_MILLIS=$(python3 -c 'import time; print(int(time.time() * 1000))')
USERNAME="${USER:-$(id -un)}"
BODY_FILE=$(mktemp -t ccm-seed.XXXXXX)
trap 'rm -f "$BODY_FILE"' EXIT
TOKEN=""
ELAPSED=0
while true; do
    HTTP_CODE=$(curl -sS -o "$BODY_FILE" -w '%{http_code}' \
        -X POST "${USER_MANAGEMENT_URL}/accounts/register-organization" \
        -H 'Content-Type: application/json' \
        -d "{\"organizationId\":\"1003499231\",\"organizationName\":\"CCM-Local-${USERNAME}-${EPOCH_MILLIS}\"}" \
        2>/dev/null) || HTTP_CODE="000"
    if [[ "$HTTP_CODE" == "200" || "$HTTP_CODE" == "201" ]]; then
        TOKEN=$(jq -r '.token // empty' "$BODY_FILE")
        [[ -n "$TOKEN" ]] && break
    fi
    if [[ $ELAPSED -ge $BACKEND_MAX_WAIT ]]; then
        echo "ccm-seed: backend not ready after ${BACKEND_MAX_WAIT}s (last HTTP ${HTTP_CODE})" >&2
        cat "$BODY_FILE" >&2
        exit 1
    fi
    sleep 3
    ELAPSED=$((ELAPSED + 3))
done
echo "ccm-seed: token acquired."

ACCOUNT_ID=$(jq -r '.accountId // empty' "$BODY_FILE")
if [[ -n "$ACCOUNT_ID" && "$ACCOUNT_ID" != "1" ]]; then
    echo "ccm-seed: account_id=${ACCOUNT_ID} (not default 1); the ready URL only works if the insecure principal is set to this account." >&2
    exit 1
fi

# ── Step 2: start the metricbeat agent ───────────────────────────────────────
echo "ccm-seed: starting ${CONTAINER_NAME} ..."
docker rm -f "${CONTAINER_NAME}" 2>/dev/null || true
docker run -d \
    --name "${CONTAINER_NAME}" \
    --network "${NETWORK}" \
    -v "${SCRIPT_DIR}/../docker-compose/metricbeat-ccm.yml:/usr/share/metricbeat/metricbeat.yml:ro" \
    -e ES_HOST=http://es-customer:9200 \
    -e AUTOOPS_TOKEN="${TOKEN}" \
    -e AUTOOPS_RESOURCE_ID="${RID}" \
    "${METRICBEAT_IMAGE}" >/dev/null
echo ""
echo "  ✓ Ready: ${READY_URL}"
echo ""
echo "ccm-seed: agent started. Waiting for first documents in ES ..."

# ── Step 3: wait for ES docs ─────────────────────────────────────────────────
ELAPSED=0
while true; do
    COUNT=$(curl -s -G "${ES_URL}/acc-*/_count" \
        --data-urlencode "q=orchestrator.resource.id:${RID}" 2>/dev/null \
        | jq -r '.count // 0' 2>/dev/null) || COUNT=0
    if [[ "$COUNT" -gt 0 ]]; then
        echo "ccm-seed: ${COUNT} document(s) indexed. Data is ready."
        break
    fi
    if [[ $ELAPSED -ge $MAX_WAIT ]]; then
        echo "ccm-seed: WARNING — no documents after ${MAX_WAIT}s. Check agent logs:" >&2
        echo "  docker logs ${CONTAINER_NAME}" >&2
        break
    fi
    sleep 5
    ELAPSED=$((ELAPSED + 5))
done
