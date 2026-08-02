import LudusCore
import SwiftUI

/// Compact sheet for editing one performed set's weight, reps, type and RPE.
///
/// Mutates `set` (a live `@Model` instance) directly and calls `onSave` on
/// commit — there is no separate draft model, matching the rest of History's
/// "persist immediately" editing style.
struct WorkoutSetEditSheet: View {
    let set: WorkoutSet
    let displayUnit: MassUnit
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var weightText: String
    @State private var repsText: String
    @State private var setType: SetType
    @State private var rpeText: String

    init(set: WorkoutSet, displayUnit: MassUnit, onSave: @escaping () -> Void) {
        self.set = set
        self.displayUnit = displayUnit
        self.onSave = onSave
        _weightText = State(initialValue: WeightFormatting.string(fromKilograms: set.weightKg, in: displayUnit))
        _repsText = State(initialValue: "\(set.reps)")
        _setType = State(initialValue: set.setType)
        _rpeText = State(initialValue: set.rpe.map { HistoryFormatting.rpe($0) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Weight & Reps") {
                    LabeledContent("Weight") {
                        TextField(displayUnit.shortName, text: $weightText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Reps") {
                        TextField("Reps", text: $repsText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                }

                Section("Type") {
                    Picker("Set Type", selection: $setType) {
                        ForEach(SetType.allCases, id: \.self) { type in
                            Text(type.displayName).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    TextField("Optional, 1\u{2013}10", text: $rpeText)
                        .keyboardType(.decimalPad)
                } header: {
                    Text("RPE")
                } footer: {
                    Text("Rate of perceived exertion. Leave blank if you didn\u{2019}t log one.")
                }
            }
            .navigationTitle("Edit Set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { commit() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func commit() {
        if let kilograms = WeightFormatting.kilograms(fromInput: weightText, unit: displayUnit) {
            set.weightKg = max(0, kilograms)
        }
        if let reps = Int(repsText.trimmingCharacters(in: .whitespaces)) {
            set.reps = max(0, reps)
        }
        set.setType = setType

        let trimmedRPE = rpeText.trimmingCharacters(in: .whitespaces)
        if trimmedRPE.isEmpty {
            set.rpe = nil
        } else if let rpe = Double(trimmedRPE.replacingOccurrences(of: ",", with: ".")) {
            set.rpe = min(10, max(0, rpe))
        }

        onSave()
        dismiss()
    }
}
