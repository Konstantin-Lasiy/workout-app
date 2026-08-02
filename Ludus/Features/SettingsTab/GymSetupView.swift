import LudusCore
import LudusUI
import SwiftUI

/// Bar weight + plate inventory editor, one section per unit system.
///
/// `AppSettings.plateInventories` seeds with `.poundGym` and `.kilogramGym`;
/// this screen edits those in place — bar weight, per-plate counts, adding a
/// custom denomination, removing one, and resetting a gym back to its default.
struct GymSetupView: View {
    @Environment(AppSettings.self) private var settings
    @State private var addPlateContext: AddPlateContext?

    private struct AddPlateContext: Identifiable {
        let inventoryID: String
        var id: String { inventoryID }
    }

    var body: some View {
        @Bindable var settings = settings

        Form {
            ForEach($settings.plateInventories) { inventoryBinding in
                InventorySection(inventory: inventoryBinding) {
                    addPlateContext = AddPlateContext(inventoryID: inventoryBinding.wrappedValue.id)
                }
            }
        }
        .navigationTitle("Gym Setup")
        .sheet(item: $addPlateContext) { context in
            AddPlateSheet(unit: unit(forInventoryID: context.inventoryID)) { weightKg, count in
                addPlate(weightKg: weightKg, count: count, toInventoryID: context.inventoryID)
            }
        }
    }

    private func unit(forInventoryID id: String) -> MassUnit {
        settings.plateInventories.first { $0.id == id }?.unit ?? settings.displayUnit
    }

    private func addPlate(weightKg: Double, count: Int, toInventoryID id: String) {
        guard let index = settings.plateInventories.firstIndex(where: { $0.id == id }) else { return }
        settings.plateInventories[index].plates.append(PlateStock(weightKg: weightKg, count: count))
        settings.plateInventories[index].plates.sort { $0.weightKg > $1.weightKg }
    }
}

/// One gym's bar + plates.
private struct InventorySection: View {
    @Binding var inventory: PlateInventory
    let onAddPlate: () -> Void

    var body: some View {
        Section {
            BarWeightRow(inventory: $inventory)

            ForEach(inventory.plates.indices, id: \.self) { index in
                PlateRow(plate: $inventory.plates[index], unit: inventory.unit)
            }
            .onDelete { offsets in inventory.plates.remove(atOffsets: offsets) }

            Button {
                onAddPlate()
            } label: {
                Label("Add Plate", systemImage: "plus.circle")
            }
        } header: {
            Text(inventory.name)
        } footer: {
            Button("Reset to Default", role: .destructive) {
                inventory = PlateInventory.standard(for: inventory.unit)
            }
            .font(Tokens.TypeStyle.caption)
        }
    }
}

/// Editable bar weight, shown in the inventory's own unit.
private struct BarWeightRow: View {
    @Binding var inventory: PlateInventory
    @State private var text: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack {
            Text("Bar Weight")
            Spacer()
            TextField("Bar", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .focused($isFocused)
                .frame(maxWidth: 100)
            Text(inventory.unit.shortName)
                .foregroundStyle(Tokens.Colors.secondaryText)
        }
        .onAppear { syncText() }
        .onChange(of: isFocused) { _, focused in
            if !focused { commit() }
        }
    }

    private func syncText() {
        text = WeightFormatting.string(fromKilograms: inventory.barWeightKg, in: inventory.unit)
    }

    private func commit() {
        guard let value = WeightFormatting.displayValue(fromInput: text), value > 0 else {
            syncText()
            return
        }
        inventory.barWeightKg = inventory.unit.toKilograms(value)
        syncText()
    }
}

/// One plate denomination: weight (read-only here) and an owned-count stepper.
private struct PlateRow: View {
    @Binding var plate: PlateStock
    let unit: MassUnit

    var body: some View {
        Stepper(value: $plate.count, in: 0...40, step: 2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(WeightFormatting.string(fromKilograms: plate.weightKg, in: unit, includeUnit: true))
                Text("\(plate.count) total · \(plate.pairs) pair\(plate.pairs == 1 ? "" : "s")")
                    .font(Tokens.TypeStyle.caption)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            }
        }
    }
}

/// Sheet for adding a custom plate denomination to one inventory.
private struct AddPlateSheet: View {
    let unit: MassUnit
    let onAdd: (_ weightKg: Double, _ count: Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var weightText: String = ""
    @State private var count: Int = 2

    var body: some View {
        NavigationStack {
            Form {
                Section("Plate Weight (\(unit.shortName))") {
                    TextField("e.g. 10", text: $weightText)
                        .keyboardType(.decimalPad)
                }
                Section("Count Owned") {
                    Stepper("\(count) total · \(count / 2) pair\(count / 2 == 1 ? "" : "s")", value: $count, in: 2...40, step: 2)
                }
            }
            .navigationTitle("Add Plate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        guard let value = WeightFormatting.displayValue(fromInput: weightText), value > 0 else { return }
                        onAdd(unit.toKilograms(value), count)
                        dismiss()
                    }
                    .disabled(parsedWeight == nil)
                }
            }
        }
    }

    private var parsedWeight: Double? {
        guard let value = WeightFormatting.displayValue(fromInput: weightText), value > 0 else { return nil }
        return value
    }
}

#Preview {
    NavigationStack {
        GymSetupView()
    }
    .environment(AppSettings())
}
