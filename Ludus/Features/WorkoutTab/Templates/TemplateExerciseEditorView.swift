import LudusCore
import LudusUI
import SwiftUI

/// Per-exercise slot editor inside `TemplateEditorView`: target sets (add /
/// remove / reorder, each with type, reps and weight), a rest override, and
/// superset group assignment.
struct TemplateExerciseEditorView: View {
    @Binding var exercise: TemplateEditorView.DraftExercise
    /// Superset groups already used by sibling exercises in this template,
    /// so the group picker can offer existing groups to join.
    let usedSupersetGroups: [Int]

    @Environment(AppSettings.self) private var settings

    private var restBinding: Binding<Int> {
        Binding(
            get: { exercise.restSeconds ?? settings.defaultRestSeconds },
            set: { exercise.restSeconds = $0 }
        )
    }

    private var restLabel: String {
        let value = exercise.restSeconds ?? settings.defaultRestSeconds
        return exercise.restSeconds == nil ? "Rest: \(value)s (app default)" : "Rest: \(value)s"
    }

    private var supersetChoices: [Int] {
        Set(usedSupersetGroups + [exercise.supersetGroup].compactMap { $0 }).sorted()
    }

    var body: some View {
        Form {
            Section {
                ForEach($exercise.sets) { $set in
                    TargetSetRow(set: $set, settings: settings)
                }
                .onDelete { exercise.sets.remove(atOffsets: $0) }
                .onMove { exercise.sets.move(fromOffsets: $0, toOffset: $1) }

                Button {
                    exercise.sets.append(TemplateEditorView.DraftSet())
                } label: {
                    Label("Add Set", systemImage: "plus")
                }
            } header: {
                // `EditButton()` lives here, scoped to this section's
                // reorder/delete affordances, rather than in the navigation
                // bar where it read as though it applied to the whole form.
                HStack {
                    Text("Target Sets")
                    Spacer()
                    EditButton()
                }
            }

            Section("Rest") {
                Stepper(restLabel, value: restBinding, in: 0...600, step: 15)
                if exercise.restSeconds != nil {
                    Button("Use App Default") { exercise.restSeconds = nil }
                }
            }

            Section {
                Picker("Group", selection: $exercise.supersetGroup) {
                    Text("None").tag(Int?.none)
                    ForEach(supersetChoices, id: \.self) { group in
                        Text(SupersetStyle.label(for: group)).tag(Int?.some(group))
                    }
                }
                Button {
                    exercise.supersetGroup = nextSupersetGroup()
                } label: {
                    Label("New Superset Group", systemImage: "link")
                }
            } header: {
                Text("Superset")
            } footer: {
                Text("Exercises sharing a group are performed back-to-back with no rest between them.")
            }
        }
        .navigationTitle(exercise.exerciseName)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func nextSupersetGroup() -> Int {
        (usedSupersetGroups.max() ?? -1) + 1
    }
}

private struct TargetSetRow: View {
    @Binding var set: TemplateEditorView.DraftSet
    let settings: AppSettings

    private static let typeOptions: [SetType] = [.normal, .warmup]

    private var repsText: Binding<String> {
        Binding(
            get: { set.targetReps.map(String.init) ?? "" },
            set: { set.targetReps = Int($0) }
        )
    }

    private var weightText: Binding<String> {
        Binding(
            get: { set.targetWeightKg.map { settings.formatted(kilograms: $0, includeUnit: false) } ?? "" },
            set: { newValue in
                set.targetWeightKg = newValue.isEmpty ? nil : settings.kilograms(fromInput: newValue)
            }
        )
    }

    var body: some View {
        HStack(spacing: Tokens.Spacing.sm) {
            Picker("Type", selection: $set.type) {
                ForEach(Self.typeOptions, id: \.self) { type in
                    Text(type == .warmup ? "Warm-up" : "Normal").tag(type)
                }
            }
            .pickerStyle(.menu)
            .frame(width: 120)

            TextField("Reps", text: repsText)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .frame(width: 50)

            Text("×")
                .foregroundStyle(Tokens.Colors.secondaryText)

            TextField(settings.displayUnit.shortName, text: weightText)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
        }
    }
}
