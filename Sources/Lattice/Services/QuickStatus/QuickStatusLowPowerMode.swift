// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// Switches Low Power Mode without asking for the administrator password on
/// every toggle.
///
/// `pmset -a lowpowermode` needs root, and the private LowPowerMode SPI that
/// Control Center uses is entitlement-gated. So, like the closed-lid rule in
/// `Sudoers`, this installs a NOPASSWD sudoers rule restricted to exactly
/// `pmset -a lowpowermode 0` and `pmset -a lowpowermode 1`. The password is asked
/// once — the first toggle installs the rule and applies the change in the same
/// prompt — and every later toggle goes through `sudo -n` silently.
enum QuickStatusLowPowerMode {
    enum Outcome: Equatable {
        case applied
        /// The user cancelled the one-time authorization or it failed.
        case notAuthorized
    }

    static var rulePath: String { Sudoers.lowPowerRulePath }

    private static let pmsetPath = "/usr/bin/pmset"
    /// Serializes writes so a fast double-click can never interleave two
    /// `pmset` children or stack two authorization prompts.
    private static let queue = DispatchQueue(label: "io.github.sam32j.lattice.quickstatus.lowpower",
                                             qos: .userInitiated)

    static var ruleFilePresent: Bool {
        FileManager.default.fileExists(atPath: rulePath)
    }

    /// Granted by uid (`#uid`), never by username — see `SudoersSupport.clamshellRule`.
    static func rule(uid: uid_t) -> String {
        "#\(uid) ALL=(root) NOPASSWD: \(pmsetPath) -a lowpowermode 1, \(pmsetPath) -a lowpowermode 0"
    }

    static func set(_ enabled: Bool, completion: @escaping (Outcome) -> Void) {
        let prompt = FeatureStrings.quickStatus(L10n.shared.language).lowPowerAdminPrompt
        queue.async {
            let outcome = applyOnQueue(enabled, prompt: prompt)
            DispatchQueue.main.async { completion(outcome) }
        }
    }

    private static func applyOnQueue(_ enabled: Bool, prompt: String) -> Outcome {
        let value = enabled ? "1" : "0"
        // Fast path: the rule is installed, so this never prompts.
        if Shell.run("/usr/bin/sudo", ["-n", pmsetPath, "-a", "lowpowermode", value]).status == 0 {
            return .applied
        }

        // One-time setup: install (and validate) the rule, then apply the change
        // with the same authorization. A rule that fails `visudo` is rolled back,
        // but the requested change is still applied since the user authorized it.
        let rule = rule(uid: getuid())
        let install = "mkdir -p /etc/sudoers.d && chmod 0755 /etc/sudoers.d"
            + " && echo '\(rule)' > \(rulePath) && chmod 0440 \(rulePath)"
            + " && /usr/sbin/visudo -c -f \(rulePath) >/dev/null || rm -f \(rulePath)"
        let command = "{ \(install); }; \(pmsetPath) -a lowpowermode \(value)"
        guard AdminShell.runSync(command, prompt: prompt) else { return .notAuthorized }
        return .applied
    }
}
