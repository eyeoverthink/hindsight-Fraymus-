# Channels (OpenClaw self-hosted)

Fraymus day-one channels are **OpenClaw’s** channel plugins — not Orca Cloud.

## Shape

```
Slack / Discord / …  →  OpenClaw gateway  →  hindsight-openclaw  →  bank fraymus
```

Every channel session should hit the **same** static bank (`dynamicBankId: false`,
`bankId: fraymus`). That is what `install-openclaw.sh` pins.

## Setup sketch

1. Install/configure the channel on the OpenClaw host (see OpenClaw docs).
2. Keep Fraymus memory wiring via `./install-openclaw.sh` (External API).
3. Restart `openclaw gateway` after config changes.
4. Send a unique fact on the channel → confirm it under bank `fraymus` in the CP.

## Single-user warning

This recipe is a **single-user** shared hippocampus. Do not point a multi-user
OpenClaw gateway at static `fraymus` without an isolation policy
(`dynamicBankId` / `agentBankMap`) — memories would mix across people.

## Out of MVP

- Orca Cloud connectors (Slack/GitHub/Linear pull model)
- Mobile companion / Remote Orca Server pairing
- Agent-IDE worktree workers per channel job
