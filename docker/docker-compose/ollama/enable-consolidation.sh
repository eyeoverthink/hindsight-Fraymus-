#!/usr/bin/env bash
# Phase 2 Fraymus: enable observations + auto-consolidation + Knowledge Pages.
#
# Run ONLY after day-one retain→recall is proven (`./verify-fraymus.sh` PASS).
# Observations are heavy on local Ollama — keep HINDSIGHT_API_LLM_MAX_CONCURRENT=1.
#
# Steps:
#   1. Persist observations=true in this directory's `.env` (so later `make up` keeps it)
#   2. Recreate Hindsight with HINDSIGHT_API_ENABLE_OBSERVATIONS=true
#   3. PATCH bank config (enable_observations + enable_auto_consolidation)
#   4. Re-import Personal Assistant template with observations on (missions/MMs)
#   5. Optionally merge consolidation client overlays
#   6. Seed Knowledge Pages
#   7. Optionally POST /consolidate (kick an immediate run)
#
# Usage:
#   ./docker/docker-compose/ollama/enable-consolidation.sh
#   ./... --host-ollama
#   ./... --update-clients --consolidate
#   ./... --no-recreate   # bank/API already flipped; only patch + seed + clients

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/fraymus-env.sh
source "${SCRIPT_DIR}/lib/fraymus-env.sh"

HINDSIGHT_API_URL="${HINDSIGHT_API_URL:-http://localhost:8888}"
BANK_ID="${BANK_ID:-fraymus}"
COMPOSE_FILE="${COMPOSE_FILE:-${SCRIPT_DIR}/docker-compose.yaml}"
RECREATE=1
UPDATE_CLIENTS=0
TRIGGER_CONSOLIDATE=0
SEED_PAGES=1
WAIT_SECONDS="${WAIT_SECONDS:-180}"
EXIT_STATUS=0

usage() {
  sed -n '2,26p' "$0"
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

# Persist so a later `make up` / `docker compose up` keeps observations on.
# Compose automatically loads `.env` next to the compose file.
python3 - "${SCRIPT_DIR}/.env" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
desired = {
    "HINDSIGHT_API_ENABLE_OBSERVATIONS": "true",
    "HINDSIGHT_API_ENABLE_AUTO_CONSOLIDATION": "true",
}
existing: dict[str, str] = {}
order: list[str] = []
if path.exists():
    for line in path.read_text().splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#") or "=" not in line:
            order.append(line)
            continue
        key, _, value = line.partition("=")
        key = key.strip()
        existing[key] = value
        order.append(line)
for key, value in desired.items():
    if key in existing:
        order = [
            f"{key}={value}" if (not ln.strip().startswith("#") and ln.split("=", 1)[0].strip() == key) else ln
            for ln in order
        ]
    else:
        order.append(f"{key}={value}")
        existing[key] = value
path.write_text("\n".join(order).rstrip() + "\n")
print(f"Wrote {path} with observations + auto-consolidation enabled")
PY

if [[ "${RECREATE}" -eq 1 ]]; then
  if ! command -v docker >/dev/null 2>&1; then
    echo "docker not found — cannot recreate. Re-run with --no-recreate after setting" >&2
    echo "  HINDSIGHT_API_ENABLE_OBSERVATIONS=true on the Hindsight container." >&2
    exit 1
  fi
  echo "Recreating stack with HINDSIGHT_API_ENABLE_OBSERVATIONS=true ..."
  export HINDSIGHT_API_ENABLE_OBSERVATIONS=true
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

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

echo "PATCH bank config: enable_observations + enable_auto_consolidation"
PATCH_CODE="$(
  curl -sS -o "${TMP_DIR}/bank-config.json" -w '%{http_code}' \
    -X PATCH "${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}/config" \
    -H "Content-Type: application/json" \
    -d '{"updates":{"enable_observations":true,"enable_auto_consolidation":true}}'
)"
if [[ "${PATCH_CODE}" != "200" ]]; then
  echo "FAIL: bank config PATCH HTTP ${PATCH_CODE}" >&2
  cat "${TMP_DIR}/bank-config.json" >&2 || true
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
    curl -sS -o "${TMP_DIR}/consolidate.json" -w '%{http_code}' \
      -X POST "${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}/consolidate" \
      -H "Content-Type: application/json" \
      -d '{}'
  )"
  if [[ "${CONS_CODE}" != "200" && "${CONS_CODE}" != "202" ]]; then
    echo "WARN: consolidate HTTP ${CONS_CODE}" >&2
    cat "${TMP_DIR}/consolidate.json" >&2 || true
  else
    echo "OK  consolidate accepted (HTTP ${CONS_CODE})"
    python3 - "${TMP_DIR}/consolidate.json" <<'PY'
import json
import sys
from pathlib import Path
p = Path(sys.argv[1])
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
  if ! "${SCRIPT_DIR}/install-clients.sh" --consolidation; then
    echo "WARN: one or more client updates failed — merge examples/*.consolidation.json manually." >&2
    EXIT_STATUS=1
  fi
fi

echo
echo "Consolidation path enabled for bank '${BANK_ID}'."
echo "  Persisted: ${SCRIPT_DIR}/.env (HINDSIGHT_API_ENABLE_OBSERVATIONS=true)"
echo "  Control plane: ${HINDSIGHT_API_URL/8888/9999}  → bank ${BANK_ID}"
echo "    • Bank Config: enable_observations / enable_auto_consolidation"
echo "    • Pages: Knowledge Pages + mental models (refresh after consolidation)"
echo "    • Operations: consolidation / page refresh jobs"
echo
echo "Expect slower retains (LLM_MAX_CONCURRENT=1 + observation pass)."
echo "If clients were not updated: ./install-clients.sh --consolidation"
echo "Manual consolidate: curl -X POST ${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}/consolidate -H 'Content-Type: application/json' -d '{}'"
exit "${EXIT_STATUS}"
