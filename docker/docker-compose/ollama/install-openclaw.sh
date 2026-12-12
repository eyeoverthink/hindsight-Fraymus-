#!/usr/bin/env bash
# Wire OpenClaw → shared Fraymus Hindsight (External API + static bank `fraymus`).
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
HINDSIGHT_API_URL="${HINDSIGHT_API_URL:-http://localhost:8888}"
OPENCLAW_CONFIG="${OPENCLAW_CONFIG:-${HOME}/.openclaw/openclaw.json}"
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

# Ensure slot + static bank even if overlay shape drifts.
openclaw config set plugins.slots.memory hindsight-openclaw --config "${OPENCLAW_CONFIG}" 2>/dev/null \
  || openclaw config set plugins.slots.memory hindsight-openclaw
openclaw config set plugins.entries.hindsight-openclaw.config.dynamicBankId false 2>/dev/null || true
openclaw config set plugins.entries.hindsight-openclaw.config.bankId "${BANK_ID}" 2>/dev/null || true

echo
echo "OpenClaw → Fraymus ready."
echo "  Config: ${OPENCLAW_CONFIG}"
echo "  API:    ${HINDSIGHT_API_URL}"
echo "  Bank:   ${BANK_ID} (static; dynamicBankId=false)"
echo "  Mode:   ${MODE} (day1 = world+experience recall; consolidation = prefer observations)"
echo
echo "Restart the OpenClaw gateway so the memory slot reloads."
echo "Smoke: tell OpenClaw a unique fact, then confirm it under bank '${BANK_ID}' in the control plane."
