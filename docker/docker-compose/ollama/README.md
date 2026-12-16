# Fraymus: personal OS memory (Hindsight + Ollama + clients)

End-to-end recipe for one **shared hippocampus** — the Fraymus personal OS MVP
(Orca-shaped principles, re-engineered; see **[PERSONAL-OS.md](./PERSONAL-OS.md)**):

1. Hindsight Docker daemon (API `:8888`, control plane `:9999`, embedded pg0)
2. Ollama for retain / reflect / consolidation (no cloud LLM keys)
3. Bank **`fraymus`** from the Personal Assistant template (sole LTM)
4. OpenClaw (day-one runtime + self-hosted channels) + coding-agents + Hermes → same URL + bank
5. Optional **bot-home** projections (`export-bot-home.sh`) for reviewable soul/pages — not a second memory

**Day one:** observations **OFF** (`HINDSIGHT_API_ENABLE_OBSERVATIONS=false`).  
**Day N:** `./enable-consolidation.sh` turns on observations, auto-consolidation, and Knowledge Pages.

No new plugins — this folder is compose + scripts + config overlays on top of:

| Client | Mode | Package |
|---|---|---|
| OpenClaw | External API + static `bankId` | `@vectorize-io/hindsight-openclaw` |
| Claude Code / Codex / … | `self-hosted` | `@vectorize-io/hindsight-coding-agents` |
| Hermes | `local_external` | `hindsight-integrations/hermes` |

Do **not** use OpenClaw embedded mode, coding-agents `daemon` mode, or Hermes `local_embedded` — each embeds its own profile DB and splits the brain.

## Architecture

```
OpenClaw / Claude Code / Codex / Hermes
        │  HTTP + MCP  /mcp/fraymus/
        ▼
┌───────────────────┐     ┌─────────────────┐
│ Hindsight :8888   │────▶│ Ollama :11434   │
│ CP        :9999   │     │ gpt-oss:20b     │
│ bank: fraymus     │     │ (tool-calling)  │
│ pg0 volume        │     │                 │
└───────────────────┘     └─────────────────┘
```

## Zero → shared memory (copy-paste)

From the **repo root** (or `cd docker/docker-compose/ollama` and drop the path prefix / use `make`).

### 1. Start the daemon

**Sidecar Ollama (Linux / CUDA-ready hosts):**

```bash
docker compose -f docker/docker-compose/ollama/docker-compose.yaml up -d
# or: make -C docker/docker-compose/ollama up

./docker/docker-compose/ollama/pull-model.sh          # default: gpt-oss:20b
./docker/docker-compose/ollama/bootstrap-fraymus-bank.sh
./docker/docker-compose/ollama/verify-fraymus.sh      # must PASS before clients matter
```

**Host Ollama (Apple Silicon / existing `ollama serve`):**

The Hindsight container reaches the host via `host.docker.internal`, so the host
daemon must accept that path — not only `127.0.0.1`. Prefer binding Ollama to the
Docker bridge / firewalling it rather than exposing inference to every LAN peer:

```bash
# Minimal: listen beyond loopback for Docker. Prefer a host firewall that allows
# only the Docker bridge (or keep Ollama off the LAN entirely).
OLLAMA_HOST=0.0.0.0 ollama serve
ollama pull gpt-oss:20b
docker compose -f docker/docker-compose/ollama/docker-compose.host-ollama.yaml up -d
./docker/docker-compose/ollama/bootstrap-fraymus-bank.sh
./docker/docker-compose/ollama/verify-fraymus.sh
```

Both compose files share project name `hindsight-ollama`, so the `pg_data` volume is reused when switching recipes.

| Surface | URL |
|---|---|
| API | http://127.0.0.1:8888 |
| Control plane | http://127.0.0.1:9999 |
| MCP (single-bank) | http://127.0.0.1:8888/mcp/fraymus/ |

Ports bind to **loopback** by default. This recipe has **no auth** — keep
`HINDSIGHT_BIND_ADDRESS=127.0.0.1` for personal use. If you must expose beyond
loopback, put an authenticated reverse proxy (or Hindsight API token / tenancy
extension) in front; do **not** publish `:8888`/`:9999` raw on an untrusted LAN.

### 2. Wire every client (same brain)

Fraymus is a **single-user** shared bank: every wired client reads/writes
`fraymus`. Do not point a multi-user OpenClaw gateway (or multi-tenant Hermes
chats) at this static bank without an explicit isolation policy — memories would
mix across people.

```bash
./docker/docker-compose/ollama/install-clients.sh
# or individually:
#   ./docker/docker-compose/ollama/install-openclaw.sh
#   ./docker/docker-compose/ollama/install-coding-agents.sh          # default: claude-code + codex
#   ./docker/docker-compose/ollama/install-coding-agents.sh claude-code
#   ./docker/docker-compose/ollama/install-hermes.sh
```

