import Foundation

enum SettingsShortcutConsumerTests {
    class State {
        let defaults: UserDefaults
        init(_ defaults: UserDefaults) { self.defaults = defaults }
    }

    static func run(_ suite: TestSuite) {
        let domain = "vorss.tests.shortcut-consumer.\(UUID())"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let role = GlobalShortcutRole.clipboard
        defaults.set(true, forKey: role.feature.availabilityKey)
        for key in role.requiredEnableKeys { defaults.set(true, forKey: key) }
        defaults.set("", forKey: role.storageKey)
        let catalog = Catalog(defaults), group = GroupStatus(defaults)
        let inventory = Inventory(defaults)
        let utilityRoles: [(GlobalShortcutRole, String)] = [
            (.clipboard, DefaultsKey.clipboardHistoryEnabled), (.shelf, DefaultsKey.shelfEnabled),
            (.cameraPreview, AppFeature.cameraPreview.availabilityKey),
            (.scratchpad, AppFeature.scratchpad.availabilityKey)
        ]
        for (utility, enableKey) in utilityRoles {
            defaults.set(utility.defaultShortcut.storageValue, forKey: utility.storageKey)
            defaults.set(true, forKey: utility.requiredEnableKeys.last!)
            defaults.set(false, forKey: enableKey)
            suite.expect(!inventory.availableRoles.contains(utility),
                         "\(utility) is hidden on Keyboard Shortcuts while its page toggle is off, even with a configured shortcut")
            defaults.set(true, forKey: enableKey)
            suite.expect(inventory.availableRoles.contains(utility),
                         "\(utility) returns to Keyboard Shortcuts when its page toggle is on")
        }
        defaults.set("", forKey: role.storageKey)
        defaults.set(true, forKey: DefaultsKey.clipboardHistoryEnabled)
        defaults.set(false, forKey: DefaultsKey.pastePlainEnabled)
        defaults.set("", forKey: GlobalShortcutRole.pastePlain.storageKey)
        suite.expect(inventory.availableRoles.contains(.pastePlain),
                     "the central editor retains disabled and cleared Plain Paste while Clipboard History is installed")
        defaults.set(false, forKey: DefaultsKey.clipboardHistoryEnabled)
        suite.expect(!inventory.availableRoles.contains(.pastePlain),
                     "Plain Paste leaves the central editor when its Clipboard History owner is uninstalled")
        defaults.set(true, forKey: DefaultsKey.clipboardHistoryEnabled)
        suite.expect(catalog.roleShortcut(role) == nil,
                     "the Command Bar hint consumer hide cleared shortcuts even when enable keys stay on")
        suite.expect(!group.featureHasActiveShortcut(role.feature, roles: [role]),
                     "the actual disclosure header agrees with inactive cleared rows")
        defaults.set(role.defaultShortcut.storageValue, forKey: role.storageKey)
        suite.expect(catalog.roleShortcut(role) == role.defaultShortcut,
                     "the Command Bar shows a valid enabled shortcut")
        suite.expect(group.featureHasActiveShortcut(role.feature, roles: [role]),
                     "a valid enabled shortcut makes its disclosure group active")
        for key in role.requiredEnableKeys { defaults.set(false, forKey: key) }
        suite.expect(catalog.roleShortcut(role) == nil,
                     "validity checks preserve the existing enable-key gates")
    }
}
