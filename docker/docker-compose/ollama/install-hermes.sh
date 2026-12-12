#!/usr/bin/env bash
# Wire Hermes → shared Fraymus Hindsight (`local_external` + bank_id `fraymus`).
#
# Writes ~/.hermes/hindsight/config.json from the Fraymus example. If the Hermes
# CLI is available, also runs `hermes plugins install hindsight --enable` and
# activates the provider (`hermes config set memory.provider hindsight`).
#
# Usage:
#   ./docker/docker-compose/ollama/install-hermes.sh
#   ./... --consolidation
#   HERMES_HOME=~/.hermes HINDSIGHT_API_URL=http://localhost:8888 ./...

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/fraymus-env.sh
source "${SCRIPT_DIR}/lib/fraymus-env.sh"

HINDSIGHT_API_URL="${HINDSIGHT_API_URL:-http://localhost:8888}"
HERMES_HOME="${HERMES_HOME:-${HOME}/.hermes}"
HERMES_CONFIG="${HERMES_CONFIG:-${HERMES_HOME}/hindsight/config.json}"
BANK_ID="${BANK_ID:-fraymus}"
MODE="day1"
SKIP_PLUGIN_INSTALL=0

usage() {
  sed -n '2,14p' "$0"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --consolidation) MODE="consolidation"; shift ;;
    --skip-plugin-install) SKIP_PLUGIN_INSTALL=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ "${MODE}" == "consolidation" ]]; then
  OVERLAY="${SCRIPT_DIR}/examples/hermes.fraymus.consolidation.json"
else
  OVERLAY="${SCRIPT_DIR}/examples/hermes.fraymus.json"
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required to write Hermes config" >&2
  exit 1
fi

if [[ "${SKIP_PLUGIN_INSTALL}" -eq 0 ]]; then
  if command -v hermes >/dev/null 2>&1; then
    echo "Installing Hermes hindsight plugin..."
    # --enable: skip the interactive confirmation (this script runs unattended).
    hermes plugins install hindsight --enable || {
      echo "WARN: hermes plugins install failed — continue with config write." >&2
      echo "      Catalog pin lag is possible; see hindsight-integrations/hermes/README.md." >&2
    }
  else
    echo "hermes CLI not on PATH — writing config only."
    echo "Install Hermes, then: hermes plugins install hindsight --enable"
  fi
fi

mkdir -p "$(dirname "${HERMES_CONFIG}")"
echo "Writing Fraymus Hermes config (${MODE}) → ${HERMES_CONFIG}"
python3 "${SCRIPT_DIR}/lib/merge_json.py" --in-place "${HERMES_CONFIG}" "${OVERLAY}"

python3 - "${HERMES_CONFIG}" "${HINDSIGHT_API_URL}" "${BANK_ID}" <<'PY'
import json
import sys
from pathlib import Path

path, api_url, bank_id = Path(sys.argv[1]).expanduser(), sys.argv[2], sys.argv[3]
data = json.loads(path.read_text()) if path.exists() else {}
data["mode"] = "local_external"
data["api_url"] = api_url
data["bank_id"] = bank_id
# Never leave Hermes on embedded/cloud by accident.
data.pop("llm_provider", None)
# Static shared bank: clear routing that wins over bank_id.
removed = []
for key in ("bank_id_template", "additional_banks", "recall_additional_banks", "mirror_to_own_bank", "chats"):
    if key in data:
        data.pop(key, None)
        removed.append(key)
path.write_text(json.dumps(data, indent=2) + "\n")
print(f"Pinned local_external → {api_url} bank_id={bank_id}")
if removed:
    print(f"Cleared routing keys that would split the shared bank: {', '.join(removed)}")
PY

# A memory provider is activated by memory.provider in Hermes' config.yaml, not by
# config.json or `plugins enable` — without this Hermes keeps its built-in memory.
if command -v hermes >/dev/null 2>&1; then
  hermes config set memory.provider hindsight || {
    echo "ERROR: could not set memory.provider=hindsight — run: hermes config set memory.provider hindsight" >&2
    exit 1
  }
  echo "Activated Hermes memory provider: hindsight"
else
  echo "Then activate the provider: hermes config set memory.provider hindsight"
fi

# HINDSIGHT_BANK_ID in Hermes' .env wins over config.json's bank_id.
if [[ -f "${HERMES_HOME}/.env" ]] && grep -Eq '^[[:space:]]*(export[[:space:]]+)?HINDSIGHT_BANK_ID=.+' "${HERMES_HOME}/.env"; then
  echo "WARN: ${HERMES_HOME}/.env sets HINDSIGHT_BANK_ID, which overrides bank_id=${BANK_ID}." >&2
  echo "      Remove it (or set it to ${BANK_ID}) so Hermes shares the Fraymus bank." >&2
fi

echo
echo "Hermes → Fraymus ready."
echo "  Config: ${HERMES_CONFIG}"
echo "  API:    ${HINDSIGHT_API_URL}"
echo "  Bank:   ${BANK_ID}"
echo "  Mode:   ${MODE}"
echo
echo "Do NOT choose local_embedded / cloud in \`hermes memory setup\` for Fraymus."
echo "Smoke: ask Hermes for a fact retained via OpenClaw or Claude Code."
