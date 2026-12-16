#!/usr/bin/env python3
"""Unit tests for bot-home projection helpers (no API / Docker / pytest required)."""

from __future__ import annotations

import unittest

from bot_home_projection import (
    dumps_meta,
    render_memory_stub,
    render_meta,
    render_pages_projection,
    render_soul_projection,
)


class BotHomeProjectionTests(unittest.TestCase):
    def test_soul_projection_includes_missions_and_sorted_directives(self) -> None:
        text = render_soul_projection(
            bank_id="fraymus",
            config={
                "reflect_mission": "Know the user.",
                "retain_mission": "Extract preferences.",
                "observations_mission": "Track routines.",
                "disposition_empathy": 4,
                "disposition_literalism": 3,
                "disposition_skepticism": 2,
            },
            directives=[
                {"name": "Low", "content": "low", "priority": 1, "is_active": True},
                {"name": "High", "content": "high", "priority": 10, "is_active": True},
                {"name": "Off", "content": "gone", "priority": 99, "is_active": False},
            ],
            exported_at="2026-12-16T00:00:00Z",
        )
        self.assertIn("Know the user.", text)
        self.assertIn("Extract preferences.", text)
        self.assertIn("Track routines.", text)
        self.assertIn("### High (priority 10)", text)
        self.assertLess(text.index("High"), text.index("Low"))
        self.assertNotIn("### Off", text)
        self.assertIn("Projection only", text)
        self.assertIn("empathy: `4`", text)

    def test_pages_projection_walks_tree(self) -> None:
        text = render_pages_projection(
            bank_id="fraymus",
            tree={
                "roots": [
                    {
                        "name": "Root",
                        "type": "folder",
                        "children": [{"name": "User Profile", "type": "page", "is_stale": True}],
                    }
                ]
            },
            control_plane_url="http://127.0.0.1:9999",
            exported_at="2026-12-16T00:00:00Z",
        )
        self.assertIn("`folder` **Root**", text)
        self.assertIn("`page` **Root/User Profile** _(stale)_", text)

    def test_memory_stub_refuses_markdown_ltm(self) -> None:
        text = render_memory_stub(
            bank_id="fraymus",
            api_url="http://localhost:8888",
            control_plane_url="http://localhost:9999",
        )
        self.assertIn("not LTM", text)
        self.assertIn("/mcp/fraymus/", text)
        self.assertIn("dual-write", text)

    def test_meta_marks_hindsight_write_authority(self) -> None:
        meta = render_meta(
            bank_id="fraymus",
            api_url="http://localhost:8888",
            control_plane_url="http://localhost:9999",
            exported_at="2026-12-16T00:00:00Z",
        )
        self.assertEqual(meta["ltm"], "hindsight-only")
        self.assertEqual(meta["write_authority"], "hindsight")
        self.assertEqual(meta["runtime"], "openclaw")
        self.assertIn('"projection": true', dumps_meta(meta))


if __name__ == "__main__":
    raise SystemExit(unittest.main())
