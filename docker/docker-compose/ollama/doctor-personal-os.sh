#!/usr/bin/env bash
# Fraymus personal-OS doctor: verify product-shape invariants.
#
# Checks (hard fail unless noted):
#   1. Hindsight API health
#   2. Bank `fraymus` exists
#   3. Bank config has reflect_mission (soul analogue)
#   4. OpenClaw config (if present): memory slot + static bankId=fraymus
#   5. Warn on embed profile dirs that would split the brain
#   6. Warn if observations ON before verify has been run (informational)
#
# Usage:
#   ./docker/docker-compose/ollama/doctor-personal-os.sh
#   OPENCLAW_CONFIG=~/.openclaw/openclaw.json ./...

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/fraymus-env.sh
source "${SCRIPT_DIR}/lib/fraymus-env.sh"

HINDSIGHT_API_URL="${HINDSIGHT_API_URL:-http://localhost:8888}"
BANK_ID="${BANK_ID:-fraymus}"
OPENCLAW_CONFIG="${OPENCLAW_CONFIG:-${HOME}/.openclaw/openclaw.json}"
FRAYMUS_BOT_HOME="${FRAYMUS_BOT_HOME:-${HOME}/.fraymus/bot-home}"

FAILS=0
WARNS=0

ok() { echo "OK   $*"; }
fail() { echo "FAIL $*" >&2; FAILS=$((FAILS + 1)); }
warn() { echo "WARN $*" >&2; WARNS=$((WARNS + 1)); }

echo "=== Fraymus personal-OS doctor ==="
echo "API:     ${HINDSIGHT_API_URL}"
echo "Bank:    ${BANK_ID}"
echo "OpenClaw:${OPENCLAW_CONFIG}"
echo

if curl -fsS --max-time 5 "${HINDSIGHT_API_URL}/health" >/dev/null; then
  ok "API health"
else
  fail "API health (${HINDSIGHT_API_URL}/health)"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

BANK_CODE="$(curl -sS --max-time 10 -o "${TMP_DIR}/bank.json" -w '%{http_code}' \
  "${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}" || true)"
if [[ "${BANK_CODE}" == "200" ]]; then
  ok "bank '${BANK_ID}' exists"
else
  fail "bank '${BANK_ID}' missing (HTTP ${BANK_CODE}) — run bootstrap-fraymus-bank.sh"
fi

CFG_CODE="$(curl -sS --max-time 10 -o "${TMP_DIR}/config.json" -w '%{http_code}' \
  "${HINDSIGHT_API_URL}/v1/default/banks/${BANK_ID}/config" || true)"
if [[ "${CFG_CODE}" == "200" ]]; then
  python3 - "${TMP_DIR}/config.json" <<'PY' || exit 1
import json
import sys
from pathlib import Path

payload = json.loads(Path(sys.argv[1]).read_text())
cfg = payload.get("config") or {}
mission = (cfg.get("reflect_mission") or "").strip()
if not mission:
    print("FAIL reflect_mission empty — re-run bootstrap with Personal Assistant template", file=sys.stderr)
    sys.exit(2)
obs = cfg.get("enable_observations")
print(f"OK   reflect_mission set ({len(mission)} chars)")
print(f"OK   enable_observations={obs}")
PY
else
  fail "GET bank config (HTTP ${CFG_CODE})"
fi

# OpenClaw: soft if missing CLI/config (compose-only hosts); hard if config exists but wrong.
if [[ -f "${OPENCLAW_CONFIG}" ]]; then
  set +e
  python3 - "${OPENCLAW_CONFIG}" "${BANK_ID}" <<'PY'
import json
import sys
from pathlib import Path

path, bank_id = Path(sys.argv[1]).expanduser(), sys.argv[2]
cfg = json.loads(path.read_text())
plugins = cfg.get("plugins") or {}
slot = (plugins.get("slots") or {}).get("memory")
entry = ((plugins.get("entries") or {}).get("hindsight-openclaw") or {})
plugin = entry.get("config") or {}
errors = []
warns = 0
if slot != "hindsight-openclaw":
    errors.append(f"plugins.slots.memory={slot!r} (want hindsight-openclaw)")
