#!/usr/bin/env bash
# Install all Fraymus memory clients against the shared Docker Hindsight daemon.
#
# Prerequisites:
#   - Stack up: make -C docker/docker-compose/ollama up && make pull-model bootstrap verify
#   - Client CLIs as needed: openclaw, npx, hermes
#
# Usage:
#   ./docker/docker-compose/ollama/install-clients.sh
#   ./... --openclaw-only | --coding-agents-only | --hermes-only
#   ./... --consolidation   # after enable-consolidation.sh
#   ./... --skip-openclaw --harness claude-code

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/fraymus-env.sh
source "${SCRIPT_DIR}/lib/fraymus-env.sh"
DO_OPENCLAW=1
DO_CODING=1
DO_HERMES=1
MODE_FLAG=()
HARNESS_ARGS=()

usage() {
  sed -n '2,16p' "$0"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --openclaw-only) DO_OPENCLAW=1; DO_CODING=0; DO_HERMES=0; shift ;;
    --coding-agents-only) DO_OPENCLAW=0; DO_CODING=1; DO_HERMES=0; shift ;;
    --hermes-only) DO_OPENCLAW=0; DO_CODING=0; DO_HERMES=1; shift ;;
    --skip-openclaw) DO_OPENCLAW=0; shift ;;
    --skip-coding-agents) DO_CODING=0; shift ;;
    --skip-hermes) DO_HERMES=0; shift ;;
    --consolidation) MODE_FLAG=(--consolidation); shift ;;
    --harness)
      shift
      [[ $# -gt 0 ]] || { echo "--harness needs a name" >&2; exit 2; }
      HARNESS_ARGS+=("$1")
      shift
      ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

failures=0

if [[ "${DO_OPENCLAW}" -eq 1 ]]; then
  echo "=== OpenClaw ==="
  if ! "${SCRIPT_DIR}/install-openclaw.sh" "${MODE_FLAG[@]+"${MODE_FLAG[@]}"}"; then
    echo "OpenClaw install failed (is openclaw on PATH?)." >&2
    failures=$((failures + 1))
  fi
  echo
fi

if [[ "${DO_CODING}" -eq 1 ]]; then
  echo "=== Coding agents ==="
  if ! "${SCRIPT_DIR}/install-coding-agents.sh" "${MODE_FLAG[@]+"${MODE_FLAG[@]}"}" "${HARNESS_ARGS[@]+"${HARNESS_ARGS[@]}"}"; then
    echo "Coding-agents install failed." >&2
    failures=$((failures + 1))
  fi
  echo
fi

if [[ "${DO_HERMES}" -eq 1 ]]; then
  echo "=== Hermes ==="
  if ! "${SCRIPT_DIR}/install-hermes.sh" "${MODE_FLAG[@]+"${MODE_FLAG[@]}"}"; then
    echo "Hermes install failed." >&2
    failures=$((failures + 1))
  fi
  echo
fi

if [[ "${failures}" -gt 0 ]]; then
  echo "DONE with ${failures} failure(s). Fix missing CLIs and re-run the failed section." >&2
  exit 1
fi

echo "All requested Fraymus clients are wired to the shared bank."
echo "Cross-agent checklist: docker/docker-compose/ollama/README.md#verification-checklist"