Installers load `docker/docker-compose/ollama/.env` when present (same file
compose uses). Override with exported env vars as needed.

What the installers do:

| Script | Action |
|---|---|
| `install-openclaw.sh` | `openclaw plugins install npm:@vectorize-io/hindsight-openclaw --force` → External API setup → merge [`examples/openclaw.fraymus.json`](./examples/openclaw.fraymus.json) + [`examples/openclaw.fraymus.personal-os.json`](./examples/openclaw.fraymus.personal-os.json) (`dynamicBankId: false`, `bankId: fraymus`, `skipOperationalSessions: true`) |
| `install-coding-agents.sh` | `npx @vectorize-io/hindsight-coding-agents install … --server self-hosted` → merge into `~/.hindsight/coding-agent.json` (`bankId: fraymus`, `manageBankConfig: false`) |
| `install-hermes.sh` | `hermes plugins install hindsight --enable` (if CLI present) → write `~/.hermes/hindsight/config.json` (`mode: local_external`, `bank_id: fraymus`) → `hermes config set memory.provider hindsight` (activates the provider; warns if `~/.hermes/.env` sets `HINDSIGHT_BANK_ID`) |

Day-one recall must include **`world` and `experience`**. OpenClaw / Hermes / coding-agents default to observation-only recall, which is empty while observations are off — the overlays fix that.

Restart the OpenClaw gateway after install so the memory slot reloads.

### 2b. Bot-home projection + doctor (personal OS shape)

```bash
./docker/docker-compose/ollama/export-bot-home.sh   # → ~/.fraymus/bot-home
./docker/docker-compose/ollama/doctor-personal-os.sh
# or: make -C docker/docker-compose/ollama export-bot-home doctor
```

`SOUL.projection.md` / `PAGES.md` are **one-way exports** from Hindsight. Edit
missions and directives in the Control Plane, then re-export. See
[`examples/bot-home/`](./examples/bot-home/) for Needs-you / channels runbooks.

### 3. Cross-agent verification checklist

