// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Permission status, permission reset, portable settings, and self-uninstall.
struct DataPermissionsSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.colorScheme) private var scheme
    private let permissionsContent: AnyView?
    private let runAlert: ((NSAlert, NSWindow?) -> NSApplication.ModalResponse)?

    init(permissionsContent: AnyView? = nil,
         runAlert: ((NSAlert, NSWindow?) -> NSApplication.ModalResponse)? = nil) {
        self.permissionsContent = permissionsContent
        self.runAlert = runAlert
    }
    @State private var dialogWindow = PermissionDialogWindowReference()
    @State private var uninstallFailed = false
    @State private var uninstallFailedBody = ""
    @State private var working = false
    @State private var exported: Bool?
    @State private var savedConfigFile: Bool?
    @State private var importFailed = false
    @State private var pendingImport: [String: Any]?
    @State private var showImportConfirm = false
    @State private var showConfigFileConfirm = false

    private var backup: BackupFeatureStrings {
        FeatureStrings.backup(l10n.language)
    }


    private var uninstallActionTitle: String {
        switch l10n.language {
        case .enUS: return "Uninstall"
        case .ptBR: return "Desinstalar"
        case .es: return "Desinstalar"
        case .de: return "Deinstallieren"
        case .fr: return "Désinstaller"
        case .it: return "Disinstalla"
        case .ja: return "アンインストール"
        case .ko: return "제거"
        case .zhHans: return "卸载"
        case .zhTW, .zhHK: return "解除安裝"
        case .ru: return "Удалить"
        case .uk: return "Видалити"
        case .tr: return "Kaldır"
        case .sk: return "Odinštalovať"
        }
    }

    private func copy(_ key: DataPermissionsPageCopy.Key) -> String {
        DataPermissionsPageCopy.text(key, l10n.language)
    }

    private var exportDescription: String {
        if let exported { return exported ? backup.exported : backup.exportFailed }
        return copy(.exportDescription)
    }

    private var configFileDisplayPath: String {
        (SettingsBackup.configFileURL.path as NSString).abbreviatingWithTildeInPath
    }

    private var configFileDescription: String {
        if let savedConfigFile { return savedConfigFile ? backup.exported : backup.exportFailed }
        return copy(.configFileDescription)
    }

    private func confirmAndUninstall() {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = l10n.s.advancedUninstallConfirmTitle
        alert.informativeText = l10n.s.advancedUninstallConfirmBody
        alert.addButton(withTitle: l10n.s.advancedUninstallButton)
        alert.addButton(withTitle: l10n.s.uninstallerCancel)
        let runner = runAlert ?? { PermissionDialogPresentation.run($0, over: $1) }
        let response = runner(alert, dialogWindow.window ?? NSApp.mainWindow)
        guard response == .alertFirstButtonReturn else { return }
        working = true
        SelfUninstall.uninstallCompletely { body in
            working = false
            uninstallFailedBody = body
            // Stopping leaves the Mac exactly as it was, so the only
            // thing left to do is say so: the button going quiet on
            // its own reads as the app ignoring the request.
            uninstallFailed = true
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                DataSettingsSection(title: DataPermissionsStrings.localized(l10n.language).data) {
                    DataPermissionsRow(symbol: "square.and.arrow.down", title: backup.importButton,
                        description: importFailed ? backup.invalidFile : copy(.importDescription),
                        descriptionIsError: importFailed, actionTitle: backup.compactImport(l10n.language)) {
                            exported = nil
                            savedConfigFile = nil
                            importFailed = false
                            let parent = dialogWindow.window ?? NSApp.mainWindow
                            guard let url = SettingsBackup.runImportPanel(over: parent) else { return }
                            if let settings = SettingsBackup.readSettings(at: url) {
                                pendingImport = settings
                                showImportConfirm = true
                            } else { importFailed = true }
                        }
                    DataSettingsDivider()
                    DataPermissionsRow(symbol: "square.and.arrow.up", title: backup.exportButton,
                        description: exportDescription, descriptionIsError: exported == false,
                        actionTitle: backup.compactExport(l10n.language)) {
                            savedConfigFile = nil
                            importFailed = false
                            let parent = dialogWindow.window ?? NSApp.mainWindow
                            exported = SettingsBackup.runExportPanel(over: parent)
                        }
                    DataSettingsDivider()
                    DataPermissionsRow(symbol: "doc.badge.gearshape", title: backup.configFileButton,
                        description: configFileDescription, descriptionIsError: savedConfigFile == false,
                        actionTitle: backup.configFileAction) {
                            exported = nil
                            importFailed = false
                            showConfigFileConfirm = true
                        }
                }
                .settingsSectionAnchor(.dataBackup, cornerRadius: 16)
                .settingsSearchable(FeatureStrings.backup(l10n.language).title, anchor: .dataBackup,
                                    aliases: ["data", "import", "export", "backup", "restore", "xdg", "config file", "dotfiles", "settings file"])
                DataSettingsSection(title: FeatureStrings.hub(l10n.language).tabPermissions) {
                    if let permissionsContent { permissionsContent }
                    else { PermissionsPortalSections(hub: FeatureStrings.hub(l10n.language)) }
                }
                .settingsSectionAnchor(.permissions, cornerRadius: 16)
                .settingsSearchable(FeatureStrings.hub(l10n.language).tabPermissions, anchor: .permissions,
                                    aliases: ["Accessibility", "Screen Recording", "Full Disk Access", "Camera", "Microphone", "Bluetooth", "Location", "Automation", "Calendar", "Notifications"])
                // settings-search-ignore: individual rows inside Danger Zone are anchored and tagged
                DataSettingsSection(title: DataPermissionsStrings.localized(l10n.language).dangerZone) {
                    PermissionResetSettingsRow(onWorkingChange: { working = $0 }).disabled(working)
                        .settingsSectionAnchor(.clearPermissions, cornerRadius: 12)
                        .settingsSearchable(l10n.s.advancedClearButton, anchor: .clearPermissions,
                                            aliases: ["clear permissions", "reset permissions"])
                    DataSettingsDivider()
                    DataPermissionsRow(symbol: "trash", title: l10n.s.advancedUninstallButton,
                        description: l10n.s.advancedUninstallDescription, tone: .destructive,
                        actionTitle: uninstallActionTitle, actionTone: .destructive,
                        actionRole: .destructive, actionEnabled: !working) { confirmAndUninstall() }
                        .settingsSectionAnchor(.uninstallLattice, cornerRadius: 12)
                        .settingsSearchable(l10n.s.advancedUninstallButton, anchor: .uninstallLattice,
                                            aliases: ["remove lattice", "delete lattice"])
                }
                .settingsSearchAliases(["xdg", "config file", "dotfiles", "settings file"])
            }
            .padding(22)
        }
        .background(DataPermissionsPalette(scheme).page)
        .background(PermissionDialogWindowReader(reference: dialogWindow))
        .alert(l10n.s.advancedUninstallFailedTitle, isPresented: $uninstallFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(uninstallFailedBody)
        }
        .alert(backup.importConfirmTitle, isPresented: $showImportConfirm) {
            Button(l10n.s.uninstallerCancel, role: .cancel) { pendingImport = nil }
            Button(backup.importAction) {
                if let pendingImport {
                    SettingsBackup.applyAndRelaunch(settings: pendingImport)
                }
            }
        } message: {
            let body = SettingsBackupSupport.omitsDynamicIslandSettings(pendingImport ?? [:])
                ? backup.importMissingIslandBody : backup.importConfirmBody
            if FileManager.default.fileExists(atPath: SettingsBackup.configFileURL.path) {
                Text(body + "\n\n" + backup.importConfigFileNotice)
            } else {
                Text(body)
            }
        }
        .alert(backup.configFileConfirmTitle, isPresented: $showConfigFileConfirm) {
            Button(l10n.s.uninstallerCancel, role: .cancel) {}
            Button(backup.configFileAction) {
                ScratchpadService.shared.prepareForSettingsBackup()
                savedConfigFile = SettingsBackup.writeConfigFile()
            }
        } message: {
            Text(String(format: backup.configFileConfirmFormat, configFileDisplayPath))
        }
    }
}
