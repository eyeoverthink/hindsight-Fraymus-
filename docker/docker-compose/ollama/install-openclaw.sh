#!/usr/bin/env bash
# Wire OpenClaw → shared Fraymus Hindsight (External API + static bank `fraymus`).
#
# Single-user personal OS: every OpenClaw session shares one bank. Do not point a
# multi-user / multi-tenant OpenClaw gateway at this recipe without a deliberate
# bank-isolation policy (dynamicBankId / agentBankMap) — memories would mix.
#
# Prerequisites: OpenClaw CLI on PATH (`openclaw`), Node/npm for the plugin.
# Does NOT start Hindsight — run compose + bootstrap first.
#
# Usage:
#   ./docker/docker-compose/ollama/install-openclaw.sh
#   HINDSIGHT_API_URL=http://localhost:8888 OPENCLAW_CONFIG=~/.openclaw/openclaw.json ./...
#   ./... --consolidation   # prefer observation recall after enable-consolidation.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/fraymus-env.sh
source "${SCRIPT_DIR}/lib/fraymus-env.sh"

HINDSIGHT_API_URL="${HINDSIGHT_API_URL:-http://localhost:8888}"
OPENCLAW_CONFIG="${OPENCLAW_CONFIG:-${HOME}/.openclaw/openclaw.json}"
BANK_ID="${BANK_ID:-fraymus}"
MODE="day1"
SKIP_PLUGIN_INSTALL=0

usage() {
  sed -n '2,18p' "$0"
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
  OVERLAY="${SCRIPT_DIR}/examples/openclaw.fraymus.consolidation.json"
else
  OVERLAY="${SCRIPT_DIR}/examples/openclaw.fraymus.json"
fi

if ! command -v openclaw >/dev/null 2>&1; then
  echo "openclaw CLI not found on PATH." >&2
  echo "Install OpenClaw first, then re-run this script." >&2
  echo "Docs: https://docs.openclaw.ai (external host — not in this monorepo)." >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required to merge OpenClaw config" >&2
  exit 1
fi

if [[ "${SKIP_PLUGIN_INSTALL}" -eq 0 ]]; then
  echo "Installing @vectorize-io/hindsight-openclaw (npm: + --force)..."
  # Official plugin is NOT on ClawHub; bare `hindsight` packages there are third-party.
  openclaw plugins install "npm:@vectorize-io/hindsight-openclaw" --force
fi

echo "Running non-interactive External API setup → ${HINDSIGHT_API_URL}"
npx --yes --package @vectorize-io/hindsight-openclaw hindsight-openclaw-setup \
  --mode api \
  --api-url "${HINDSIGHT_API_URL}" \
  --no-token \
  --config-path "${OPENCLAW_CONFIG}"

echo "Merging Fraymus shared-bank overlay (${MODE}) into ${OPENCLAW_CONFIG}"
python3 "${SCRIPT_DIR}/lib/merge_json.py" --in-place "${OPENCLAW_CONFIG}" "${OVERLAY}"

PERSONAL_OS_OVERLAY="${SCRIPT_DIR}/examples/openclaw.fraymus.personal-os.json"
if [[ -f "${PERSONAL_OS_OVERLAY}" ]]; then
  echo "Merging personal-OS overlay (static bank + skipOperationalSessions)..."
  python3 "${SCRIPT_DIR}/lib/merge_json.py" --in-place "${OPENCLAW_CONFIG}" "${PERSONAL_OS_OVERLAY}"
fi

# Pin URL/bank after merge (example JSON hardcodes localhost/fraymus) and clear
# dynamic bank routing that would split the shared hippocampus.
python3 - "${OPENCLAW_CONFIG}" "${HINDSIGHT_API_URL}" "${BANK_ID}" <<'PY'
import json
import sys
from pathlib import Path

path, api_url, bank_id = Path(sys.argv[1]).expanduser(), sys.argv[2], sys.argv[3]
cfg = json.loads(path.read_text()) if path.exists() else {}
plugins = cfg.setdefault("plugins", {})
plugins.setdefault("slots", {})["memory"] = "hindsight-openclaw"
entries = plugins.setdefault("entries", {})
entry = entries.setdefault("hindsight-openclaw", {"enabled": True})
entry["enabled"] = True
plugin = entry.setdefault("config", {})
plugin["hindsightApiUrl"] = api_url
plugin["dynamicBankId"] = False
plugin["bankId"] = bank_id
# Drop routing that would override the static shared bank.
for key in ("agentBankMap", "dynamicBankGranularity", "bankIdTemplate"):
    plugin.pop(key, None)
path.write_text(json.dumps(cfg, indent=2) + "\n")
print(f"Pinned OpenClaw External API → {api_url} bankId={bank_id} (static)")
PY

echo
echo "OpenClaw → Fraymus personal OS ready."
echo "  Config: ${OPENCLAW_CONFIG}"
echo "  API:    ${HINDSIGHT_API_URL}"
echo "  Bank:   ${BANK_ID} (static; dynamicBankId=false)"
echo "  Mode:   ${MODE} (day1 = world+experience recall; consolidation = prefer observations)"
echo "  Shape:  skipOperationalSessions=true (cron/heartbeat skip memory by default)"
echo
echo "NOTE: Fraymus is a single-user shared bank. Multi-user OpenClaw gateways need"
echo "      an explicit isolation policy — do not use this static bank overlay as-is."
echo "Restart the OpenClaw gateway so the memory slot reloads."
echo "Next:  ./export-bot-home.sh && ./doctor-personal-os.sh"
echo "Smoke: tell OpenClaw a unique fact, then confirm it under bank '${BANK_ID}' in the control plane."
