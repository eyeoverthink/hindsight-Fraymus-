# Fraymus personal OS

Orca-shaped **product principles**, re-engineered onto the shipped Fraymus stack
(Hindsight + OpenClaw + Ollama). This is not a fork of [stablyai/orca](https://github.com/stablyai/orca)
and not a thin wrapper around it.

## Locked decisions (2026-12-16)

| Decision | Choice |
|---|---|
| Base strategy | **Re-engineer** Orca principles into Fraymus |
| Runtime (day one) | **OpenClaw** (self-hosted channels) |
| Long-term memory | **Hindsight-only**, bank `fraymus` |
| Scope | **Personal OS MVP** (defer agent-IDE / worktrees / mobile orchestration) |
| Channels | OpenClaw self-hosted first (no Orca Cloud dependency for LTM) |

## Principles (abstracted from Orca)

1. **One durable identity** — the personal assistant is the bank `fraymus`, not a chat session.
2. **BYO agents** — OpenClaw, Claude Code, Codex, Hermes point at the same hippocampus; Fraymus does not own model billing.
3. **Channels are first-class** — ask where you already work (OpenClaw Slack/Discord/…); memory stays in Hindsight.
4. **Needs you** — approvals and human decisions stay in the OpenClaw / agent UX; memory tools never silently escalate privileges.
5. **Memory is reviewable** — Control Plane + optional **bot-home projections** (Markdown exports). Projections are **not** a second write path.
6. **Background loops are deliberate** — consolidation / Knowledge Pages after retain is proven; cron/heartbeat skip memory by default (`skipOperationalSessions`).
7. **Always-on host** — compose on a machine that stays awake; laptop sleep kills channel reachability.
8. **No split brain** — External API / self-hosted / `local_external` only. Never OpenClaw embedded, coding-agents `daemon`, or Hermes `local_embedded` for Fraymus.

## Architecture map (Orca → Fraymus)

```
OpenClaw channels (self-hosted)          Claude Code / Codex / Hermes
        │                                         │
        │  hindsight-openclaw plugin              │  self-hosted / local_external
        └──────────────────┬──────────────────────┘
                           ▼
              ┌────────────────────────────┐
              │  Hindsight bank: fraymus   │  ← sole LTM
              │  API :8888  CP :9999       │
              │  MCP /mcp/fraymus/         │
              └─────────────┬──────────────┘
                            │
                            ▼
                     Ollama :11434
```

| Orca concept | Fraymus equivalent |
|---|---|
| Bot folder | Bank `fraymus` + optional `~/.fraymus/bot-home/` projection |
| `SOUL.md` | Bank `reflect_mission` / `retain_mission` + **directives** (export: `SOUL.projection.md`) |
| `MEMORY.md` + tidy-up | Facts → observations → consolidation; Knowledge Pages / mental models |
| Needs you | OpenClaw approval / agent permission modes + CP Operations |
| Connectors / Orca Cloud | OpenClaw channel plugins (self-hosted) |
| Workers / worktrees | **Deferred** (out of MVP) |
| Remote Orca Server | Always-on host running this compose + `openclaw gateway` |
| Import from OpenClaw | Already *on* OpenClaw — no import step for day one |

## Non-goals (MVP)

- No Electron IDE fork into this monorepo
- No replacing Hindsight with Markdown LTM
- No Orca Cloud dependency for core memory
- No dual-write `MEMORY.md` ↔ Hindsight
- No new memory plugins unless an unavoidable gap appears

## Make the shape real (commands)

```bash
# Daemon + bank (already on main)
make -C docker/docker-compose/ollama up pull-model bootstrap verify

# OpenClaw → static bank + personal-OS overlay
make -C docker/docker-compose/ollama install-openclaw

# Export reviewable projections (one-way; Hindsight remains authority)
make -C docker/docker-compose/ollama export-bot-home

# Invariant doctor (API, bank, OpenClaw static bank, split-brain warn)
make -C docker/docker-compose/ollama doctor
```

## Related files

| Path | Role |
|---|---|
| [README.md](./README.md) | Zero → shared memory install recipe |
| [examples/bot-home/](./examples/bot-home/) | Static runbooks copied into bot-home |
| [examples/openclaw.fraymus.personal-os.json](./examples/openclaw.fraymus.personal-os.json) | Additive OpenClaw overlay |
| `export-bot-home.sh` / `doctor-personal-os.sh` | Glue that materializes the product shape |
| `lib/bot_home_projection.py` | Pure projection renderer (unit-tested) |
