#!/usr/bin/env bash
# Phase 2 Fraymus: enable observations + auto-consolidation + Knowledge Pages.
#
# Run ONLY after day-one retain→recall is proven (`./verify-fraymus.sh` PASS).
# Observations are heavy on local Ollama — keep HINDSIGHT_API_LLM_MAX_CONCURRENT=1.
#
# Steps:
#   1. Recreate Hindsight with HINDSIGHT_API_ENABLE_OBSERVATIONS=true
#   2. PATCH bank config (enable_observations + enable_auto_consolidation)
#   3. Re-import Personal Assistant template with observations on (missions/MMs)
#   4. Optionally merge consolidation client overlays
#   5. Seed Knowledge Pages
#   6. Optionally POST /consolidate (kick an immediate run)
#
# Usage:
#   ./docker/docker-compose/ollama/enable-consolidation.sh
#   ./... --host-ollama
#   ./... --update-clients --consolidate
#   ./... --no-recreate   # bank/API already flipped; only patch + seed + clients

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HINDSIGHT_API_URL="${HINDSIGHT_API_URL:-http://localhost:8888}"
BANK_ID="${BANK_ID:-fraymus}"
COMPOSE_FILE="${COMPOSE_FILE:-${SCRIPT_DIR}/docker-compose.yaml}"
RECREATE=1
UPDATE_CLIENTS=0
TRIGGER_CONSOLIDATE=0
SEED_PAGES=1
WAIT_SECONDS="${WAIT_SECONDS:-180}"

usage() {
  sed -n '2,24p' "$0"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --host-ollama)
      COMPOSE_FILE="${SCRIPT_DIR}/docker-compose.host-ollama.yaml"
      shift
      ;;
    --compose-file)
      shift
      [[ $# -gt 0 ]] || { echo "--compose-file needs a path" >&2; exit 2; }
      COMPOSE_FILE="$1"
      shift
      ;;
    --no-recreate) RECREATE=0; shift ;;
    --update-clients) UPDATE_CLIENTS=1; shift ;;
    --consolidate) TRIGGER_CONSOLIDATE=1; shift ;;
    --skip-pages) SEED_PAGES=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required" >&2
  exit 1
fi

echo "=== Fraymus enable-consolidation ==="
echo "API:     ${HINDSIGHT_API_URL}"
echo "Bank:    ${BANK_ID}"
echo "Compose: ${COMPOSE_FILE}"
echo

if [[ "${RECREATE}" -eq 1 ]]; then
  if ! command -v docker >/dev/null 2>&1; then
    echo "docker not found — cannot recreate. Re-run with --no-recreate after setting" >&2
    echo "  HINDSIGHT_API_ENABLE_OBSERVATIONS=true on the Hindsight container." >&2
    exit 1
  fi
  echo "Recreating stack with HINDSIGHT_API_ENABLE_OBSERVATIONS=true ..."
  export HINDSIGHT_API_ENABLE_OBSERVATIONS=true
  # Keep auto-consolidation on at the server default unless the operator overrode it.
  export HINDSIGHT_API_ENABLE_AUTO_CONSOLIDATION="${HINDSIGHT_API_ENABLE_AUTO_CONSOLIDATION:-true}"
  docker compose -f "${COMPOSE_FILE}" up -d
fi

echo "Waiting for ${HINDSIGHT_API_URL}/health (up to ${WAIT_SECONDS}s)..."
deadline=$((SECONDS + WAIT_SECONDS))
until curl -fsS --max-time 5 "${HINDSIGHT_API_URL}/health" >/dev/null 2>&1; do
  if (( SECONDS >= deadline )); then
    echo "Timed out waiting for health" >&2
    exit 1
  fi
  sleep 2
done
echo "OK  health"

echo "PATCH bank config: enable_observations + enable_auto_consolidation"
PATCH_CODE="$(
  curl -sS -o /tmp/fraymus-bank-config.json -w '%{http_code}' \
    -X PATCH "${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}/config" \
    -H "Content-Type: application/json" \
    -d '{"updates":{"enable_observations":true,"enable_auto_consolidation":true}}'
)"
if [[ "${PATCH_CODE}" != "200" ]]; then
  echo "FAIL: bank config PATCH HTTP ${PATCH_CODE}" >&2
  cat /tmp/fraymus-bank-config.json >&2 || true
  echo "Hint: run bootstrap-fraymus-bank.sh first if the bank does not exist." >&2
  exit 1
fi
echo "OK  bank config patched"

echo "Re-importing Personal Assistant template with observations ON..."
ENABLE_OBSERVATIONS=true "${SCRIPT_DIR}/bootstrap-fraymus-bank.sh"

if [[ "${SEED_PAGES}" -eq 1 ]]; then
  echo "Seeding Knowledge Pages..."
  "${SCRIPT_DIR}/seed-knowledge-pages.sh"
fi

if [[ "${TRIGGER_CONSOLIDATE}" -eq 1 ]]; then
  echo "Triggering consolidation (async — watch Operations in the control plane)..."
  CONS_CODE="$(
    curl -sS -o /tmp/fraymus-consolidate.json -w '%{http_code}' \
      -X POST "${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}/consolidate" \
      -H "Content-Type: application/json" \
      -d '{}'
  )"
  if [[ "${CONS_CODE}" != "200" && "${CONS_CODE}" != "202" ]]; then
    echo "WARN: consolidate HTTP ${CONS_CODE}" >&2
    cat /tmp/fraymus-consolidate.json >&2 || true
  else
    echo "OK  consolidate accepted (HTTP ${CONS_CODE})"
    python3 - <<'PY'
import json
from pathlib import Path
p = Path("/tmp/fraymus-consolidate.json")
if p.exists() and p.read_text().strip():
    try:
        data = json.loads(p.read_text())
    except json.JSONDecodeError:
        print(p.read_text()[:500])
    else:
        print(json.dumps(data, indent=2)[:1000])
PY
  fi
fi

if [[ "${UPDATE_CLIENTS}" -eq 1 ]]; then
  echo "Updating client configs for observation-aware recall..."
  "${SCRIPT_DIR}/install-clients.sh" --consolidation || {
    echo "WARN: one or more client updates failed — merge examples/*.consolidation.json manually." >&2
  }
fi

echo
echo "Consolidation path enabled for bank '${BANK_ID}'."
echo "  Control plane: ${HINDSIGHT_API_URL/8888/9999}  → bank ${BANK_ID}"
echo "    • Bank Config: enable_observations / enable_auto_consolidation"
echo "    • Pages: Knowledge Pages + mental models (refresh after consolidation)"
echo "    • Operations: consolidation / page refresh jobs"
echo
echo "Expect slower retains (LLM_MAX_CONCURRENT=1 + observation pass)."
echo "If clients were not updated: ./install-clients.sh --consolidation"
echo "Manual consolidate: curl -X POST ${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}/consolidate -H 'Content-Type: application/json' -d '{}'"
