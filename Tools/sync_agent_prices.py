#!/usr/bin/env python3
"""Sync Resources/agent-prices.json from models.dev/api.json.

Preserves hand-curated subscription plans, tier schedules, webSearch,
usOnlyMultiplier, and existing entries while adding/updating model pricing
from the open models.dev catalog.
"""

from __future__ import annotations

import datetime
import json
import pathlib
import re
import sys
import urllib.request

CATALOG_URL = "https://models.dev/api.json"
PRICES_PATH = pathlib.Path(__file__).resolve().parent.parent / "Resources" / "agent-prices.json"
VALID_ID = re.compile(r"^[a-z0-9._-]{1,64}$")
SNAPSHOT_RE = re.compile(r"^(.+)-(\d{8}|\d{4}-\d{2}-\d{2})$")


def fetch_catalog(url: str = CATALOG_URL) -> dict:
    req = urllib.request.Request(url, headers={"User-Agent": "Lattice-PriceSync/1.0"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def normalize_entry(model_id: str, cost: dict) -> dict | None:
    if not VALID_ID.match(model_id):
        return None
    inp = cost.get("input")
    out = cost.get("output")
    if not isinstance(inp, (int, float)) or not isinstance(out, (int, float)):
        return None
    if not (0 <= inp <= 1000 and 0 <= out <= 1000):
        return None
    cache_read = cost.get("cache_read", inp)
    if not isinstance(cache_read, (int, float)) or not (0 <= cache_read <= 1000):
        cache_read = inp
    entry: dict = {
        "id": model_id,
        "input": round(float(inp), 6),
        "output": round(float(out), 6),
        "cacheRead": round(float(cache_read), 6),
    }
    cache_write = cost.get("cache_write")
    if isinstance(cache_write, (int, float)) and 0 <= cache_write <= 1000:
        entry["cacheWrite"] = round(float(cache_write), 6)
    return entry


CURATED_FIELDS = ("cacheWriteLong", "longContext", "fastMultiplier", "ultrafast")


def same_base_rates(a: dict, b: dict) -> bool:
    return (
        a.get("input") == b.get("input")
        and a.get("output") == b.get("output")
        and a.get("cacheRead") == b.get("cacheRead")
        and a.get("cacheWrite", a.get("input")) == b.get("cacheWrite", b.get("input"))
    )


def snapshot_base(model_id: str, family_map: dict[str, dict]) -> dict | None:
    match = SNAPSHOT_RE.match(model_id)
    if not match:
        return None
    return family_map.get(match.group(1))


def merge_models(existing: list[dict], incoming: list[dict], prefix: str | None,
                 exclude_ids: set[str] | None = None) -> list[dict]:
    excluded = exclude_ids or set()
    by_id: dict[str, dict] = {m["id"]: dict(m) for m in existing if m["id"] not in excluded}
    new_snapshots: dict[str, dict] = {}

    # Pass 1: apply every incoming rate update and collect non-snapshot inserts
    # before making any snapshot deduplication decisions.
    for entry in incoming:
        mid = entry["id"]
        if mid in excluded:
            continue
        if prefix is not None and not mid.startswith(prefix):
            continue
        if prefix is None and mid.startswith("claude-"):
            continue
        if mid in by_id:
            # Update base rates while preserving hand-authored multipliers/longContext.
            by_id[mid]["input"] = entry["input"]
            by_id[mid]["output"] = entry["output"]
            by_id[mid]["cacheRead"] = entry["cacheRead"]
            if "cacheWrite" in entry:
                by_id[mid]["cacheWrite"] = entry["cacheWrite"]
        elif SNAPSHOT_RE.match(mid):
            new_snapshots[mid] = entry
        else:
            by_id[mid] = dict(entry)

    # Pass 2: insert new snapshot entries with missing curated fields inherited
    # from their base family entry.
    for mid, entry in new_snapshots.items():
        merged = dict(entry)
        base = snapshot_base(mid, by_id)
        if base is not None:
            for field in CURATED_FIELDS:
                if field in base and field not in merged:
                    merged[field] = base[field]
        by_id[mid] = merged

    # Pass 3: drop redundant snapshots whose rates equal their family's final rates
    # so AgentPricing falls back to the family entry cleanly.
    for mid in list(by_id.keys()):
        base = snapshot_base(mid, by_id)
        if base is not None and same_base_rates(by_id[mid], base):
            del by_id[mid]

    return sorted(by_id.values(), key=lambda m: m["id"])


def extract_provider_models(catalog: dict, provider_key: str) -> list[dict]:
    provider = catalog.get(provider_key, {})
    models = provider.get("models", {})
    out: list[dict] = []
    for raw_id, info in models.items():
        if not isinstance(info, dict):
            continue
        cost = info.get("cost")
        if not isinstance(cost, dict):
            continue
        mid = raw_id.lower().split("/")[-1]
        entry = normalize_entry(mid, cost)
        if entry:
            out.append(entry)
    return out


def main() -> int:
    current = json.loads(PRICES_PATH.read_text(encoding="utf-8"))
    catalog = fetch_catalog()

    claude_incoming = extract_provider_models(catalog, "anthropic")
    openai_incoming = extract_provider_models(catalog, "openai")
    google_incoming = extract_provider_models(catalog, "google")

    tiered_ids = {m["id"] for m in current["codex"].get("tieredModels", []) if isinstance(m, dict) and "id" in m}
    updated = json.loads(json.dumps(current))
    updated["claude"]["models"] = merge_models(current["claude"]["models"], claude_incoming, prefix="claude-")
    updated["codex"]["models"] = merge_models(current["codex"]["models"], openai_incoming, prefix=None, exclude_ids=tiered_ids)
    google_existing = current.get("google", {}).get("models", [])
    updated.setdefault("google", {})["models"] = merge_models(google_existing, google_incoming, prefix="gemini-")

    # Only bump updated date when pricing data actually changed.
    comparable_old = {k: v for k, v in current.items() if k != "updated"}
    comparable_new = {k: v for k, v in updated.items() if k != "updated"}
    if comparable_old == comparable_new:
        print("No model pricing changes detected.")
        return 0

    updated["updated"] = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d")
    PRICES_PATH.write_text(json.dumps(updated, indent=2) + "\n", encoding="utf-8")
    print(f"Updated {PRICES_PATH} ({updated['updated']}).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
