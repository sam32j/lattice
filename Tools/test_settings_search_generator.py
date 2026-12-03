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


if __name__ == "__main__":
    unittest.main()
