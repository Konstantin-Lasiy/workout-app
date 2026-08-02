import LudusCore
import LudusUI
import SwiftUI

/// Reusable plate-loading calculator, presented as a sheet.
///
/// The Active Workout workstream mounts this against a set's target weight at
/// integration (`PlateCalculatorView(targetWeightKg: set.weightKg)`); Settings
/// opens it standalone with `nil`, meaning the user types the target themselves.
public struct PlateCalculatorView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    private let initialTargetKg: Double?

    @State private var targetText: String = ""
    @State private var selectedInventoryID: String = ""
    @State private var didConfigure = false

    public init(targetWeightKg: Double?) {
        self.initialTargetKg = targetWeightKg
    }

    public var body: some View {
        NavigationStack {
            Form {
                targetSection
                barSection
                if let solution {
                    loadingSection(solution)
                }
            }
            .navigationTitle("Plate Calculator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { configureIfNeeded() }
        }
    }

    // MARK: - Sections

    private var targetSection: some View {
        Section("Target Weight") {
            HStack(spacing: Tokens.Spacing.md) {
                Button {
                    adjustTarget(by: -step)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)

                TextField("Weight", text: $targetText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .font(Tokens.TypeStyle.numeric.weight(.semibold))

                Text(settings.displayUnit.shortName)
                    .foregroundStyle(Tokens.Colors.secondaryText)

                Button {
                    adjustTarget(by: step)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, Tokens.Spacing.xs)
        }
    }

    private var barSection: some View {
        Section("Bar") {
            Picker("Inventory", selection: $selectedInventoryID) {
                ForEach(settings.plateInventories) { inventory in
                    Text(inventory.name).tag(inventory.id)
                }
            }
            if let selectedInventory {
                LabeledContent("Bar Weight", value: settings.formatted(kilograms: selectedInventory.barWeightKg))
            }
        }
    }

    private func loadingSection(_ solution: PlateSolution) -> some View {
        Section("Loading — Per Side") {
            PlateBarView(solution: solution, unit: settings.displayUnit)
                .listRowInsets(EdgeInsets())
                .padding(.vertical, Tokens.Spacing.lg)
                .frame(maxWidth: .infinity)

            if solution.perSide.isEmpty {
                Text("Bar only")
                    .foregroundStyle(Tokens.Colors.secondaryText)
            } else {
                ForEach(Array(solution.perSide.enumerated()), id: \.offset) { _, plateCount in
                    LabeledContent(settings.formatted(kilograms: plateCount.weightKg, includeUnit: true)) {
                        Text("× \(plateCount.count) per side")
                    }
                }
            }

            if solution.isExact {
                Label("Exact match", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Tokens.Colors.success)
                    .font(Tokens.TypeStyle.caption)
            } else {
                Label(
                    "Nearest achievable: \(settings.formatted(kilograms: solution.achievedTotalKg, includeUnit: true)) "
                        + "(off by \(settings.formatted(kilograms: abs(solution.residualKg), includeUnit: true)))",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .foregroundStyle(Tokens.Colors.warmup)
                .font(Tokens.TypeStyle.caption)
            }
        }
    }

    // MARK: - Derived state

    /// Quick +/- increment: the smallest jump a lifter actually loads in each unit system.
    private var step: Double { settings.displayUnit == .lb ? 5 : 2.5 }

    private var selectedInventory: PlateInventory? {
        settings.plateInventories.first { $0.id == selectedInventoryID }
    }

    private var targetDisplayValue: Double {
        WeightFormatting.displayValue(fromInput: targetText) ?? 0
    }

    private var solution: PlateSolution? {
        guard let selectedInventory else { return nil }
        let targetKg = settings.displayUnit.toKilograms(targetDisplayValue)
        return selectedInventory.solve(targetTotalKg: targetKg)
    }

    // MARK: - Actions

    private func configureIfNeeded() {
        guard !didConfigure else { return }
        didConfigure = true

        selectedInventoryID = settings.selectedInventory.id

        let initialDisplay: Double
        if let initialTargetKg {
            initialDisplay = settings.displayUnit.fromKilograms(initialTargetKg)
        } else {
            initialDisplay = settings.displayUnit.fromKilograms(settings.selectedInventory.barWeightKg)
        }
        targetText = WeightFormatting.string(displayValue: initialDisplay, in: settings.displayUnit)
    }

    private func adjustTarget(by delta: Double) {
        let newValue = max(0, targetDisplayValue + delta)
        targetText = WeightFormatting.string(displayValue: newValue, in: settings.displayUnit)
    }
}

/// Side-view of a loaded barbell: bar shaft, sleeve, then plates heaviest-first
/// out from the sleeve — the order a lifter actually loads them in. Plates use
/// a grayscale ramp (heavier = darker) plus a text label rather than a fixed
/// color code, since gym plate colors vary by brand and unit system.
private struct PlateBarView: View {
    let solution: PlateSolution
    let unit: MassUnit

    private var maxWeightKg: Double {
        solution.perSide.map(\.weightKg).max() ?? 1
    }

    private var expandedPlates: [Double] {
        solution.perSide.flatMap { plateCount in
            Array(repeating: plateCount.weightKg, count: plateCount.count)
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            // Bar shaft, running toward the center of the barbell.
            Rectangle()
                .fill(Tokens.Colors.secondaryText.opacity(0.5))
                .frame(width: 44, height: 8)

            // Sleeve collar.
            RoundedRectangle(cornerRadius: 2)
                .fill(Tokens.Colors.secondaryText.opacity(0.7))
                .frame(width: 8, height: 16)

            if expandedPlates.isEmpty {
                Text("—")
                    .foregroundStyle(Tokens.Colors.secondaryText)
                    .padding(.horizontal, Tokens.Spacing.md)
            } else {
                ForEach(expandedPlates.indices, id: \.self) { index in
                    let weightKg = expandedPlates[index]
                    VStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color(white: shade(for: weightKg)))
                            .frame(width: 18, height: height(for: weightKg))
                        Text(WeightFormatting.string(fromKilograms: weightKg, in: unit))
                            .font(.system(size: 9))
                            .foregroundStyle(Tokens.Colors.secondaryText)
                            .fixedSize()
                    }
                }
            }
        }
        .frame(height: 110, alignment: .bottom)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityDescription)
    }

    private func height(for weightKg: Double) -> CGFloat {
        let minHeight: CGFloat = 40
        let maxHeight: CGFloat = 90
        guard maxWeightKg > 0 else { return minHeight }
        let ratio = weightKg / maxWeightKg
        return minHeight + (maxHeight - minHeight) * CGFloat(ratio)
    }

    private func shade(for weightKg: Double) -> Double {
        guard maxWeightKg > 0 else { return 0.55 }
        let ratio = weightKg / maxWeightKg
        // Heaviest plate renders near-black; lightest stays a legible mid-gray.
        return 0.72 - ratio * 0.6
    }

    private var accessibilityDescription: String {
        guard !solution.perSide.isEmpty else { return "Bar only, no plates loaded" }
        let parts = solution.perSide.map {
            "\($0.count) times \(WeightFormatting.string(fromKilograms: $0.weightKg, in: unit, includeUnit: true))"
        }
        return "Per side, heaviest first: " + parts.joined(separator: ", ")
    }
}

#Preview {
    PlateCalculatorView(targetWeightKg: MassUnit.lb.toKilograms(225))
        .environment(AppSettings())
}
