#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Samuel Ji

"""Build-time generator for Settings Search.

Scans `Sources/Lattice/UI/Settings/*.swift` for `.settingsSearchable(...)` and
`.settingsSearchAliases(...)` annotations mounted on actual SwiftUI views,
resolves each view's owning `SettingsPage` from `SettingsView+Detail.swift`,
validates that every referenced `SettingsSectionAnchor` is actually mounted,
and emits `Sources/Lattice/UI/Settings/SettingsSearchCatalog.generated.swift`.
"""

from __future__ import annotations

import pathlib
import re
import sys
from collections import defaultdict, deque

ROOT = pathlib.Path(__file__).resolve().parent.parent
UI_DIR = ROOT / "Sources/Lattice/UI"
SETTINGS_DIR = UI_DIR / "Settings"
SCAN_DIRS = [
    SETTINGS_DIR,
    UI_DIR / "Media",
    UI_DIR / "Cleaner",
    UI_DIR / "KillProcess",
]
DETAIL_FILE = SETTINGS_DIR / "SettingsView+Detail.swift"
OUTPUT_FILE = SETTINGS_DIR / "SettingsSearchCatalog.generated.swift"

# Subpages whose search entries group under their parent sidebar page while
# navigating directly to the subpage itself.
SUBPAGE_GROUP_PARENT: dict[str, str] = {
    ".monitorMenuBar": ".monitor",
    ".quickStatus": ".general",
    ".captureScreenshotOptions": ".screenshot",
    ".screenRecorder": ".screenshot",
    ".windowLayoutShortcuts": ".windowLayout",
    ".notchMascot": ".notch",
    ".notchCompanion": ".notch",
    ".wallpaper": ".energy",
}

# Tab-based anchors handled via segmented controls / tab switchers rather than
# `.settingsSectionAnchor(...)` view modifiers.
TAB_MANAGED_ANCHORS: set[str] = {
    ".appInstaller",
    ".appUpdates",
    ".appUninstaller",
    ".homebrew",
}


def strip_comments_and_strings_for_structure(text: str) -> str:
    """Replace comments with spaces (preserving newlines) for structural parsing."""
    out: list[str] = []
    i = 0
    n = len(text)
    in_str = False
    while i < n:
        ch = text[i]
        if in_str:
            out.append(ch)
            if ch == "\\" and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if ch == '"':
                in_str = False
            i += 1
            continue
        if ch == '"':
            in_str = True
            out.append(ch)
            i += 1
            continue
        if ch == "/" and i + 1 < n and text[i + 1] == "/":
            while i < n and text[i] != "\n":
                out.append(" ")
                i += 1
            continue
        if ch == "/" and i + 1 < n and text[i + 1] == "*":
            out.append("  ")
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                out.append("\n" if text[i] == "\n" else " ")
                i += 1
            if i + 1 < n:
                out.append("  ")
                i += 2
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def extract_balanced_parens(text: str, open_paren_index: int) -> tuple[str, int]:
    """Return (inner_text, close_paren_index) starting at '('."""
    depth = 0
    in_str = False
    i = open_paren_index
    n = len(text)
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
        elif ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth == 0:
                return text[open_paren_index + 1 : i], i
        i += 1
    raise ValueError(f"Unbalanced parentheses starting at index {open_paren_index}")


def split_top_level_args(arg_str: str) -> list[str]:
    """Split a Swift argument list by top-level commas."""
    parts: list[str] = []
    buf: list[str] = []
    depth_paren = 0
    depth_bracket = 0
    depth_brace = 0
    in_str = False
    i = 0
    n = len(arg_str)
    while i < n:
        ch = arg_str[i]
        if in_str:
            buf.append(ch)
            if ch == "\\" and i + 1 < n:
                buf.append(arg_str[i + 1])
                i += 2
                continue
            if ch == '"':
                in_str = False
            i += 1
            continue
        if ch == '"':
            in_str = True
            buf.append(ch)
        elif ch == "(":
            depth_paren += 1
            buf.append(ch)
        elif ch == ")":
            depth_paren -= 1
            buf.append(ch)
        elif ch == "[":
            depth_bracket += 1
            buf.append(ch)
        elif ch == "]":
            depth_bracket -= 1
            buf.append(ch)
        elif ch == "{":
            depth_brace += 1
            buf.append(ch)
        elif ch == "}":
            depth_brace -= 1
            buf.append(ch)
        elif ch == "," and depth_paren == 0 and depth_bracket == 0 and depth_brace == 0:
            parts.append("".join(buf).strip())
            buf = []
        else:
            buf.append(ch)
        i += 1
    tail = "".join(buf).strip()
    if tail:
        parts.append(tail)
    return parts