if entry.get("enabled") is False:
    errors.append("hindsight-openclaw entry disabled")
if plugin.get("dynamicBankId") is not False:
    errors.append(f"dynamicBankId={plugin.get('dynamicBankId')!r} (want false)")
if plugin.get("bankId") != bank_id:
    errors.append(f"bankId={plugin.get('bankId')!r} (want {bank_id})")
api = plugin.get("hindsightApiUrl")
if not api:
    errors.append("hindsightApiUrl missing (External API mode required)")
skip = plugin.get("skipOperationalSessions")
if skip is False:
    print("WARN skipOperationalSessions=false — cron/heartbeat may write memory")
    warns = 1
elif skip is True or skip is None:
    print("OK   skipOperationalSessions defaults/true (automations skip memory)")
if errors:
    for e in errors:
        print(f"FAIL OpenClaw: {e}")
    sys.exit(2)
print(f"OK   OpenClaw External API → {api} bankId={bank_id} (static)")
sys.exit(1 if warns else 0)
PY
  oc_rc=$?
  set -e
  if [[ "${oc_rc}" -eq 2 ]]; then
    FAILS=$((FAILS + 1))
  elif [[ "${oc_rc}" -eq 1 ]]; then
    WARNS=$((WARNS + 1))
  elif [[ "${oc_rc}" -ne 0 ]]; then
    fail "OpenClaw config parse error"
  fi
else
  warn "OpenClaw config not found at ${OPENCLAW_CONFIG} — run install-openclaw.sh on the gateway host"
fi

# Split-brain: embed profiles that look like active local daemons.
for profile in openclaw coding-agent; do
  prof_dir="${HOME}/.hindsight/profiles/${profile}"
  if [[ -d "${prof_dir}" ]]; then
    warn "embed profile dir exists: ${prof_dir} — Fraymus must use External API / self-hosted, not this DB"
  fi
done

if [[ -d "${FRAYMUS_BOT_HOME}" ]]; then
  if [[ -f "${FRAYMUS_BOT_HOME}/meta.json" ]]; then
    set +e
    python3 - "${FRAYMUS_BOT_HOME}/meta.json" "${BANK_ID}" <<'PY'
import json
import sys
from pathlib import Path

meta = json.loads(Path(sys.argv[1]).read_text())
bank_id = sys.argv[2]
if meta.get("write_authority") != "hindsight":
    print("FAIL bot-home meta.write_authority must be hindsight")
    sys.exit(2)
if meta.get("ltm") != "hindsight-only":
    print("FAIL bot-home meta.ltm must be hindsight-only")
    sys.exit(2)
if meta.get("bank_id") != bank_id:
    print(f"FAIL bot-home meta.bank_id={meta.get('bank_id')!r}")
    sys.exit(2)
print(f"OK   bot-home projection at {Path(sys.argv[1]).parent} (hindsight-only LTM)")
PY
    bh_rc=$?
    set -e
    if [[ "${bh_rc}" -eq 2 ]]; then
      FAILS=$((FAILS + 1))
    elif [[ "${bh_rc}" -ne 0 ]]; then
      fail "bot-home meta.json parse error"
    fi
  else
    warn "bot-home dir exists but meta.json missing — run export-bot-home.sh"
  fi
else
  warn "bot-home not exported yet — run export-bot-home.sh for reviewable SOUL/PAGES projections"
fi

echo
if [[ "${FAILS}" -gt 0 ]]; then
  echo "Doctor FAILED (${FAILS} hard failure(s), ${WARNS} warning(s))." >&2
  exit 1
fi
echo "Doctor PASSED (${WARNS} warning(s))."
echo "Product shape: OpenClaw channels → Hindsight bank ${BANK_ID} → Ollama (Hindsight-only LTM)."
