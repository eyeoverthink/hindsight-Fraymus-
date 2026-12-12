# Fraymus stack: Hindsight + Ollama (shared memory daemon)

Self-hosted **shared hippocampus** for OpenClaw, coding agents, and Hermes:

- Hindsight Docker image (API `:8888`, control plane `:9999`, embedded pg0)
- Ollama for retain / reflect (local, no cloud LLM keys)
- One bank: **`fraymus`**, seeded from the Personal Assistant template
- **Observations OFF day one** (`HINDSIGHT_API_ENABLE_OBSERVATIONS=false`)

This is config + compose glue only — no new plugins. Official clients:

| Client | Mode | Package / docs |
|---|---|---|
| OpenClaw | External API + static `bankId` | `hindsight-integrations/openclaw` → `@vectorize-io/hindsight-openclaw` |
| Claude Code / Codex / … | `self-hosted` | `hindsight-integrations/coding-agents` |
| Hermes | `local_external` | `hindsight-integrations/hermes` |

Do **not** use OpenClaw embedded mode or coding-agents `daemon` mode if you want one shared brain — each embeds its own profile DB.

## Architecture

```
OpenClaw / Claude Code / Codex / Hermes
        │  HTTP + MCP  /mcp/fraymus/
        ▼
┌───────────────────┐     ┌─────────────────┐
│ Hindsight :8888   │────▶│ Ollama :11434   │
│ bank: fraymus     │     │ gpt-oss:20b     │
│ pg0 volume        │     │ (tool-calling)  │
└───────────────────┘     └─────────────────┘
```

## Quick start (Ollama sidecar)

```bash
# From the repo root
docker compose -f docker/docker-compose/ollama/docker-compose.yaml up -d

# First boot: pull the tool-calling model into the sidecar (~several GB)
./docker/docker-compose/ollama/pull-model.sh

# Create bank fraymus + Personal Assistant template (observations forced off)
./docker/docker-compose/ollama/bootstrap-fraymus-bank.sh

# Retain → recall smoke (world + experience; observations still off)
./docker/docker-compose/ollama/verify-fraymus.sh
```

- API: http://127.0.0.1:8888 (loopback-bound by default; set `HINDSIGHT_BIND_ADDRESS=0.0.0.0` only if you intentionally expose on the LAN — there is no auth on this recipe)
- Control plane: http://127.0.0.1:9999  
- MCP (single-bank): http://127.0.0.1:8888/mcp/fraymus/

Day-one note: the Personal Assistant template still seeds mental models / page-like refresh hooks, but with observations off those models only refresh when consolidation runs. Until you enable observations, treat them as inert seeds — use retain/recall (world + experience), not pages/mental-model freshness, as the day-one memory path.

### Model choice

Default: **`gpt-oss:20b`** (repo blog-cited tool-calling model for reflect). Override:

```bash
HINDSIGHT_OLLAMA_MODEL=gpt-oss:20b docker compose -f docker/docker-compose/ollama/docker-compose.yaml up -d
HINDSIGHT_OLLAMA_MODEL=gpt-oss:20b ./docker/docker-compose/ollama/pull-model.sh
```

Reflect, mental-model refresh, and pages need **tool calling**. A non-tool model may retain/recall but fail reflect. Optional later: split retain vs reflect models via hierarchical LLM config (`HINDSIGHT_API_REFLECT_LLM_*`) once one model is proven — not required day one.

### GPU

The default compose runs Ollama on CPU. For real retain throughput, uncomment the NVIDIA `deploy.resources` block in `docker-compose.yaml` (needs [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html)). `gpt-oss:20b` wants on the order of **~16 GB** VRAM/RAM.

### Host Ollama (Apple Silicon / existing daemon)

Ollama’s default listen address is loopback-only. The Hindsight container reaches the host via `host.docker.internal`, so the host daemon must accept non-loopback connections:

```bash
OLLAMA_HOST=0.0.0.0 ollama serve   # if not already listening on 0.0.0.0
ollama pull gpt-oss:20b
docker compose -f docker/docker-compose/ollama/docker-compose.host-ollama.yaml up -d
./docker/docker-compose/ollama/bootstrap-fraymus-bank.sh
./docker/docker-compose/ollama/verify-fraymus.sh
```

Both compose files use project name `hindsight-ollama`, so the `pg_data` volume is shared when switching between sidecar and host-Ollama recipes on the same machine.

## Wire clients (same URL + bank)

Example snippets live in [`examples/`](./examples/). Day-one recall must include **`world` and `experience`** — OpenClaw’s default `recallTypes: ["observation"]` would look empty while observations are off.

### OpenClaw (External API)

```bash
openclaw plugins install npm:@vectorize-io/hindsight-openclaw --force

npx --package @vectorize-io/hindsight-openclaw hindsight-openclaw-setup \
  --mode api --api-url http://localhost:8888 --no-token

openclaw config set plugins.slots.memory hindsight-openclaw
openclaw config set plugins.entries.hindsight-openclaw.config.dynamicBankId false
openclaw config set plugins.entries.hindsight-openclaw.config.bankId fraymus
openclaw config set plugins.entries.hindsight-openclaw.config.recallTypes '["world","experience"]'
```

Or merge [`examples/openclaw.fraymus.json`](./examples/openclaw.fraymus.json) into `~/.openclaw/openclaw.json`.

Full reference: [OpenClaw integration docs](https://hindsight.ai/oss/sdks/integrations/openclaw) and the [OpenClaw ↔ Claude Code shared-memory guide](https://hindsight.ai/oss/guides/2026/04/20/guide-openclaw-and-claude-code-shared-memory).

### Coding agents (Claude Code, Codex, …)

```bash
npx @vectorize-io/hindsight-coding-agents install claude-code \
  --server self-hosted --api-url http://localhost:8888
```

Merge [`examples/coding-agents.fraymus.json`](./examples/coding-agents.fraymus.json) into the coding-agents config (sets `bankId: fraymus`, `manageBankConfig: false` so coding agents do not reshape the shared PA bank, `autoInject: "recall"`, and `recallOptions.types` to `world`/`experience` while observations are off). Do **not** use `--server daemon`.

### Hermes

```bash
hermes plugins install hindsight
hermes memory setup   # choose local_external → http://localhost:8888, bank_id fraymus
```

See [`examples/hermes.fraymus.json`](./examples/hermes.fraymus.json).

## Verification checklist

1. `./verify-fraymus.sh` — API retain→recall on `fraymus` (automated).
2. OpenClaw: tell it a unique fact; confirm it appears under bank `fraymus` in the control plane.
3. Claude Code / Hermes: ask for that fact (same bank) without re-telling.
4. Reverse: retain in Claude Code → recall in OpenClaw.
5. Confirm writes land in the Docker `pg_data` volume — not `~/.hindsight/profiles/openclaw` or `coding-agent`.
6. Observations still **off** until you deliberately enable them (below).

## Enabling observations later

When retain latency on your GPU is acceptable:

1. Recreate with observations enabled (compose reads the env var; day-one default is `false`):

   ```bash
   HINDSIGHT_API_ENABLE_OBSERVATIONS=true docker compose \
     -f docker/docker-compose/ollama/docker-compose.yaml up -d
   ```

2. Re-apply the bank template with observations on:

   ```bash
   ENABLE_OBSERVATIONS=true ./docker/docker-compose/ollama/bootstrap-fraymus-bank.sh
   ```

3. Update client recall to prefer consolidated memory, e.g. OpenClaw:

   ```json
   "recallTypes": ["observation", "world", "experience"],
   "preferObservations": true
   ```

After observations are on, mental models / pages seeded by the Personal Assistant template can refresh after consolidation as designed.

## Related

- Ollama tutorial: `hindsight-docs/blog/2026-03-10-run-hindsight-with-ollama.md`
- Personal Assistant template: `hindsight-docs/src/data/templates/personal-assistant.json`
- llama.cpp sidecar (not Ollama): [`../local-llm/`](../local-llm/)