def parse_detail_roots() -> dict[str, str]:
    """Map root SwiftUI view struct names in SettingsView+Detail.swift to SettingsPage."""
    text = strip_comments_and_strings_for_structure(DETAIL_FILE.read_text())
    roots: dict[str, str] = {}
    current_page: str | None = None
    for line in text.splitlines():
        case_match = re.match(r"\s*case\s+(\.[A-Za-z0-9_]+)(?:\([^)]*\))?:", line)
        if case_match:
            current_page = case_match.group(1)
            rest = line[case_match.end() :]
        else:
            rest = line
        if not current_page:
            continue
        # Skip legacy aliases and subpage variants so primary views keep their
        # canonical root page ownership.
        if current_page in {".features", ".launcherGrid", ".notchWidget", ".notchCompanion"}:
            continue
        # Match instantiated Settings view structs like `GeneralSettings(` or `StayAwakeSettings(`
        for view_match in re.finditer(r"\b([A-Z][A-Za-z0-9_]+)\s*\(", rest):
            name = view_match.group(1)
            if name in {
                "FeatureConfigurationPage",
                "FeatureActivationPage",
                "DedicatedUtilitySettings",
                "AnyView",
                "KillProcessRefreshButton",
                "StayAwakeSettingsMenu",
            }:
                continue
            # Prefer primary page ownership (don't overwrite .energy with .wallpaper)
            if name not in roots or current_page not in SUBPAGE_GROUP_PARENT:
                roots[name] = current_page
    return roots


def find_view_structs(files: dict[pathlib.Path, str]) -> dict[str, tuple[pathlib.Path, int, int]]:
    """Find every `struct Name: ... View` or `extension Name` block in Settings files."""
    structs: dict[str, tuple[pathlib.Path, int, int]] = {}
    pattern = re.compile(r"\bstruct\s+([A-Z][A-Za-z0-9_]+)\s*:\s*[^{]*\bView\b[^{]*\{")
    for path, text in files.items():
        for m in pattern.finditer(text):
            name = m.group(1)
            brace_open = m.end() - 1
            depth = 0
            i = brace_open
            while i < len(text):
                if text[i] == "{":
                    depth += 1
                elif text[i] == "}":
                    depth -= 1
                    if depth == 0:
                        structs[name] = (path, brace_open, i)
                        break
                i += 1
    return structs


def resolve_file_pages(
    files: dict[pathlib.Path, str],
    roots: dict[str, str],
    structs: dict[str, tuple[pathlib.Path, int, int]],
) -> dict[pathlib.Path, str]:
    """Propagate SettingsPage ownership from root views to child view structs and files."""
    # Build adjacency from struct -> child view structs it references.
    edges: dict[str, set[str]] = defaultdict(set)
    struct_names = set(structs.keys())
    for name, (path, start, end) in structs.items():
        body = files[path][start:end]
        for ref in re.finditer(r"\b([A-Z][A-Za-z0-9_]+)\s*\(", body):
            target = ref.group(1)
            if target != name and target in struct_names:
                edges[name].add(target)

    # Also propagate across `extension StructName` blocks in other files.
    ext_pattern = re.compile(r"\bextension\s+([A-Z][A-Za-z0-9_]+)\s*\{")
    ext_owners: dict[pathlib.Path, set[str]] = defaultdict(set)
    for path, text in files.items():
        for m in ext_pattern.finditer(text):
            ext_name = m.group(1)
            if ext_name in struct_names:
                ext_owners[path].add(ext_name)
                brace_open = m.end() - 1
                depth = 0
                i = brace_open
                while i < len(text):
                    if text[i] == "{":
                        depth += 1
                    elif text[i] == "}":
                        depth -= 1
                        if depth == 0:
                            body = text[brace_open:i]
                            for ref in re.finditer(r"\b([A-Z][A-Za-z0-9_]+)\s*\(", body):
                                target = ref.group(1)
                                if target != ext_name and target in struct_names:
                                    edges[ext_name].add(target)
                            break
                    i += 1

    struct_page: dict[str, str] = dict(roots)
    queue: deque[str] = deque(roots.keys())
    while queue:
        cur = queue.popleft()
        page = struct_page[cur]
        for nxt in sorted(edges.get(cur, ())):
            if nxt not in struct_page:
                struct_page[nxt] = page
                queue.append(nxt)

    file_page: dict[pathlib.Path, str] = {}
    # 1. Root views defined directly in a file win first.
    for name, (path, _, _) in structs.items():
        if name in roots and path not in file_page:
            file_page[path] = roots[name]
    # 2. Extensions of a known root/page view (e.g. RadialMenuSettings+Triggers.swift)
    #    win over secondary helper structs in the same file.
    for path, names in ext_owners.items():
        if path not in file_page:
            for name in sorted(names):
                if name in roots:
                    file_page[path] = roots[name]
                    break
            if path not in file_page:
                for name in sorted(names):
                    if name in struct_page:
                        file_page[path] = struct_page[name]
                        break
    # 3. Any remaining child view structs.
    for name, (path, _, _) in structs.items():
        if name in struct_page and path not in file_page:
            file_page[path] = struct_page[name]
    return file_page


