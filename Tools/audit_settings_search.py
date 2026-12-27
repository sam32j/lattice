#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Samuel Ji

"""Inventory script for Settings Search audit.

Lists every SettingsCard, DataSettingsSection, .settingsSearchable, and
.settingsSearchAliases annotation across Settings views (including dedicated
UI views mounted by SettingsView+Detail.swift), along with any section anchors
and visibility conditions attached to each card or tag.
"""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "Tools"))
import generate_settings_search as gen  # noqa: E402

UI_DIR = ROOT / "Sources/Lattice/UI"
EXTRA_DIRS = [
    UI_DIR / "Settings",
    UI_DIR / "Media",
    UI_DIR / "Cleaner",
    UI_DIR / "ProcessManager",
]


def line_number(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


def find_matching_brace(text: str, open_brace: int) -> int:
    depth = 0
    i = open_brace
    n = len(text)
    in_str = False
    while i < n:
        ch = text[i]
        if in_str:
            if ch == "\\" and i + 1 < n:
                i += 2
                continue
            if ch == '"':
                in_str = False
            i += 1
            continue
        if ch == '"':
            in_str = True
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return n - 1


def extract_modifier_chain(clean: str, raw: str, end_of_expr: int) -> tuple[str, str]:
    """Return the modifier chain text immediately following a view block."""
    i = end_of_expr + 1
    n = len(clean)
    start = i
    while i < n:
        # Skip whitespace
        while i < n and clean[i] in " \t\r\n":
            i += 1
        if i >= n or clean[i] != ".":
            break
        # Advance through `.identifier`
        i += 1
        while i < n and (clean[i].isalnum() or clean[i] == "_"):
            i += 1
        # Optional call arguments (...)
        while i < n and clean[i] in " \t":
            i += 1
        if i < n and clean[i] == "(":
            _, close_p = gen.extract_balanced_parens(clean, i)
            i = close_p + 1
        # Optional trailing closure { ... }
        j = i
        while j < n and clean[j] in " \t":
            j += 1
        if j < n and clean[j] == "{":
            i = find_matching_brace(clean, j) + 1
    return clean[start:i], raw[start:i]


def find_card_blocks(
    path: pathlib.Path,
    clean: str,
    raw: str,
    tagged_member_symbols: set[tuple[str, str]],
    tagged_struct_symbols: set[str],
) -> list[dict[str, object]]:
    """Find SettingsCard(...) { ... } and DataSettingsSection(...) { ... } blocks."""
    results: list[dict[str, object]] = []
    pattern = re.compile(r"\b(SettingsCard|DataSettingsSection)\s*(?:\(|(?=\{))")
    for m in pattern.finditer(clean):
        kind = m.group(1)
        pos = m.start()
        ln = line_number(clean, pos)
        title = ""
        idx = m.end() - 1
        if clean[idx] == "(":
            arg_str, close_p = gen.extract_balanced_parens(raw, idx)
            args = gen.split_top_level_args(gen.strip_comments_preserving_strings(arg_str))
            for arg in args:
                if arg.startswith("title:"):
                    title = " ".join(arg.split(":", 1)[1].strip().split())
                    break
            idx = close_p + 1
        else:
            idx = m.end()

        # Skip whitespace/trailing closures to find end of the card expression.
        n = len(clean)
        last_close = idx - 1
        while True:
            j = idx
            while j < n and clean[j] in " \t\r\n":
                j += 1
            if j < n and clean[j] == "{":
                last_close = find_matching_brace(clean, j)
                idx = last_close + 1
                continue
            # Check for additional labeled trailing closure like `} headerAccessory: {` or `} content: {`
            lbl = re.match(r"([A-Za-z_][A-Za-z0-9_]*)\s*:\s*\{", clean[j:])
            if lbl:
                brace_pos = j + lbl.end() - 1
                last_close = find_matching_brace(clean, brace_pos)
                idx = last_close + 1
                continue
            break

        mod_clean, mod_raw = extract_modifier_chain(clean, raw, last_close)
        # Also inspect inner body for anchors/tags
        inner_clean = clean[pos : last_close + 1]
        has_tag_outer = bool(gen.SEARCHABLE_RE.search(mod_clean))
        has_tag_inner = bool(gen.SEARCHABLE_RE.search(inner_clean))
        has_tag_call_site = gen.is_card_call_site_tagged(
            path, clean, pos, tagged_member_symbols, tagged_struct_symbols
        )
        anchors = re.findall(r"\.settings(?:Form)?SectionAnchor\(\s*(\.[A-Za-z0-9_]+)", mod_clean)
        inner_anchors = re.findall(r"\.settings(?:Form)?SectionAnchor\(\s*(\.[A-Za-z0-9_]+)", inner_clean)
        shown_when = re.findall(r"shownWhen:\s*([^,\)]+)", mod_raw)
        shown_if = re.findall(r"shownIf:\s*([^,\)]+)", mod_raw)
        opt_out = gen.has_ignore_directive(raw, pos)

        if has_tag_outer:
            tagged_state = "outer"
        elif has_tag_inner:
            tagged_state = "inner-only"
        elif has_tag_call_site:
            tagged_state = "call-site"
        else:
            tagged_state = "NO"

        results.append(
            {
                "line": ln,
                "kind": kind,
                "title": title or "(untitled)",
                "tagged": tagged_state,
                "anchors": anchors or ([f"inner:{a}" for a in inner_anchors] if inner_anchors else []),
                "conditions": shown_when + shown_if,
                "opt_out": opt_out,
            }
        )
    return results


def main() -> int:
    raw_files: dict[pathlib.Path, str] = {}
    clean_files: dict[pathlib.Path, str] = {}
    for directory in EXTRA_DIRS:
        if not directory.exists():
            continue
        for path in sorted(directory.glob("*.swift")):
            if path.name in {
                "SettingsSearchCatalog.generated.swift",
                "SettingsSearchAnnotation.swift",
                "SettingsCard.swift",
                "DataPermissionsStyle.swift",
            }:
                continue
            raw = path.read_text()
            raw_files[path] = raw
            clean_files[path] = gen.strip_comments_and_strings_for_structure(raw)

    roots = gen.parse_detail_roots()
    structs = gen.find_view_structs(clean_files)
    file_pages = gen.resolve_file_pages(clean_files, roots, structs)
    tagged_file_symbols, tagged_struct_symbols = gen.collect_tagged_symbols(clean_files)

    rows: list[tuple[str, str, str, str, str, str, str]] = []
    untagged_count = 0
    total_cards = 0

    for path in sorted(clean_files.keys()):
        clean = clean_files[path]
        raw = raw_files[path]
        page = file_pages.get(path, "(unowned)")
        rel = str(path.relative_to(ROOT))

        # Cards
        for card in find_card_blocks(path, clean, raw, tagged_file_symbols, tagged_struct_symbols):
            total_cards += 1
            tagged = str(card["tagged"])
            if tagged == "NO" and not card["opt_out"]:
                untagged_count += 1
            elif card["opt_out"]:
                tagged = "opt-out"
            rows.append(
                (
                    page,
                    f"{path.name}:{card['line']}",
                    str(card["kind"]),
                    str(card["title"]),
                    tagged,
                    ", ".join(card["anchors"]) or "-",
                    ", ".join(card["conditions"]) or "-",
                )
            )

        # Standalone .settingsSearchable calls (summary check for anchor-less tags)
        for m in gen.SEARCHABLE_RE.finditer(clean):
            ln = line_number(clean, m.start())
            arg_str, _ = gen.extract_balanced_parens(raw, m.end() - 1)
            parsed, _ = gen.parse_searchable_args(arg_str)
            title = parsed.get("title") or ""
            anchor = parsed.get("anchor") or "-"
            dest_page = parsed.get("page") or page
            cond = []
            if parsed.get("shown_when"):
                cond.append(f"shownWhen: {parsed['shown_when']}")
            if parsed.get("shown_if"):
                cond.append(f"shownIf: {parsed['shown_if']}")
            rows.append(
                (
                    dest_page,
                    f"{path.name}:{ln}",
                    "TAG",
                    title,
                    "YES",
                    anchor,
                    ", ".join(cond) or "-",
                )
            )

        # Page-level .settingsSearchAliases([...]) calls
        for m in re.finditer(r"\.settingsSearchAliases\s*\(", clean):
            ln = line_number(clean, m.start())
            arg_str, _ = gen.extract_balanced_parens(raw, m.end() - 1)
            aliases_text = " ".join(gen.strip_comments_preserving_strings(arg_str).split())
            rows.append(
                (
                    page,
                    f"{path.name}:{ln}",
                    "ALIASES",
                    aliases_text,
                    "YES",
                    "-",
                    "-",
                )
            )

    # Sort by page then file:line
    rows.sort(key=lambda r: (r[0], r[1]))

    print(f"# Settings Search Audit Inventory")
    print(f"Total cards: {total_cards} | Untagged cards (no opt-out): {untagged_count}\n")
    print("| Page | File:Line | Kind | Title | Tagged? | Anchor | Condition |")
    print("|---|---|---|---|---|---|---|")
    for r in rows:
        print(f"| {r[0]} | {r[1]} | {r[2]} | {r[3]} | {r[4]} | {r[5]} | {r[6]} |")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
