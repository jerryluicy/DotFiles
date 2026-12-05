#!/usr/bin/env bash
# Builds metricbeat from an elastic/beats checkout and runs it in the foreground with the config scripts/e2e-up.sh wrote.
#
# Steps:
#   1. Check:  the config and resource id from e2e-up.sh exist in $OUT_DIR.
#   2. Clone:  elastic/beats into $BEATS_DIR, only when it is missing; an existing checkout (branch, local edits) is used as is.
#   3. Build:  go build in x-pack/metricbeat (autoops_es is x-pack only).
#   4. Run:    metricbeat -e with the config, a fresh data path under $OUT_DIR, and AUTOOPS_RESOURCE_ID in the environment.
#
# Metricbeat stops when this script exits: Ctrl-C, a closed terminal, or kill <script pid> (printed at start).
# Run scripts/e2e-up.sh with the same KIND first.
#
# Usage: [KIND=ech|ccm] [BEATS_DIR=../beats] [OUT_DIR=<dir>] scripts/e2e-metricbeat.sh
set -euo pipefail

KIND="${KIND:-ech}"
[[ "$KIND" == ech || "$KIND" == ccm ]] || { echo "e2e-metricbeat: KIND must be ech or ccm (got '$KIND')" >&2; exit 1; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BEATS_DIR="${BEATS_DIR:-$ROOT/../beats}"
OUT_DIR="${OUT_DIR:-/tmp/autoops-e2e-$KIND}"
CONFIG="$OUT_DIR/metricbeat-$KIND.yml"

[[ -f "$CONFIG" && -f "$OUT_DIR/metricbeat.env" ]] || { echo "e2e-metricbeat: no config in $OUT_DIR; run KIND=$KIND scripts/e2e-up.sh first" >&2; exit 1; }
# shellcheck source=/dev/null
. "$OUT_DIR/metricbeat.env"

[[ -d "$BEATS_DIR" ]] || git clone --depth 1 https://github.com/elastic/beats.git "$BEATS_DIR"
echo "e2e-metricbeat: building $BEATS_DIR/x-pack/metricbeat at $(git -C "$BEATS_DIR" rev-parse --short HEAD) ($(git -C "$BEATS_DIR" rev-parse --abbrev-ref HEAD))"
(cd "$BEATS_DIR/x-pack/metricbeat" && go build -o metricbeat .)

rm -rf "$OUT_DIR/metricbeat-data"
echo "e2e-metricbeat: running with $CONFIG (resource id $AUTOOPS_RESOURCE_ID); stop with Ctrl-C or: kill $$"
AUTOOPS_RESOURCE_ID="$AUTOOPS_RESOURCE_ID" "$BEATS_DIR/x-pack/metricbeat/metricbeat" -e -c "$CONFIG" --path.data "$OUT_DIR/metricbeat-data" &
MB_PID=$!
trap 'kill "$MB_PID" 2>/dev/null; wait "$MB_PID" 2>/dev/null; echo "e2e-metricbeat: metricbeat stopped" >&2' EXIT
trap 'exit 130' INT TERM HUP
wait "$MB_PID"
