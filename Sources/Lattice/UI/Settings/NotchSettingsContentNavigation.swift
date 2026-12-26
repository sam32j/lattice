import SwiftUI
import EventKit

enum NotchSettingsPopover: Hashable {
    case music
    case calendar
    case timer
}

extension NotchSettings {
    func moduleEnableBinding(_ module: NotchModule) -> Binding<Bool> {
        Binding(get: { moduleBinding(module).wrappedValue && (moduleFeature(module) == nil || module.isAvailable()) }, set: { enabled in
            let ownedFeatures: [AppFeature]
            if let feature = moduleFeature(module) {
                ownedFeatures = [feature]
            } else {
                ownedFeatures = []
            }
            for feature in ownedFeatures where AppFeature.dynamicIslandExtensions.contains(feature) {
                FeatureRuntime.shared.setIslandFeature(feature, enabled: enabled)
            }
            if enabled, let feature = ownedFeatures.first,
               !AppFeature.dynamicIslandExtensions.contains(feature), !feature.isAvailable {
                feature.openSettingsPage()
            }
            moduleBinding(module).wrappedValue = enabled
            sync()
        })
    }

    func isShown(_ module: NotchModule) -> Bool {
        module.isAvailable() && moduleBinding(module).wrappedValue
    }
}
