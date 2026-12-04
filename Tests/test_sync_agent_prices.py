#!/usr/bin/env python3
"""Unit tests for Tools/sync_agent_prices.py."""

import pathlib
import sys
import unittest

TOOLS_DIR = pathlib.Path(__file__).resolve().parent.parent / "Tools"
sys.path.insert(0, str(TOOLS_DIR))

import sync_agent_prices as sync  # noqa: E402


class SyncAgentPricesTests(unittest.TestCase):
    def test_snapshot_before_family_update_keeps_own_rate_and_curated_fields(self) -> None:
        existing = [
            {
                "id": "claude-haiku-4-5",
                "input": 1.0,
                "output": 5.0,
                "cacheRead": 0.1,
                "cacheWrite": 1.25,
                "cacheWriteLong": 2,
            }
        ]
        # Snapshot arrives BEFORE the family entry whose price changes from 1.0 to 2.0.
        incoming = [
            {
                "id": "claude-haiku-4-5-20251001",
                "input": 1.0,
                "output": 5.0,
                "cacheRead": 0.1,
                "cacheWrite": 1.25,
            },
            {
                "id": "claude-haiku-4-5",
                "input": 2.0,
                "output": 5.0,
                "cacheRead": 0.1,
                "cacheWrite": 1.25,
            },
        ]
        merged = sync.merge_models(existing, incoming, prefix="claude-")
        by_id = {m["id"]: m for m in merged}
        self.assertIn("claude-haiku-4-5-20251001", by_id)
        self.assertEqual(by_id["claude-haiku-4-5-20251001"]["input"], 1.0)
        self.assertEqual(by_id["claude-haiku-4-5-20251001"]["cacheWriteLong"], 2)
        self.assertEqual(by_id["claude-haiku-4-5"]["input"], 2.0)

    def test_existing_snapshot_preserved_when_family_only_update_diverges(self) -> None:
        existing = [
            {"id": "gpt-4o", "input": 5.0, "output": 15.0, "cacheRead": 2.5},
            {"id": "gpt-4o-2024-05-13", "input": 5.0, "output": 15.0, "cacheRead": 2.5},
        ]
        incoming = [
            {"id": "gpt-4o", "input": 2.5, "output": 10.0, "cacheRead": 1.25},
        ]
        merged = sync.merge_models(existing, incoming, prefix=None)
        by_id = {m["id"]: m for m in merged}
        self.assertIn("gpt-4o-2024-05-13", by_id)
        self.assertEqual(by_id["gpt-4o-2024-05-13"]["input"], 5.0)
        self.assertEqual(by_id["gpt-4o"]["input"], 2.5)

    def test_snapshot_matching_final_family_rates_is_dropped(self) -> None:
        existing = [
            {
                "id": "claude-haiku-4-5",
                "input": 1.0,
                "output": 5.0,
                "cacheRead": 0.1,
                "cacheWrite": 1.25,
                "cacheWriteLong": 2,
            }
        ]
        incoming = [
            {
                "id": "claude-haiku-4-5-20251001",
                "input": 2.0,
                "output": 10.0,
                "cacheRead": 0.2,
                "cacheWrite": 2.5,
            },
            {
                "id": "claude-haiku-4-5",
                "input": 2.0,
                "output": 10.0,
                "cacheRead": 0.2,
                "cacheWrite": 2.5,
            },
        ]
        merged = sync.merge_models(existing, incoming, prefix="claude-")
        ids = [m["id"] for m in merged]
        self.assertEqual(ids, ["claude-haiku-4-5"])
        self.assertEqual(merged[0]["cacheWriteLong"], 2)

    def test_explicit_cache_write_equal_to_input_is_retained(self) -> None:
        normalized = sync.normalize_entry(
            "claude-test", {"input": 2.0, "output": 10.0, "cache_read": 0.2, "cache_write": 2.0}
        )
        self.assertIsNotNone(normalized)
        self.assertEqual(normalized["cacheWrite"], 2.0)

        existing = [
            {
                "id": "claude-test",
                "input": 3.0,
                "output": 15.0,
                "cacheRead": 0.3,
                "cacheWrite": 3.75,
            }
        ]
        merged = sync.merge_models(existing, [normalized], prefix="claude-")
        self.assertEqual(merged[0]["cacheWrite"], 2.0)

        absent = sync.normalize_entry(
            "claude-test", {"input": 2.0, "output": 10.0, "cache_read": 0.2}
        )
        self.assertNotIn("cacheWrite", absent)
        preserved = sync.merge_models(existing, [absent], prefix="claude-")
        self.assertEqual(preserved[0]["cacheWrite"], 3.75)


if __name__ == "__main__":
    unittest.main()
