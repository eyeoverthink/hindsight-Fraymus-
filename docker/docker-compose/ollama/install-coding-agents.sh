#!/usr/bin/env bash
# Wire coding-agents (Claude Code, Codex, …) → shared Fraymus Hindsight.
#
# Uses --server self-hosted (NOT daemon). Daemon mode would spawn a private
# hindsight-embed profile DB and split the brain from Docker Hindsight.
#
# Usage:
#   ./docker/docker-compose/ollama/install-coding-agents.sh
#   ./... claude-code codex
#   ./... --consolidation
#   HINDSIGHT_API_URL=http://localhost:8888 ./...

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HINDSIGHT_API_URL="${HINDSIGHT_API_URL:-http://localhost:8888}"
CODING_AGENT_CONFIG="${CODING_AGENT_CONFIG:-${HOME}/.hindsight/coding-agent.json}"
MODE="day1"
HARNESSES=()

usage() {
  sed -n '2,14p' "$0"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --consolidation) MODE="consolidation"; shift ;;
    -h|--help) usage; exit 0 ;;
    --*)
      echo "Unknown flag: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      HARNESSES+=("$1")
      shift
      ;;
  esac
done

if [[ "${#HARNESSES[@]}" -eq 0 ]]; then
  HARNESSES=(claude-code codex)
fi

if [[ "${MODE}" == "consolidation" ]]; then
  OVERLAY="${SCRIPT_DIR}/examples/coding-agents.fraymus.consolidation.json"
else
  OVERLAY="${SCRIPT_DIR}/examples/coding-agents.fraymus.json"
fi

if ! command -v npx >/dev/null 2>&1; then
  echo "npx not found — install Node.js first" >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required to merge coding-agent.json" >&2
  exit 1
fi

for harness in "${HARNESSES[@]}"; do
  echo "Installing hindsight-coding-agents for '${harness}' (self-hosted → ${HINDSIGHT_API_URL})..."
  npx --yes @vectorize-io/hindsight-coding-agents install "${harness}" \
    --server self-hosted \
    --api-url "${HINDSIGHT_API_URL}"
done

echo "Merging Fraymus overlay (${MODE}) into ${CODING_AGENT_CONFIG}"
# Installer may have written serverMode/apiUrl; overlay forces bankId=fraymus,
# manageBankConfig=false (do not reshape the shared PA bank), and day-one recall types.
python3 "${SCRIPT_DIR}/lib/merge_json.py" --in-place "${CODING_AGENT_CONFIG}" "${OVERLAY}"

# Re-assert self-hosted URL in case an older daemon stanza lingered.
python3 - "${CODING_AGENT_CONFIG}" "${HINDSIGHT_API_URL}" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
api_url = sys.argv[2]
data = json.loads(path.read_text()) if path.exists() else {}
data["serverMode"] = "self-hosted"
data["apiUrl"] = api_url
data["bankId"] = data.get("bankId") or "fraymus"
data["manageBankConfig"] = False
path.write_text(json.dumps(data, indent=2) + "\n")
print(f"Pinned self-hosted + bankId={data['bankId']} in {path}")
PY

echo
echo "Coding agents → Fraymus ready."
echo "  Config:   ${CODING_AGENT_CONFIG}"
echo "  Harnesses:${HARNESSES[*]}"
echo "  API:      ${HINDSIGHT_API_URL}"
echo "  Bank:     fraymus (static; manageBankConfig=false)"
echo "  Mode:     ${MODE}"
echo
echo "Do NOT use --server daemon for Fraymus — that embeds a separate DB."
echo "Smoke: ask Claude Code / Codex for a fact retained via OpenClaw (same bank)."
