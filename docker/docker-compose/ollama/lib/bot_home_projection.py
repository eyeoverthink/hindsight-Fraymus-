#!/usr/bin/env python3
"""Render Fraymus bot-home Markdown projections from Hindsight API payloads.

Projections are human-readable mirrors of bank config / directives / pages.
They are never a second long-term memory write path — Hindsight remains authority.
"""

from __future__ import annotations

import json
from datetime import datetime, timezone
from typing import Any


def _as_dict(value: Any) -> dict[str, Any]:
    return value if isinstance(value, dict) else {}


def _as_list(value: Any) -> list[Any]:
    return value if isinstance(value, list) else []


def render_soul_projection(
    *,
    bank_id: str,
    config: dict[str, Any],
    directives: list[dict[str, Any]],
    exported_at: str | None = None,
) -> str:
    """Build SOUL.projection.md from bank missions + directives (Orca SOUL analogue)."""
    when = exported_at or datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    reflect = str(config.get("reflect_mission") or "").strip() or "(unset)"
    retain = str(config.get("retain_mission") or "").strip() or "(unset)"
    observations = str(config.get("observations_mission") or "").strip()

    lines = [
        f"# Fraymus soul projection (`{bank_id}`)",
        "",
        "> **Projection only.** Edit mission/directives in the Control Plane or via the",
        "> bank API — do not treat this file as long-term memory. Re-run `export-bot-home.sh`",
        "> to refresh. Hindsight bank `" + bank_id + "` is the sole LTM.",
        "",
        f"_Exported {when}_",
        "",
        "## Reflect mission",
        "",
        reflect,
        "",
        "## Retain mission",
        "",
        retain,
        "",
    ]
    if observations:
        lines.extend(["## Observations mission", "", observations, ""])

    lines.extend(["## Directives", ""])
    active = [d for d in directives if _as_dict(d).get("is_active", True)]
    active.sort(key=lambda d: (-int(_as_dict(d).get("priority") or 0), str(_as_dict(d).get("name") or "")))
    if not active:
        lines.append("_No active directives._")
        lines.append("")
    else:
        for item in active:
            d = _as_dict(item)
            name = str(d.get("name") or "unnamed").strip()
            content = str(d.get("content") or "").strip()
            priority = d.get("priority", 0)
            lines.append(f"### {name} (priority {priority})")
            lines.append("")
            lines.append(content or "_empty_")
            lines.append("")

    lines.extend(
        [
            "## Disposition",
            "",
            f"- empathy: `{config.get('disposition_empathy', '—')}`",
            f"- literalism: `{config.get('disposition_literalism', '—')}`",
            f"- skepticism: `{config.get('disposition_skepticism', '—')}`",
            "",
        ]
    )
    return "\n".join(lines)


def _walk_pages(nodes: list[Any], *, prefix: str = "") -> list[str]:
    rows: list[str] = []
    for raw in nodes:
        node = _as_dict(raw)
        name = str(node.get("name") or node.get("title") or "untitled").strip()
        kind = str(node.get("type") or node.get("node_type") or "page").strip()
        stale = node.get("is_stale")
        stale_note = ""
        if stale is True:
            stale_note = " _(stale)_"
        elif stale is False:
            stale_note = " _(fresh)_"
        path = f"{prefix}{name}"
        rows.append(f"- `{kind}` **{path}**{stale_note}")
        children = _as_list(node.get("children"))
        if children:
            rows.extend(_walk_pages(children, prefix=f"{path}/"))
    return rows


def render_pages_projection(
    *,
    bank_id: str,
    tree: dict[str, Any],
    control_plane_url: str,
    exported_at: str | None = None,
) -> str:
    """Build PAGES.md from GET .../pages/tree."""
    when = exported_at or datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    roots = _as_list(tree.get("roots"))
    lines = [
        f"# Knowledge Pages (`{bank_id}`)",
        "",
        "> Projection of the page tree. Edit/refresh pages in the Control Plane.",
        f"> CP: {control_plane_url}",
        "",
        f"_Exported {when}_",
        "",
    ]
    if not roots:
        lines.append("_No pages yet. Day N: `./enable-consolidation.sh` then `./seed-knowledge-pages.sh`._")
        lines.append("")
    else:
        lines.extend(_walk_pages(roots))
        lines.append("")
    return "\n".join(lines)


def render_memory_stub(*, bank_id: str, api_url: str, control_plane_url: str) -> str:
    """MEMORY.md analogue that refuses to become a second hippocampus."""
    return "\n".join(
        [
            f"# Memory (`{bank_id}`) — stub, not LTM",
            "",
            "Fraymus does **not** keep long-term memory in Markdown.",
            "Orca’s `MEMORY.md` maps here to **Hindsight** facts, observations,",
            "consolidation, mental models, and Knowledge Pages.",
            "",
            "| Surface | URL |",
            "|---|---|",
            f"| API | `{api_url}` |",
            f"| Control plane | `{control_plane_url}` |",
            f"| MCP (single-bank) | `{api_url.rstrip('/')}/mcp/{bank_id}/` |",
            "",
            "Nightly “tidy-up” ≈ bank observations + auto-consolidation",
            "(`./enable-consolidation.sh` after day-one verify).",
            "",
            "Do not paste secrets into this folder. Do not dual-write facts here.",
            "",
        ]
    )


def render_meta(
    *,
    bank_id: str,
    api_url: str,
    control_plane_url: str,
    exported_at: str | None = None,
) -> dict[str, Any]:
    when = exported_at or datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    return {
        "product": "fraymus-personal-os",
        "bank_id": bank_id,
        "api_url": api_url,
        "control_plane_url": control_plane_url,
        "mcp_url": f"{api_url.rstrip('/')}/mcp/{bank_id}/",
        "ltm": "hindsight-only",
        "runtime": "openclaw",
        "exported_at": when,
        "projection": True,
        "write_authority": "hindsight",
    }


def dumps_meta(meta: dict[str, Any]) -> str:
    return json.dumps(meta, indent=2) + "\n"