1. `./verify-fraymus.sh` — API retain→recall on `fraymus` (automated).
2. OpenClaw: tell it a unique fact; confirm it under bank `fraymus` in the control plane (http://127.0.0.1:9999).
3. Claude Code / Hermes: ask for that fact without re-telling.
4. Reverse: retain in Claude Code → recall in OpenClaw.
5. Confirm writes land in the Docker `pg_data` volume — **not** `~/.hindsight/profiles/openclaw` or `coding-agent`.
6. Observations still **off** until step 4 below.

### 4. Enable consolidation + Knowledge Pages (after retain is proven)

When retain latency on your GPU is acceptable:

```bash
./docker/docker-compose/ollama/enable-consolidation.sh --update-clients
# host Ollama recipe:
#   ./docker/docker-compose/ollama/enable-consolidation.sh --host-ollama --update-clients
# also kick an immediate consolidate + wait for Operations in the CP:
#   ./docker/docker-compose/ollama/enable-consolidation.sh --update-clients --consolidate
```

This script:

1. Persists `HINDSIGHT_API_ENABLE_OBSERVATIONS=true` (and auto-consolidation) into this directory’s `.env` so later `make up` keeps the day-N setting
2. Recreates compose with observations on
3. `PATCH`es bank config: `enable_observations` + `enable_auto_consolidation`
4. Re-imports the Personal Assistant template with observations on
5. Seeds Knowledge Pages from [`examples/knowledge-pages.fraymus.json`](./examples/knowledge-pages.fraymus.json) (User Profile / Routines / Active Tasks)
6. Optionally merges `examples/*.consolidation.json` into client configs (`install-clients.sh --consolidation`) — a failed client update returns nonzero

Control plane notes (http://127.0.0.1:9999 → bank **fraymus**):

- **Bank Config** — confirm `enable_observations` / `enable_auto_consolidation`
- **Pages** — Knowledge Pages + mental models; they refresh after consolidation (`refresh_after_consolidation`)
- **Operations** — consolidation and page-refresh jobs (local Ollama can take minutes)
- **Memories / Observations** — raw facts vs consolidated observations

Expect slower retains (`LLM_MAX_CONCURRENT=1` + observation pass). Keep a **tool-calling** model (`gpt-oss:20b` default); reflect / mental-model refresh / pages degrade without tools.

## Makefile targets

```bash
make -C docker/docker-compose/ollama help
make -C docker/docker-compose/ollama up pull-model bootstrap verify
make -C docker/docker-compose/ollama install-clients
make -C docker/docker-compose/ollama export-bot-home doctor
make -C docker/docker-compose/ollama enable-consolidation
```

## Model / GPU

Default: **`gpt-oss:20b`** (repo blog-cited tool-calling model for reflect). Override:

```bash
HINDSIGHT_OLLAMA_MODEL=gpt-oss:20b docker compose -f docker/docker-compose/ollama/docker-compose.yaml up -d
HINDSIGHT_OLLAMA_MODEL=gpt-oss:20b ./docker/docker-compose/ollama/pull-model.sh
```

Default compose runs Ollama on CPU. For real retain throughput, uncomment the NVIDIA `deploy.resources` block in `docker-compose.yaml` (needs [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html)). `gpt-oss:20b` wants on the order of **~16 GB** VRAM/RAM.

Optional later: split retain vs reflect via hierarchical LLM config (`HINDSIGHT_API_REFLECT_LLM_*`) once one model is proven.

## Env template

See [`.env.example`](./.env.example). Copy to `.env` in this directory (compose and the Fraymus scripts both load it) or export overrides before `docker compose up` / the install scripts. `enable-consolidation.sh` writes the observations flags into `.env` for you.

## Failure modes

| Symptom | Likely cause | Fix |
|---|---|---|
| Recall empty across clients | Observation-only recall while observations off | Use day-one overlays / `install-*.sh` (world+experience) |
| Agents do not share memory | Dynamic banks / wrong bank id | Force static `bankId` / `bank_id` `fraymus` |
| Memories in wrong place | Embedded/daemon mode | Reinstall External API / self-hosted / local_external; delete stray `~/.hindsight/profiles/*` if needed |
| Reflect / pages fail | Model lacks tool calling | Switch to `gpt-oss:20b` (or another tool-capable Ollama model) |
| Retain stalls for minutes | Observations on + small GPU | Keep `LLM_MAX_CONCURRENT=1`; defer consolidation until day N |
| OpenClaw plugin wrong package | ClawHub third-party `hindsight` | Always `npm:@vectorize-io/hindsight-openclaw --force` |
| Hermes features missing | Catalog pin lag | See `hindsight-integrations/hermes/README.md`; pin SHA upstream if needed |
| Cron “forgets” | OpenClaw skips operational sessions | Configure `skipOperationalSessions` / patterns intentionally (plugin README) |

## File map

| Path | Role |
|---|---|
| `PERSONAL-OS.md` | Product principles + Orca→Fraymus architecture (locked decisions) |
| `docker-compose.yaml` | Sidecar Ollama + Hindsight |
| `docker-compose.host-ollama.yaml` | Host Ollama + Hindsight |
| `pull-model.sh` | Pull model into sidecar or `--host` |
| `bootstrap-fraymus-bank.sh` | Import PA template → bank `fraymus` |
| `verify-fraymus.sh` | Retain→recall smoke |
| `export-bot-home.sh` | One-way SOUL/PAGES projections → `~/.fraymus/bot-home` |
| `doctor-personal-os.sh` | Personal-OS invariant checks (static bank, no split brain) |
| `install-clients.sh` | Orchestrate all three clients |
| `install-openclaw.sh` / `install-coding-agents.sh` / `install-hermes.sh` | Per-client wiring |
| `enable-consolidation.sh` | Observations + auto-consolidation + pages |
| `seed-knowledge-pages.sh` | Create Knowledge Pages (idempotent by name) |
| `examples/*.fraymus.json` | Day-one client overlays |
| `examples/*.consolidation.json` | Post-consolidation client overlays |
| `examples/openclaw.fraymus.personal-os.json` | Additive personal-OS OpenClaw overlay |
| `examples/bot-home/` | Runbooks copied into bot-home exports |
| `examples/knowledge-pages.fraymus.json` | Page seed definitions |
| `Makefile` | `up` / `bootstrap` / `verify` / `export-bot-home` / `doctor` / … |
| `lib/merge_json.py` | Deep-merge helper for config installs |
| `lib/bot_home_projection.py` | Pure projection renderer (unit-tested) |

## Related

- Personal OS principles: [`PERSONAL-OS.md`](./PERSONAL-OS.md)
- Ollama tutorial: `hindsight-docs/blog/2026-03-10-run-hindsight-with-ollama.md`
- Shared OpenClaw ↔ Claude Code guide: `hindsight-docs/guides/2026-04-20-guide-openclaw-and-claude-code-shared-memory.md`
- Personal Assistant template: `hindsight-docs/src/data/templates/personal-assistant.json`
- OpenClaw plugin: `hindsight-integrations/openclaw/`
- Coding agents: `hindsight-integrations/coding-agents/README.md`
- Hermes: `hindsight-integrations/hermes/README.md`
- MCP: `hindsight-docs/docs/developer/mcp-server.md`
- llama.cpp sidecar (not Ollama): [`../local-llm/`](../local-llm/)
