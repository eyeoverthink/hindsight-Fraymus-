# Needs you (Fraymus / OpenClaw)

Orca surfaces decisions under **Needs you**. Fraymus MVP keeps that in the
**OpenClaw / agent permission UX**, not in Hindsight.

## What to do when the assistant blocks

1. Open the OpenClaw session that asked for approval (gateway UI / channel thread).
2. Approve, deny, or answer in your own words.
3. Confirm any lasting preference was retained into bank `fraymus` (Control Plane → Memories).

## Memory vs approvals

| Concern | System |
|---|---|
| “Remember that I prefer X” | Hindsight retain (bank `fraymus`) |
| “May I run this command / send this message?” | OpenClaw / agent permission mode |
| Consolidation / page refresh jobs | Control Plane → Operations |

Hindsight tools (`hindsight_reflect`, page tools, …) must not be treated as a
bypass for agent sandbox or channel permissions.

## Cron / heartbeat

Day-one Fraymus keeps `skipOperationalSessions: true` on the OpenClaw memory
plugin so cron/heartbeat/subagent sessions do **not** retain or recall by
default. That avoids silent memory writes from automation.

To let a schedule **read** memory without writing, see the OpenClaw plugin
README (`skipOperationalSessions: false` + `statelessSessionPatterns`).
Only change that after `./verify-fraymus.sh` passes and you have a deliberate
automation policy.
