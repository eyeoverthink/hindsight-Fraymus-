#!/usr/bin/env bash
# Fraymus smoke: retain → recall on bank `fraymus`, then delete the test document.
# Observations are expected OFF day one, so recall uses world+experience.
#
# Usage:
#   ./docker/docker-compose/ollama/verify-fraymus.sh
#   HINDSIGHT_API_URL=http://localhost:8888 ./docker/docker-compose/ollama/verify-fraymus.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/fraymus-env.sh
source "${SCRIPT_DIR}/lib/fraymus-env.sh"

HINDSIGHT_API_URL="${HINDSIGHT_API_URL:-http://localhost:8888}"
BANK_ID="${BANK_ID:-fraymus}"
# Unique token so re-runs don't depend on prior state alone.
TOKEN="Fraymus-$(date -u +%Y%m%d%H%M%S)-$$"
DOC_ID="fraymus-verify-${TOKEN}"
TMP_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "${TMP_DIR}"
}
trap cleanup EXIT

echo "=== Fraymus verify ==="
echo "API:  ${HINDSIGHT_API_URL}"
echo "Bank: ${BANK_ID}"
echo "Token: ${TOKEN}"
echo "Note: observations are OFF day one — recalling world+experience only."
echo

if ! curl -fsS --max-time 5 "${HINDSIGHT_API_URL}/health" >/dev/null; then
  echo "FAIL: API health check failed" >&2
  exit 1
fi
echo "OK  health"

BANK_CODE="$(curl -sS --max-time 10 -o "${TMP_DIR}/bank.json" -w '%{http_code}' \
  "${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}")"
if [[ "${BANK_CODE}" != "200" ]]; then
  echo "FAIL: bank '${BANK_ID}' not found (HTTP ${BANK_CODE}). Run bootstrap-fraymus-bank.sh first." >&2
  exit 1
fi
echo "OK  bank exists"

python3 - "${TMP_DIR}/retain.json" "${TOKEN}" "${DOC_ID}" <<'PY'
import json
import sys
from pathlib import Path

out, token, doc_id = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
content = (
    f"User: Remember that my Fraymus callsign is {token} and I prefer concise replies.\n"
    f"Assistant: Got it — callsign {token}, concise replies."
)
out.write_text(
    json.dumps(
        {
            "items": [
                {
                    "content": content,
                    "document_id": doc_id,
                    "tags": ["source_system:fraymus-verify"],
                }
            ],
            "async": False,
        }
    )
)
PY

echo "Retaining (sync — waits on Ollama fact extraction; may take minutes on CPU)..."
# Retain is POST /v1/default/banks/{bank_id}/memories (not .../memories/retain).
RETAIN_CODE="$(
  curl -sS --max-time 1800 -o "${TMP_DIR}/retain-response.json" -w '%{http_code}' \
    -X POST "${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}/memories" \
    -H "Content-Type: application/json" \
    --data-binary @"${TMP_DIR}/retain.json"
)"

if [[ "${RETAIN_CODE}" != "200" ]]; then
  echo "FAIL: retain HTTP ${RETAIN_CODE}" >&2
  cat "${TMP_DIR}/retain-response.json" >&2 || true
  exit 1
fi
echo "OK  retain"

python3 - "${TMP_DIR}/recall.json" <<'PY'
import json
import sys
from pathlib import Path

Path(sys.argv[1]).write_text(
    json.dumps(
        {
            "query": "What is my Fraymus callsign?",
            "budget": "low",
            "types": ["world", "experience"],
        }
    )
)
PY

echo "Recalling..."
RECALL_CODE="$(
  curl -sS --max-time 120 -o "${TMP_DIR}/recall-response.json" -w '%{http_code}' \
    -X POST "${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}/memories/recall" \
    -H "Content-Type: application/json" \
    --data-binary @"${TMP_DIR}/recall.json"
)"

if [[ "${RECALL_CODE}" != "200" ]]; then
  echo "FAIL: recall HTTP ${RECALL_CODE}" >&2
  cat "${TMP_DIR}/recall-response.json" >&2 || true
  exit 1
fi

python3 - "${TMP_DIR}/recall-response.json" "${TOKEN}" <<'PY'
import json
import sys
from pathlib import Path

payload = json.loads(Path(sys.argv[1]).read_text())
token = sys.argv[2]
results = payload.get("results") or []
joined = "\n".join(r.get("text") or "" for r in results)
print(f"recall hits: {len(results)}")
if token not in joined:
    print("FAIL: callsign token not found in recall results", file=sys.stderr)
    print(joined[:2000] or "(empty)", file=sys.stderr)
    sys.exit(1)
print("OK  recall contains callsign token")
for r in results[:5]:
    text = (r.get("text") or "").replace("\n", " ")
    kind = r.get("type") or r.get("fact_type")
    print(f"  - [{kind}] {text[:160]}")
PY

# Drop the synthetic document so repeated smokes do not pollute the personal bank.
DEL_CODE="$(
  curl -sS --max-time 30 -o "${TMP_DIR}/delete-response.json" -w '%{http_code}' \
    -X DELETE "${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}/documents/${DOC_ID}"
)"
if [[ "${DEL_CODE}" != "200" && "${DEL_CODE}" != "204" ]]; then
  echo "WARN: could not delete verify document '${DOC_ID}' (HTTP ${DEL_CODE})" >&2
  cat "${TMP_DIR}/delete-response.json" >&2 || true
else
  echo "OK  deleted verify document ${DOC_ID}"
fi

echo
echo "PASS — retain→recall works on bank '${BANK_ID}'."
echo "Wire clients: ./docker/docker-compose/ollama/install-clients.sh"
echo "Cross-client check (manual): retain via OpenClaw, recall via Claude Code/Hermes (same bankId)."
echo "When ready for observations + Knowledge Pages:"
echo "  ./docker/docker-compose/ollama/enable-consolidation.sh --update-clients"
