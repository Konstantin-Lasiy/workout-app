import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Settings tab: units, rest timer defaults, gym plate inventory, the plate
/// calculator, data import/export, Health, and About.
struct SettingsTabView: View {
    @Environment(AppSettings.self) private var settings
    @State private var showingPlateCalculator = false

    var body: some View {
        NavigationStack {
            Form {
                unitsSection(settings: settings)
                timersSection(settings: settings)
                gymSetupSection(settings: settings)
                plateCalculatorSection
                dataSection
                healthSection
                aboutSection
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showingPlateCalculator) {
                PlateCalculatorView(targetWeightKg: nil)
            }
        }
    }

    // MARK: - Units

    private func unitsSection(settings: AppSettings) -> some View {
        @Bindable var settings = settings
        return Section("Units") {
            Picker("Weight", selection: $settings.displayUnit) {
                ForEach(MassUnit.allCases, id: \.self) { unit in
                    Text(unit.displayName).tag(unit)
                }
            }
            LabeledContent("Example", value: settings.formatted(kilograms: 60))
        }
    }

    // MARK: - Timers

    private func timersSection(settings: AppSettings) -> some View {
        @Bindable var settings = settings
        return Section("Timers") {
            Stepper(
                "Default rest: \(settings.defaultRestSeconds)s",
                value: $settings.defaultRestSeconds,
                in: 0...300,
                step: 15
            )
            // Persisted here; the rest-timer workstream reads these at integration.
            Toggle("Sound", isOn: $settings.restTimerSoundEnabled)
            Toggle("Haptics", isOn: $settings.restTimerHapticsEnabled)
        }
    }

    // MARK: - Gym setup

    private func gymSetupSection(settings: AppSettings) -> some View {
        Section("Gym Setup") {
            NavigationLink {
                GymSetupView()
            } label: {
                Label("Plates & Bar", systemImage: "scalemass")
            }
            LabeledContent(
                "Current Bar",
                value: settings.formatted(kilograms: settings.selectedInventory.barWeightKg, includeUnit: true)
            )
        }
    }

    // MARK: - Plate calculator

    private var plateCalculatorSection: some View {
        Section("Plate Calculator") {
            Button {
                showingPlateCalculator = true
            } label: {
                Label("Plate Calculator", systemImage: "square.stack.3d.up")
            }
        }
    }

    // MARK: - Data

    private var dataSection: some View {
        Section("Data") {
            NavigationLink {
                // INTEGRATION: link StrongImportView (Import workstream)
                StrongImportDestinationStub()
            } label: {
                Label("Import from Strong", systemImage: "square.and.arrow.down")
            }

            ExportCSVRow()
        }
    }

    // MARK: - Health

    private var healthSection: some View {
        Section {
            // INTEGRATION: HealthKit
            Toggle("Apple Health", isOn: .constant(false))
                .disabled(true)
        } header: {
            Text("Health")
        } footer: {
            Text("Connects at a later stage")
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Version", value: appVersionString)
            Text("Exercise media © Gymvisual — personal use")
                .font(Tokens.TypeStyle.caption)
                .foregroundStyle(Tokens.Colors.secondaryText)
        }
    }

    private var appVersionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(version) (\(build))"
    }
}

/// Placeholder destination until the Import workstream's `StrongImportView`
/// replaces it. Lives here (not in `Import/`) so this file compiles standalone
/// without depending on that workstream's territory.
private struct StrongImportDestinationStub: View {
    var body: some View {
        EmptyStateView(
            title: "Import from Strong",
            systemImage: "square.and.arrow.down",
            message: "Strong CSV import is coming soon."
        )
        .navigationTitle("Import from Strong")
    }
}

/// Exports all completed workouts as CSV via the share sheet.
///
/// The temp file is (re)written whenever the completed-workout count or the
/// display unit changes, so the share sheet always offers current data
/// without writing to disk on every body evaluation.
private struct ExportCSVRow: View {
    @Environment(AppSettings.self) private var settings
    @Query(
        filter: #Predicate<Workout> { $0.finishedAt != nil },
        sort: \Workout.startedAt,
        order: .reverse
    )
    private var completedWorkouts: [Workout]

    @State private var exportURL: URL?

    var body: some View {
        Group {
            if let exportURL {
                ShareLink(item: exportURL) {
                    Label("Export CSV", systemImage: "square.and.arrow.up")
                }
            } else {
                Label("Export CSV", systemImage: "square.and.arrow.up")
                    .foregroundStyle(Tokens.Colors.secondaryText)
            }
        }
        .disabled(completedWorkouts.isEmpty)
        .task(id: exportTaskID) {
            exportURL = try? WorkoutCSVExporter.writeTemporaryFile(workouts: completedWorkouts, settings: settings)
        }
    }

    private var exportTaskID: String {
        "\(completedWorkouts.count)-\(settings.displayUnit.rawValue)"
    }
}

#Preview {
    SettingsTabView()
        .environment(AppSettings())
}