def collect_mounted_anchors(files: dict[pathlib.Path, str]) -> set[str]:
    anchors = set(TAB_MANAGED_ANCHORS)
    pattern = re.compile(r"\.settings(?:Form)?SectionAnchor\(\s*(\.[A-Za-z0-9_]+)")
    for text in files.values():
        for m in pattern.finditer(text):
            anchors.add(m.group(1))
    return anchors


def normalize_expr(expr: str) -> str:
    """Rewrite view-local l10n references into catalog parameters (s, language)."""
    expr = re.sub(r"\bl10n\.s\b", "s", expr)
    expr = re.sub(r"\bl10n\.language\b", "language", expr)
    return " ".join(expr.split())


def main() -> int:
    raw_files: dict[pathlib.Path, str] = {}
    clean_files: dict[pathlib.Path, str] = {}
    for scan_dir in SCAN_DIRS:
        if not scan_dir.exists():
            continue
        for path in sorted(scan_dir.glob("*.swift")):
            if path == OUTPUT_FILE or path.name == "SettingsSearchAnnotation.swift":
                continue
            raw = path.read_text()
            raw_files[path] = raw
            clean_files[path] = strip_comments_and_strings_for_structure(raw)

    roots = parse_detail_roots()
    structs = find_view_structs(clean_files)
    file_pages = resolve_file_pages(clean_files, roots, structs)
    mounted_anchors = collect_mounted_anchors(clean_files)

    entries_by_group: dict[str, list[dict[str, str | None]]] = defaultdict(list)
    aliases_by_group: dict[str, list[str]] = defaultdict(list)

    searchable_re = re.compile(r"\.settingsSearchable\s*\(")
    aliases_re = re.compile(r"\.settingsSearchAliases\s*\(")

    errors: list[str] = []

    for path, clean in clean_files.items():
        raw = raw_files[path]
        # Scan .settingsSearchable(...)
        for m in searchable_re.finditer(clean):
            open_idx = m.end() - 1
            arg_str, _ = extract_balanced_parens(raw, open_idx)
            args = split_top_level_args(arg_str)
            if not args:
                errors.append(f"{path.name}: empty .settingsSearchable() call")
                continue
            title_expr = normalize_expr(args[0])
            explicit_page: str | None = None
            anchor: str | None = None
            feature: str | None = None
            shown_when: str | None = None
            shown_if: str | None = None
            aliases_expr: str | None = None
            for arg in args[1:]:
                if arg.startswith("page:"):
                    explicit_page = arg.split(":", 1)[1].strip()
                elif arg.startswith("anchor:"):
                    anchor = arg.split(":", 1)[1].strip()
                elif arg.startswith("feature:"):
                    feature = arg.split(":", 1)[1].strip()
                elif arg.startswith("shownWhen:"):
                    shown_when = arg.split(":", 1)[1].strip()
                elif arg.startswith("shownIf:"):
                    shown_if = arg.split(":", 1)[1].strip()
                elif arg.startswith("aliases:"):
                    aliases_expr = arg.split(":", 1)[1].strip()

            owner_page = file_pages.get(path)
            target_page = explicit_page or owner_page
            if not target_page:
                errors.append(
                    f"{path.name}: cannot resolve owning SettingsPage for .settingsSearchable({title_expr}); "
                    "pass explicit `page:` or ensure the view is reachable from SettingsView+Detail.swift"
                )
                continue

            if anchor and anchor != "nil" and anchor not in mounted_anchors:
                errors.append(
                    f"{path.name}: .settingsSearchable({title_expr}) references unmounted anchor `{anchor}`"
                )
                continue

            if (not anchor or anchor == "nil") and not explicit_page:
                errors.append(
                    f"{path.name}: .settingsSearchable({title_expr}) has no `anchor:` and no explicit subpage `page:`; "
                    "add a mounted SettingsSectionAnchor so search scrolls and highlights reliably"
                )
                continue

            if target_page.startswith(".notchWidget("):
                group_page = ".notch"
            else:
                group_page = SUBPAGE_GROUP_PARENT.get(target_page, target_page)
            entries_by_group[group_page].append(
                {
                    "group": group_page,
                    "dest_page": target_page,
                    "title": title_expr,
                    "anchor": anchor if anchor and anchor != "nil" else None,
                    "feature": feature if feature and feature != "nil" else None,
                    "shown_when": shown_when if shown_when and shown_when != "nil" else None,
                    "shown_if": shown_if if shown_if and shown_if != "nil" else None,
                    "aliases": aliases_expr,
                    "source": path.name,
                }
            )

        # Scan .settingsSearchAliases([...])
        for m in aliases_re.finditer(clean):
            open_idx = m.end() - 1
            arg_str, _ = extract_balanced_parens(raw, open_idx)
            owner_page = file_pages.get(path)
            if not owner_page:
                errors.append(
                    f"{path.name}: cannot resolve owning SettingsPage for .settingsSearchAliases(...)"
                )
                continue
            group_page = SUBPAGE_GROUP_PARENT.get(owner_page, owner_page)
            aliases_by_group[group_page].append(normalize_expr(arg_str.strip()))

    # Regression guard: ensure titled SettingsCard / DataSettingsSection blocks
    # in primary Settings views are tagged (directly, via inner tags, or via
    # their helper var/func/struct call site), unless explicitly opted out with
    # `// settings-search-ignore`.
    card_guard_skip_files = {
        "SettingsCard.swift",
        "DataPermissionsStyle.swift",
        "DedicatedUtilitySettings.swift",
        "RadialItemEditor.swift",
        "AppInstallerTab.swift",
        "AppUninstallerTab.swift",
        "HomebrewTab.swift",
        "NotchMascotSettings.swift",
        "NotchSettingsContentNavigation.swift",
        "NotchSettingsModuleOptions.swift",
        "ScreenshotSettingsActivation.swift",
        "ScreenRecorderSettingsActivation.swift",
        "WindowSnappingControls.swift",
    }
    all_clean_concat = "\n".join(clean_files.values())
    tagged_symbols: set[str] = set()
    for m_tag in re.finditer(r"\.settingsSearchable\s*\(", all_clean_concat):
        # Walk backwards across chained modifiers (e.g. `.settingsSectionAnchor(...)`)
        # and balanced parens/braces to find the root view symbol being tagged.
        idx = m_tag.start()
        depth_p = depth_b = 0
        while idx > 0:
            idx -= 1
            ch = all_clean_concat[idx]
            if ch == ")":
                depth_p += 1
            elif ch == "(":
                if depth_p > 0:
                    depth_p -= 1
                else:
                    break
            elif ch == "}":
                depth_b += 1
            elif ch == "{":
                if depth_b > 0:
                    depth_b -= 1
                else:
                    break
            elif depth_p == 0 and depth_b == 0 and ch == "\n":
                # Stop at a line that does not start with a dot modifier or continuation
                rest = all_clean_concat[idx + 1 : m_tag.start()].lstrip()
                if rest and not rest.startswith("."):
                    sym = re.match(r"([A-Za-z_][A-Za-z0-9_]*)", rest)
                    if sym:
                        tagged_symbols.add(sym.group(1))
                    break

    card_pattern = re.compile(r"\b(SettingsCard|DataSettingsSection)\s*\(")
    for path, clean in clean_files.items():
        if path.name in card_guard_skip_files or path not in file_pages:
            continue
        raw = raw_files[path]
        for cm in card_pattern.finditer(clean):
            pos = cm.start()
            arg_str, close_p = extract_balanced_parens(raw, cm.end() - 1)
            args = split_top_level_args(arg_str)
            title_arg = next((a for a in args if a.startswith("title:")), None)
            if not title_arg or "permissionRequired" in title_arg:
                continue
            # Check opt-out comment immediately preceding the card
            prev_nl = raw.rfind("\n", 0, max(0, pos - 1))
            prev_prev_nl = raw.rfind("\n", 0, max(0, prev_nl))
            if "settings-search-ignore" in raw[max(0, prev_prev_nl) : pos]:
                continue
            # Find enclosing var/func and struct names to check call-site tagging
            prefix = clean[:pos]
            enclosing_names: set[str] = set()
            last_member = None
            for em in re.finditer(r"\b(?:var|func)\s+([A-Za-z_][A-Za-z0-9_]*)[^{]*\bsome\s+View\b", prefix):
                last_member = em.group(1)
            if last_member:
                enclosing_names.add(last_member)
            last_struct = None
            for sm in re.finditer(r"\bstruct\s+([A-Z][A-Za-z0-9_]*)\b", prefix):
                last_struct = sm.group(1)
            if last_struct:
                enclosing_names.add(last_struct)
            if enclosing_names & tagged_symbols:
                continue
            # Find end of card trailing closures and check direct/inner tags
            idx = close_p + 1
            n = len(clean)
            last_close = close_p
            while True:
                j = idx
                while j < n and clean[j] in " \t\r\n":
                    j += 1
                if j < n and clean[j] == "{":
                    depth = 0
                    k = j
                    in_s = False
                    while k < n:
                        c = clean[k]
                        if in_s:
                            if c == "\\" and k + 1 < n:
                                k += 2
                                continue
                            if c == '"':
                                in_s = False
                        elif c == '"':
                            in_s = True
                        elif c == "{":
                            depth += 1
                        elif c == "}":
                            depth -= 1
                            if depth == 0:
                                last_close = k
                                idx = k + 1
                                break
                        k += 1
                    continue
                lbl = re.match(r"([A-Za-z_][A-Za-z0-9_]*)\s*:\s*\{", clean[j:])
                if lbl:
                    j = j + lbl.end() - 1
                    depth = 0
                    k = j
                    in_s = False
                    while k < n:
                        c = clean[k]
                        if in_s:
                            if c == "\\" and k + 1 < n:
                                k += 2
                                continue
                            if c == '"':
                                in_s = False
                        elif c == '"':
                            in_s = True
                        elif c == "{":
                            depth += 1
                        elif c == "}":
                            depth -= 1
                            if depth == 0:
                                last_close = k
                                idx = k + 1
                                break
                        k += 1
                    continue
                break
            # Check inner body and trailing modifier chain (up to next newline with blank/sibling)
            window_end = min(n, last_close + 400)
            snippet = clean[pos:window_end]
            if ".settingsSearchable(" in snippet:
                continue
            line_no = clean.count("\n", 0, pos) + 1
            errors.append(
                f"{path.name}:{line_no}: untagged {cm.group(1)}({title_arg.strip()}); "
                "add .settingsSearchable(...) with a mounted anchor or `// settings-search-ignore`"
            )

    if errors:
        for err in errors:
            print(f"error: {err}", file=sys.stderr)
        return 1

    lines: list[str] = [
        "// SPDX-License-Identifier: GPL-3.0-or-later",
        "// GENERATED BY Tools/generate_settings_search.py — DO NOT EDIT BY HAND.",
        "",
        "import Foundation",
        "",
        "struct SettingsSearchEntry {",
        "    let title: String",
        "    let destination: FeatureSettingsDestination",
        "    let feature: AppFeature?",
        "    let shownWhen: String?",
        "    let shownIf: SettingsSearchCondition?",
        "    let aliases: [String]",
        "}",
        "",
        "enum SettingsSearchCatalog {",
        "    static func entries(for page: SettingsPage, strings s: Strings, language: AppLanguage) -> [SettingsSearchEntry] {",
        "        switch page {",
    ]

    for group_page in sorted(entries_by_group.keys()):
        lines.append(f"        case {group_page}:")
        lines.append("            return [")
        for entry in entries_by_group[group_page]:
            anchor = entry["anchor"]
            dest = (
                f"FeatureSettingsDestination({entry['dest_page']}, sectionAnchor: {anchor})"
                if anchor
                else f"FeatureSettingsDestination({entry['dest_page']})"
            )
            feature = entry["feature"] or "nil"
            shown_when = entry["shown_when"] or "nil"
            shown_if = entry["shown_if"] or "nil"
            aliases = entry["aliases"] or "[]"
            lines.append(
                f"                SettingsSearchEntry(title: {entry['title']}, "
                f"destination: {dest}, feature: {feature}, shownWhen: {shown_when}, shownIf: {shown_if}, aliases: {aliases}),"
            )
        lines.append("            ]")

    lines.extend(
        [
            "        default:",
            "            return []",
            "        }",
            "    }",
            "",
            "    static func aliases(for page: SettingsPage) -> [String] {",
            "        switch page {",
        ]
    )

    for group_page in sorted(aliases_by_group.keys()):
        joined = " + ".join(aliases_by_group[group_page])
        lines.append(f"        case {group_page}: return {joined}")

    lines.extend(
        [
            "        default: return []",
            "        }",
            "    }",
            "}",
            "",
        ]
    )

    output = "\n".join(lines)
    if not OUTPUT_FILE.exists() or OUTPUT_FILE.read_text() != output:
        OUTPUT_FILE.write_text(output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
