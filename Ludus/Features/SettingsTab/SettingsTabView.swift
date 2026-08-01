import LudusCore
import SwiftUI

/// Settings tab. Mostly a placeholder, but the unit toggle and rest default are
/// live already because everything else is built on top of them.
struct SettingsTabView: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings

        NavigationStack {
            Form {
                Section("Units") {
                    Picker("Weight", selection: $settings.displayUnit) {
                        ForEach(MassUnit.allCases, id: \.self) { unit in
                            Text(unit.displayName).tag(unit)
                        }
                    }
                    LabeledContent("Example", value: settings.formatted(kilograms: 60))
                }

                Section("Rest Timer") {
                    Stepper(
                        "Default rest: \(settings.defaultRestSeconds)s",
                        value: $settings.defaultRestSeconds,
                        in: 0...600,
                        step: 15
                    )
                }

                Section("Plates") {
                    LabeledContent("Inventory", value: settings.selectedInventory.name)
                    LabeledContent(
                        "Bar",
                        value: WeightFormatting.string(
                            fromKilograms: settings.selectedInventory.barWeightKg,
                            in: settings.displayUnit,
                            includeUnit: true
                        )
                    )
                }

                Section {
                    Text("Profile, backup, sync and appearance settings are coming soon.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
        }
    }
}

#Preview {
    SettingsTabView()
        .environment(AppSettings())
}
