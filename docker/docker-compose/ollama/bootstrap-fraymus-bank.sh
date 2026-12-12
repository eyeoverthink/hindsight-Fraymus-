#!/usr/bin/env bash
# Create bank `fraymus` and apply the Personal Assistant template.
#
# Observations / auto-consolidation:
#   - Explicit ENABLE_OBSERVATIONS=true|false always wins.
#   - If unset and the bank already exists, preserve the bank's current flags
#     (so a plain re-import after enable-consolidation does not reset day-N).
#   - If unset and the bank does not exist yet, default to false (day one).
#
# Usage:
#   ./docker/docker-compose/ollama/bootstrap-fraymus-bank.sh
#   HINDSIGHT_API_URL=http://localhost:8888 BANK_ID=fraymus ./...
#   ENABLE_OBSERVATIONS=true ./...   # later: flip observations on via template

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/fraymus-env.sh
source "${SCRIPT_DIR}/lib/fraymus-env.sh"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"

HINDSIGHT_API_URL="${HINDSIGHT_API_URL:-http://localhost:8888}"
BANK_ID="${BANK_ID:-fraymus}"
TEMPLATE_PATH="${TEMPLATE_PATH:-${REPO_ROOT}/hindsight-docs/src/data/templates/personal-assistant.json}"
WAIT_SECONDS="${WAIT_SECONDS:-180}"

if [[ ! -f "${TEMPLATE_PATH}" ]]; then
  echo "Template not found: ${TEMPLATE_PATH}" >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required to patch the template JSON" >&2
  exit 1
fi

echo "Waiting for Hindsight at ${HINDSIGHT_API_URL}/health (up to ${WAIT_SECONDS}s)..."
deadline=$((SECONDS + WAIT_SECONDS))
until curl -fsS --max-time 5 "${HINDSIGHT_API_URL}/health" >/dev/null 2>&1; do
  if (( SECONDS >= deadline )); then
    echo "Timed out waiting for ${HINDSIGHT_API_URL}/health" >&2
    exit 1
  fi
  sleep 2
done
echo "API is healthy."

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT
TMP_TEMPLATE="${TMP_DIR}/template.json"
IMPORT_RESPONSE="${TMP_DIR}/import-response.json"

# Resolve ENABLE_OBSERVATIONS: explicit env > existing bank config > day-one false.
if [[ -v ENABLE_OBSERVATIONS ]]; then
  echo "Using explicit ENABLE_OBSERVATIONS=${ENABLE_OBSERVATIONS}"
else
  BANK_CODE="$(curl -sS --max-time 10 -o "${TMP_DIR}/bank-config.json" -w '%{http_code}' \
    "${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}/config" || true)"
  if [[ "${BANK_CODE}" == "200" ]]; then
    ENABLE_OBSERVATIONS="$(
      python3 - "${TMP_DIR}/bank-config.json" <<'PY'
import json
import sys
from pathlib import Path

payload = json.loads(Path(sys.argv[1]).read_text())
cfg = payload.get("config") or {}
# Prefer overrides when present; else resolved config.
overrides = payload.get("overrides") or {}
if "enable_observations" in overrides:
    val = overrides["enable_observations"]
else:
    val = cfg.get("enable_observations", False)
print("true" if val else "false")
PY
    )"
    echo "Preserving bank '${BANK_ID}' enable_observations=${ENABLE_OBSERVATIONS}"
  else
    ENABLE_OBSERVATIONS=false
    echo "Bank '${BANK_ID}' not found yet — day-one default ENABLE_OBSERVATIONS=false"
  fi
fi

# Keep the hub Personal Assistant manifest as source of truth; only override
# observation / auto-consolidation flags for the Fraymus day-one / day-N rollout.
# When observations are off, force auto-consolidation off too so the bank cannot
# queue consolidations that the day-one server also has disabled.
python3 - "${TEMPLATE_PATH}" "${TMP_TEMPLATE}" "${ENABLE_OBSERVATIONS}" <<'PY'
import json
import sys
from pathlib import Path

src, dest, flag = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3].lower()
enable = flag in ("1", "true", "yes", "on")
manifest = json.loads(src.read_text())
bank = manifest.setdefault("bank", {})
bank["enable_observations"] = enable
bank["enable_auto_consolidation"] = enable
dest.write_text(json.dumps(manifest, indent=2) + "\n")
print(f"Patched enable_observations={enable} enable_auto_consolidation={enable}")
PY

echo "Importing Personal Assistant template into bank '${BANK_ID}'..."
HTTP_CODE="$(
  curl -sS -o "${IMPORT_RESPONSE}" -w '%{http_code}' \
    -X POST "${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}/import" \
    -H "Content-Type: application/json" \
    --data-binary @"${TMP_TEMPLATE}"
)"

if [[ "${HTTP_CODE}" != "200" && "${HTTP_CODE}" != "201" ]]; then
  echo "Import failed (HTTP ${HTTP_CODE}):" >&2
  cat "${IMPORT_RESPONSE}" >&2 || true
  exit 1
fi

python3 - "${IMPORT_RESPONSE}" <<'PY'
import json
import sys
from pathlib import Path

result = json.loads(Path(sys.argv[1]).read_text())
print(f"config_applied: {result.get('config_applied')}")
print(f"mental_models_created: {result.get('mental_models_created')}")
print(f"mental_models_updated: {result.get('mental_models_updated')}")
print(f"directives_created: {result.get('directives_created')}")
print(f"directives_updated: {result.get('directives_updated')}")
print(f"dry_run: {result.get('dry_run')}")
ops = result.get("operation_ids") or []
if ops:
    print(f"operation_ids ({len(ops)}): mental-model refresh queued (needs LLM)")
PY

echo
echo "Bank '${BANK_ID}' ready."
echo "  API:  ${HINDSIGHT_API_URL}"
echo "  CP:   ${HINDSIGHT_API_URL/8888/9999}  (default control plane)"
echo "  MCP:  ${HINDSIGHT_API_URL}/mcp/${BANK_ID}/"
echo "  Observations: ${ENABLE_OBSERVATIONS} (server env HINDSIGHT_API_ENABLE_OBSERVATIONS should match)"
echo "  Auto-consolidation (bank): ${ENABLE_OBSERVATIONS} (tied to observations in this script)"
echo
echo "Next: ./docker/docker-compose/ollama/verify-fraymus.sh"
echo "Then:  ./docker/docker-compose/ollama/install-clients.sh"
echo "Later: ./docker/docker-compose/ollama/enable-consolidation.sh --update-clients"
