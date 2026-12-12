#!/usr/bin/env bash
# Seed Knowledge Pages on bank `fraymus` (after observations/consolidation are on).
#
# Pages refresh from *observations* by default — seeding before enable-consolidation
# leaves empty "I don't have information" bodies until consolidation produces observations.
#
# Idempotent by name: skips a page that already exists (case-insensitive) in the tree.
#
# Usage:
#   ./docker/docker-compose/ollama/seed-knowledge-pages.sh
#   PAGES_FILE=./examples/knowledge-pages.fraymus.json ./...

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/fraymus-env.sh
source "${SCRIPT_DIR}/lib/fraymus-env.sh"
HINDSIGHT_API_URL="${HINDSIGHT_API_URL:-http://localhost:8888}"
BANK_ID="${BANK_ID:-fraymus}"
PAGES_FILE="${PAGES_FILE:-${SCRIPT_DIR}/examples/knowledge-pages.fraymus.json}"

if [[ ! -f "${PAGES_FILE}" ]]; then
  echo "Pages file not found: ${PAGES_FILE}" >&2
  exit 1
fi

if ! curl -fsS --max-time 5 "${HINDSIGHT_API_URL}/health" >/dev/null; then
  echo "FAIL: API health check failed at ${HINDSIGHT_API_URL}" >&2
  exit 1
fi

python3 - "${HINDSIGHT_API_URL}" "${BANK_ID}" "${PAGES_FILE}" <<'PY'
import json
import sys
import urllib.error
import urllib.request
from pathlib import Path

api, bank_id, pages_path = sys.argv[1], sys.argv[2], Path(sys.argv[3])
pages = json.loads(pages_path.read_text())["pages"]


def req(method: str, url: str, body: dict | None = None) -> tuple[int, dict | list | None]:
    data = None if body is None else json.dumps(body).encode()
    request = urllib.request.Request(
        url,
        data=data,
        method=method,
        headers={"Content-Type": "application/json", "Accept": "application/json"},
    )
    try:
        with urllib.request.urlopen(request, timeout=60) as resp:
            raw = resp.read().decode() or "null"
            return resp.status, json.loads(raw)
    except urllib.error.HTTPError as exc:
        raw = exc.read().decode() if exc.fp else ""
        try:
            payload = json.loads(raw) if raw else None
        except json.JSONDecodeError:
            payload = {"raw": raw}
        return exc.code, payload


tree_code, tree = req("GET", f"{api}/v1/default/banks/{bank_id}/pages/tree")
if tree_code != 200 or not isinstance(tree, dict):
    print(f"FAIL: pages/tree HTTP {tree_code}: {tree}", file=sys.stderr)
    sys.exit(1)

# Seeds create root pages (no parent). Only treat same-named *root* pages as
# existing — a nested page must not suppress the intended root seed.
existing: set[str] = set()
for node in tree.get("roots") or []:
    if not isinstance(node, dict):
        continue
    name = (node.get("name") or "").strip().lower()
    if node.get("kind") == "page" and name:
        existing.add(name)

created = 0
skipped = 0
for page in pages:
    name = page["name"]
    if name.strip().lower() in existing:
        print(f"SKIP existing page: {name}")
        skipped += 1
        continue
    body = {
        "name": name,
        "source_query": page["source_query"],
        "max_tokens": page.get("max_tokens"),
        "trigger": page.get("trigger"),
        # No tags → whole-bank scope (observations only via trigger.fact_types).
        "tags": page.get("tags") or [],
    }
    # Drop nulls so the API keeps its defaults where unset.
    body = {k: v for k, v in body.items() if v is not None}
    code, resp = req("POST", f"{api}/v1/default/banks/{bank_id}/pages", body)
    if code in (200, 201) and isinstance(resp, dict):
        print(
            f"OK  created '{name}' page_id={resp.get('page_id')} "
            f"operation_id={resp.get('operation_id')}"
        )
        created += 1
        existing.add(name.strip().lower())
    elif code == 409:
        print(f"SKIP conflict (already exists): {name}")
        skipped += 1
    else:
        print(f"FAIL create '{name}' HTTP {code}: {resp}", file=sys.stderr)
        sys.exit(1)

print(f"Done. created={created} skipped={skipped}")
print(f"Browse: control plane → bank '{bank_id}' → Pages")
PY
