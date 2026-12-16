# Fraymus bot-home

Local, reviewable mirror of the personal assistant — the Fraymus analogue of an
Orca bot folder (`SOUL.md` / `MEMORY.md`), **without** turning Markdown into LTM.

| File | Meaning |
|---|---|
| `SOUL.projection.md` | Bank missions + directives (exported from Hindsight) |
| `MEMORY.md` | Stub pointing at the Control Plane / MCP — **not** a fact store |
| `PAGES.md` | Knowledge Page tree projection |
| `NEEDS-YOU.md` | How approvals / “Needs you” work with OpenClaw |
| `CHANNELS.md` | Self-hosted OpenClaw channels (day-one) |
| `meta.json` | Export metadata (`write_authority: hindsight`) |

Refresh with:

```bash
./docker/docker-compose/ollama/export-bot-home.sh
# default out: ~/.fraymus/bot-home
```

**Never** dual-write facts into this folder. Edit soul/directives/pages in the
Control Plane (http://127.0.0.1:9999) or via the bank API, then re-export.
