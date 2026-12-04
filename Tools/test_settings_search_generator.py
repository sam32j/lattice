#!/usr/bin/env python3
"""Unit tests for Tools/generate_settings_search.py (PR #74 round-2 tooling fixes)."""

import pathlib
import sys
import unittest

TOOLS_DIR = pathlib.Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import generate_settings_search as gen  # noqa: E402


class SettingsSearchGeneratorTests(unittest.TestCase):
    # B1: untagged card immediately before a tagged sibling must fail validation
    def test_untagged_card_followed_by_tagged_sibling_fails(self) -> None:
        raw = """
struct DemoSettings: View {
    var body: some View {
        VStack {
            SettingsCard(title: "Untagged Card") {
                Text("Hello")
            }
            SettingsCard(title: "Tagged Card") {
                Text("World")
            }
            .settingsSearchable("Tagged Card", anchor: .demoAnchor)
        }
    }
}
"""
        path = pathlib.Path("DemoSettings.swift")
        clean = gen.strip_comments_and_strings_for_structure(raw)
        errors = gen.validate_cards({path: raw}, {path: clean}, {path: ".general"})
        self.assertEqual(len(errors), 1, f"Expected 1 error, got: {errors}")
        self.assertIn("Untagged Card", errors[0])

    def test_card_tagged_via_trailing_modifier_chain_passes(self) -> None:
        raw = """
struct DemoSettings: View {
    var body: some View {
        SettingsCard(title: "Tagged Card") {
            Text("Hello")
        }
        .padding(.top, 4)
        .settingsSectionAnchor(.demoAnchor)
        .settingsSearchable("Tagged Card", anchor: .demoAnchor)
    }
}
"""
        path = pathlib.Path("DemoSettings.swift")
        clean = gen.strip_comments_and_strings_for_structure(raw)
        errors = gen.validate_cards({path: raw}, {path: clean}, {path: ".general"})
        self.assertEqual(errors, [])

    def test_card_tagged_at_helper_call_site_passes(self) -> None:
        raw = """
struct DemoSettings: View {
    var body: some View {
        helperCard
            .settingsSearchable("Helper Card", anchor: .demoAnchor)
    }

    private var helperCard: some View {
        SettingsCard(title: "Helper Card") {
            Text("Body")
        }
    }
}
"""
        path = pathlib.Path("DemoSettings.swift")
        clean = gen.strip_comments_and_strings_for_structure(raw)
        errors = gen.validate_cards({path: raw}, {path: clean}, {path: ".general"})
        self.assertEqual(errors, [])

    # B2: string literals are blanked in structure pass; unclosed brace returns error
    def test_string_literal_containing_settings_card_is_ignored(self) -> None:
        raw = '''
struct DemoSettings: View {
    let example = "SettingsCard(title: \\"Fake\\") { unclosed"
    var body: some View {
        Text(example)
    }
}
'''
        path = pathlib.Path("DemoSettings.swift")
        clean = gen.strip_comments_and_strings_for_structure(raw)
        errors = gen.validate_cards({path: raw}, {path: clean}, {path: ".general"})
        self.assertEqual(errors, [])

    def test_unclosed_trailing_closure_returns_error_without_hanging(self) -> None:
        raw = """
struct BrokenSettings: View {
    var body: some View {
        SettingsCard(title: "Broken") {
            Text("Never closed")
"""
        path = pathlib.Path("BrokenSettings.swift")
        clean = gen.strip_comments_and_strings_for_structure(raw)
        errors = gen.validate_cards({path: raw}, {path: clean}, {path: ".general"})
        self.assertEqual(len(errors), 1, f"Expected 1 error, got: {errors}")
        self.assertIn("unclosed trailing closure", errors[0])

    # B3: comments before argument labels are stripped; unknown labels fail
    def test_comment_before_argument_label_parses_correctly(self) -> None:
        arg_str = """
            l10n.s.keyboardBacklight,
            anchor: .keyboardBacklight,
            // hardware-gated
            shownIf: .keyboardLightSupported,
            /* inline comment */
            aliases: ["kbd"]
        """
        parsed, errors = gen.parse_searchable_args(arg_str)
        self.assertEqual(errors, [])
        self.assertEqual(parsed["title"], "s.keyboardBacklight")
        self.assertEqual(parsed["anchor"], ".keyboardBacklight")
        self.assertEqual(parsed["shown_if"], ".keyboardLightSupported")
        self.assertEqual(parsed["aliases"], '["kbd"]')

    def test_unknown_argument_label_fails(self) -> None:
        arg_str = '"Title", anchor: .foo, bogusLabel: .bar'
        _, errors = gen.parse_searchable_args(arg_str)
        self.assertEqual(len(errors), 1)
        self.assertIn("unknown .settingsSearchable argument label `bogusLabel:`", errors[0])

    # B4: explicit nil optional arguments normalize to None
    def test_explicit_nil_arguments_normalize_to_none(self) -> None:
        arg_str = (
            '"Title", page: nil, anchor: nil, feature: nil, '
            'shownWhen: nil, shownIf: nil, highlightCornerRadius: 12'
        )
        parsed, errors = gen.parse_searchable_args(arg_str)
        self.assertEqual(errors, [])
        self.assertIsNone(parsed["page"])
        self.assertIsNone(parsed["anchor"])
        self.assertIsNone(parsed["feature"])
        self.assertIsNone(parsed["shown_when"])
        self.assertIsNone(parsed["shown_if"])

    # A1: aliases expressions rewrite l10n.language and l10n.s
    def test_aliases_rewrite_l10n_references(self) -> None:
        arg_str = (
            'FeatureStrings.stayAwakeSettings(l10n.language).whileAwakeTitle, '
            'anchor: .keepAwakeWhileAwake, '
            'aliases: [FeatureStrings.stayAwakeSettings(l10n.language).pointerTitle, l10n.s.displaySleep, "jiggler"]'
        )
        parsed, errors = gen.parse_searchable_args(arg_str)
        self.assertEqual(errors, [])
        self.assertEqual(
            parsed["aliases"],
            '[FeatureStrings.stayAwakeSettings(language).pointerTitle, s.displaySleep, "jiggler"]',
        )

    def test_nested_block_comments_are_fully_masked(self) -> None:
        raw = '/* outer /* inner */ .settingsSearchable("Disabled", anchor: .foo) */ let ok = 1'
        stripped_keep = gen.strip_comments_preserving_strings(raw)
        stripped_struct = gen.strip_comments_and_strings_for_structure(raw)
        self.assertEqual(len(stripped_keep), len(raw))
        self.assertEqual(len(stripped_struct), len(raw))
        self.assertNotIn("settingsSearchable", stripped_keep)
        self.assertNotIn("settingsSearchable", stripped_struct)
        self.assertIn("let ok = 1", stripped_struct)

    def test_normalize_expr_preserves_string_literals(self) -> None:
        expr = '[FeatureStrings.stayAwakeSettings(l10n.language).title, "A  B", "l10n.language", "l10n.s.foo"]'
        self.assertEqual(
            gen.normalize_expr(expr),
            '[FeatureStrings.stayAwakeSettings(language).title, "A  B", "l10n.language", "l10n.s.foo"]',
        )

    def test_ignore_directive_requires_real_comment(self) -> None:
        raw = """
struct DemoSettings: View {
    var body: some View {
        Text("settings-search-ignore")
        SettingsCard(title: "Untagged") {
            Text("Body")
        }
    }
}
"""
        path = pathlib.Path("DemoSettings.swift")
        clean = gen.strip_comments_and_strings_for_structure(raw)
        errors = gen.validate_cards({path: raw}, {path: clean}, {path: ".general"})
        self.assertEqual(len(errors), 1)
        self.assertIn("Untagged", errors[0])

    def test_comment_before_card_title_is_detected(self) -> None:
        raw = """
struct DemoSettings: View {
    var body: some View {
        SettingsCard(/* Display copy */ title: "Language") {
            Text("Body")
        }
    }
}
"""
        path = pathlib.Path("DemoSettings.swift")
        clean = gen.strip_comments_and_strings_for_structure(raw)
        errors = gen.validate_cards({path: raw}, {path: clean}, {path: ".general"})
        self.assertEqual(len(errors), 1)
        self.assertIn("Language", errors[0])

    def test_helper_call_site_tag_is_scoped_to_file(self) -> None:
        gen_raw = """
struct GeneralSettings: View {
    var body: some View {
        helperCard.settingsSearchable("General Helper", anchor: .generalLanguage)
    }
    private var helperCard: some View {
        SettingsCard(title: "General Helper") { Text("A") }
    }
}
"""
        mon_raw = """
struct MonitorSettings: View {
    var body: some View {
        helperCard
    }
    private var helperCard: some View {
        SettingsCard(title: "Monitor Helper") { Text("B") }
    }
}
"""
        p1, p2 = pathlib.Path("GeneralSettings.swift"), pathlib.Path("MonitorSettings.swift")
        raw_files = {p1: gen_raw, p2: mon_raw}
        clean_files = {p: gen.strip_comments_and_strings_for_structure(r) for p, r in raw_files.items()}
        errors = gen.validate_cards(raw_files, clean_files, {p1: ".general", p2: ".monitor"})
        self.assertEqual(len(errors), 1)
        self.assertIn("MonitorHelper".replace("MonitorH", "Monitor H"), errors[0])

    def test_comment_between_settingsSearchable_and_paren_passes(self) -> None:
        raw = """
struct DemoSettings: View {
    var body: some View {
        SettingsCard(title: "Tagged") {
            Text("Body")
        }
        .settingsSearchable /* comment */ ("Tagged", anchor: .demoAnchor)
    }
}
"""
        path = pathlib.Path("DemoSettings.swift")
        clean = gen.strip_comments_and_strings_for_structure(raw)
        errors = gen.validate_cards({path: raw}, {path: clean}, {path: ".general"})
        self.assertEqual(errors, [])

    def test_alias_comment_with_closing_paren_does_not_truncate_extraction(self) -> None:
        raw = """
.settingsSearchAliases([
    "kbd", // alternate )
    "https://example.com",
    "keyboard"
])
"""
        clean = gen.strip_comments_and_strings_for_structure(raw)
        no_comments = gen.strip_comments_preserving_strings(raw)
        m = gen.ALIASES_RE.search(clean)
        self.assertIsNotNone(m)
        arg_str, _ = gen.extract_balanced_parens(no_comments, m.end() - 1)
        self.assertEqual(
            gen.normalize_expr(arg_str.strip()),
            '[ "kbd", "https://example.com", "keyboard" ]',
        )


if __name__ == "__main__":
    unittest.main()
