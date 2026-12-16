#!/usr/bin/env bash
# Export a reviewable Fraymus bot-home projection from Hindsight (one-way).
#
# Orca analogue: bot folder with SOUL.md / MEMORY.md — except Markdown here is
# never LTM. Hindsight bank `fraymus` remains write authority.
#
# Usage:
#   ./docker/docker-compose/ollama/export-bot-home.sh
#   FRAYMUS_BOT_HOME=~/.fraymus/bot-home HINDSIGHT_API_URL=http://localhost:8888 ./...
#
# Prerequisites: API up, bank bootstrapped (`bootstrap-fraymus-bank.sh`).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/fraymus-env.sh
source "${SCRIPT_DIR}/lib/fraymus-env.sh"

HINDSIGHT_API_URL="${HINDSIGHT_API_URL:-http://localhost:8888}"
BANK_ID="${BANK_ID:-fraymus}"
FRAYMUS_BOT_HOME="${FRAYMUS_BOT_HOME:-${HOME}/.fraymus/bot-home}"
# Control plane defaults to :9999 when API is :8888; override with HINDSIGHT_CP_URL.
HINDSIGHT_CP_URL="${HINDSIGHT_CP_URL:-}"

usage() {
  sed -n '2,14p' "$0"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --out) FRAYMUS_BOT_HOME="$2"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required" >&2
  exit 1
fi

if ! curl -fsS --max-time 5 "${HINDSIGHT_API_URL}/health" >/dev/null; then
  echo "FAIL: API not reachable at ${HINDSIGHT_API_URL}/health" >&2
  exit 1
fi

if [[ -z "${HINDSIGHT_CP_URL}" ]]; then
  # Best-effort: swap common API port for CP port; else append /ui note via same host.
  HINDSIGHT_CP_URL="$(
    python3 - "${HINDSIGHT_API_URL}" <<'PY'
import sys
from urllib.parse import urlparse, urlunparse

u = urlparse(sys.argv[1])
port = u.port
if port == 8888:
    netloc = u.hostname or "localhost"
    if u.scheme:
        print(urlunparse((u.scheme, f"{netloc}:9999", "", "", "", "")))
    else:
        print(f"http://{netloc}:9999")
else:
    # Same origin; operator can override HINDSIGHT_CP_URL.
    print(sys.argv[1].rstrip("/"))
PY
  )"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

fetch() {
  local path="$1"
  local out="$2"
  local code
  code="$(curl -sS --max-time 30 -o "${out}" -w '%{http_code}' "${HINDSIGHT_API_URL}${path}")"
  if [[ "${code}" != "200" ]]; then
    echo "FAIL: GET ${path} → HTTP ${code}" >&2
    cat "${out}" >&2 || true
    exit 1
  fi
}

echo "=== Export Fraymus bot-home ==="
echo "API:  ${HINDSIGHT_API_URL}"
echo "Bank: ${BANK_ID}"
echo "Out:  ${FRAYMUS_BOT_HOME}"
echo

fetch "/v1/default/banks/${BANK_ID}/config" "${TMP_DIR}/config.json"
fetch "/v1/default/banks/${BANK_ID}/directives?limit=200" "${TMP_DIR}/directives.json"
# Tree may be empty before seed-knowledge-pages; still 200.
fetch "/v1/default/banks/${BANK_ID}/pages/tree?detail=metadata" "${TMP_DIR}/pages-tree.json"

mkdir -p "${FRAYMUS_BOT_HOME}"

# Static runbooks from the recipe (overwrite — they are documentation, not user state).
cp "${SCRIPT_DIR}/examples/bot-home/README.md" "${FRAYMUS_BOT_HOME}/README.md"
cp "${SCRIPT_DIR}/examples/bot-home/NEEDS-YOU.md" "${FRAYMUS_BOT_HOME}/NEEDS-YOU.md"
cp "${SCRIPT_DIR}/examples/bot-home/CHANNELS.md" "${FRAYMUS_BOT_HOME}/CHANNELS.md"

python3 - "${SCRIPT_DIR}/lib" "${TMP_DIR}" "${FRAYMUS_BOT_HOME}" \
  "${BANK_ID}" "${HINDSIGHT_API_URL}" "${HINDSIGHT_CP_URL}" <<'PY'
import json
import sys
from pathlib import Path

lib, tmp, out, bank_id, api_url, cp_url = sys.argv[1:7]
sys.path.insert(0, lib)
from bot_home_projection import (  # noqa: E402
    dumps_meta,
    render_memory_stub,
    render_meta,
    render_pages_projection,
    render_soul_projection,
)

tmp_path = Path(tmp)
out_path = Path(out)

config_payload = json.loads((tmp_path / "config.json").read_text())
config = config_payload.get("config") or {}
directives_payload = json.loads((tmp_path / "directives.json").read_text())
directives = directives_payload.get("items") or []
tree = json.loads((tmp_path / "pages-tree.json").read_text())

(out_path / "SOUL.projection.md").write_text(
    render_soul_projection(bank_id=bank_id, config=config, directives=directives),
    encoding="utf-8",
)
(out_path / "MEMORY.md").write_text(
    render_memory_stub(bank_id=bank_id, api_url=api_url, control_plane_url=cp_url),
    encoding="utf-8",
)
(out_path / "PAGES.md").write_text(
    render_pages_projection(
        bank_id=bank_id, tree=tree, control_plane_url=cp_url
    ),
    encoding="utf-8",
)
(out_path / "meta.json").write_text(
    dumps_meta(
        render_meta(
            bank_id=bank_id, api_url=api_url, control_plane_url=cp_url
        )
    ),
    encoding="utf-8",
)
print(f"Wrote soul/directives projection ({len(directives)} directives)")
roots = tree.get("roots") or []
print(f"Wrote pages projection ({len(roots)} root nodes)")
PY

echo
echo "Bot-home projection ready at ${FRAYMUS_BOT_HOME}"
echo "  SOUL.projection.md  — missions + directives (reviewable)"
echo "  MEMORY.md           — stub → CP/MCP (not LTM)"
echo "  PAGES.md            — Knowledge Page tree"
echo "  NEEDS-YOU.md / CHANNELS.md — OpenClaw runbooks"
echo
echo "Remember: edit bank config in the Control Plane, then re-export."
