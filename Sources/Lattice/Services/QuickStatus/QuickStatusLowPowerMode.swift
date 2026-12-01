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
        /// The user cancelled the one-time authorization or rule setup failed.
        case notAuthorized
        /// Authorization is valid, but `pmset` failed to apply the setting.
        case failed
    }

    static var rulePath: String { Sudoers.lowPowerRulePath(uid: getuid()) }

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

    /// Matches `sudo` authorization/policy denials emitted under `LC_ALL=C`,
    /// including messages without a `sudo:` prefix (e.g. `<user> is not in the
    /// sudoers file.` or `Sorry, user <user> is not allowed to execute …`).
    private static func isSudoAuthFailure(_ output: String) -> Bool {
        let lower = output.lowercased()
        return lower.contains("password is required")
            || lower.contains("not in the sudoers file")
            || lower.contains("not allowed to execute")
            || lower.contains("no tty present")
            || lower.contains("a terminal is required")
            || lower.contains("may not run sudo")
    }

    private static func ruleModificationDate() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: rulePath))?[.modificationDate] as? Date
    }

    private static func applyOnQueue(_ enabled: Bool, prompt: String) -> Outcome {
        let value = enabled ? "1" : "0"
        // Fast path: execute `sudo -n pmset` under `LC_ALL=C` so sudo's
        // diagnostics are untranslated and can be distinguished reliably from
        // a nonzero exit returned by `pmset` itself.
        let direct = Shell.run("/usr/bin/env",
                               ["LC_ALL=C", "/usr/bin/sudo", "-n", pmsetPath, "-a", "lowpowermode", value])
        if direct.status == 0 {
            return .applied
        }
        if !isSudoAuthFailure(direct.output) {
            return .failed
        }

        // One-time setup: validate the per-UID rule in a temporary file before
        // installing it, stop if validation or installation fails, and apply
        // `pmset` in the same administrator prompt once the rule is in place.
        let previousMtime = ruleModificationDate()
        let rule = rule(uid: getuid())
        let tmp = "\(rulePath).tmp.$$"
        let install = "mkdir -p /etc/sudoers.d && chmod 0755 /etc/sudoers.d"
            + " && printf '%s\\n' '\(rule)' > \(tmp) && chmod 0440 \(tmp)"
            + " && if /usr/sbin/visudo -c -f \(tmp) >/dev/null 2>&1; then mv -f \(tmp) \(rulePath); else rm -f \(tmp); exit 1; fi"
        let command = "\(install) && \(pmsetPath) -a lowpowermode \(value)"
        if AdminShell.runSync(command, prompt: prompt) {
            return .applied
        }
        // Distinguish rule-setup failure/cancellation from `pmset` failure after
        // the rule was newly installed or updated.
        let currentMtime = ruleModificationDate()
        return (currentMtime != nil && currentMtime != previousMtime) ? .failed : .notAuthorized
    }
}
