#!/usr/bin/env bash
# Pull the Fraymus Ollama model into the compose sidecar (or a host daemon).
#
# Usage:
#   ./docker/docker-compose/ollama/pull-model.sh
#   HINDSIGHT_OLLAMA_MODEL=gpt-oss:20b ./docker/docker-compose/ollama/pull-model.sh
#   # Host daemon (no compose sidecar):
#   OLLAMA_HOST=http://127.0.0.1:11434 ./docker/docker-compose/ollama/pull-model.sh --host

set -euo pipefail

MODEL="${HINDSIGHT_OLLAMA_MODEL:-gpt-oss:20b}"
COMPOSE_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/docker-compose.yaml"

usage() {
  sed -n '2,12p' "$0"
}

MODE="sidecar"
if [[ "${1:-}" == "--host" ]]; then
  MODE="host"
elif [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
elif [[ -n "${1:-}" ]]; then
  echo "Unknown argument: $1" >&2
  usage >&2
  exit 2
fi

echo "Pulling model: ${MODEL}"

if [[ "${MODE}" == "host" ]]; then
  if ! command -v ollama >/dev/null 2>&1; then
    echo "ollama CLI not found on PATH. Install from https://ollama.com" >&2
    exit 1
  fi
  ollama pull "${MODEL}"
else
  if ! docker compose -f "${COMPOSE_FILE}" ps --status running --services 2>/dev/null | grep -qx ollama; then
    echo "Ollama sidecar is not running. Start it first:" >&2
    echo "  docker compose -f ${COMPOSE_FILE} up -d" >&2
    exit 1
  fi
  docker compose -f "${COMPOSE_FILE}" exec -T ollama ollama pull "${MODEL}"
fi

echo "Done. Model '${MODEL}' is available."
