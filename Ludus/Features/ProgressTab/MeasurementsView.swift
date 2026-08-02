import Charts
import LudusCore
import LudusUI
import SwiftData
import SwiftUI

// MARK: - Formatting

/// Measurement values are one column of mixed dimensions — kilograms, centimetres
/// or percent — so every readout goes through here.
enum MeasurementFormat {
    static func unitLabel(for type: BodyMeasurementType, displayUnit: MassUnit) -> String {
        switch type.dimension {
        case .mass: displayUnit.shortName
        case .length: "cm"
        case .percent: "%"
        }
    }

    /// Stored value -> the number shown to the user.
    static func displayValue(_ stored: Double, type: BodyMeasurementType, displayUnit: MassUnit) -> Double {
        type.dimension == .mass ? displayUnit.fromKilograms(stored) : stored
    }

    /// A number typed by the user -> the value to store.
    static func storedValue(_ display: Double, type: BodyMeasurementType, displayUnit: MassUnit) -> Double {
        type.dimension == .mass ? displayUnit.toKilograms(display) : display
    }

    static func text(
        _ stored: Double,
        type: BodyMeasurementType,
        displayUnit: MassUnit,
        includeUnit: Bool = true
    ) -> String {
        let value = displayValue(stored, type: type, displayUnit: displayUnit)
        let number = value.formatted(.number.precision(.fractionLength(0...1)))
        guard includeUnit else { return number }
        let unit = unitLabel(for: type, displayUnit: displayUnit)
        return type.dimension == .percent ? "\(number)\(unit)" : "\(number) \(unit)"
    }
}

// MARK: - List of tracked measurements

/// Every measurement type, with its latest reading. Types with no history sit in
/// a second section so they are still one tap away from being logged.
struct MeasurementsView: View {
    @Environment(AppSettings.self) private var settings
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var measurements: [BodyMeasurement]

    @State private var loggingType: MeasurementTypeSelection?

    private var latestByType: [BodyMeasurementType: BodyMeasurement] {
        var latest: [BodyMeasurementType: BodyMeasurement] = [:]
        for measurement in measurements {
            guard let type = measurement.measurementType else { continue }
            if let existing = latest[type], existing.date >= measurement.date { continue }
            latest[type] = measurement
        }
        return latest
    }

    var body: some View {
        let latest = latestByType
        let tracked = BodyMeasurementType.allCases.filter { latest[$0] != nil }
        let untracked = BodyMeasurementType.allCases.filter { latest[$0] == nil }

        List {
            if tracked.isEmpty {
                Section {
                    EmptyStateView(
                        title: "No Measurements Yet",
                        systemImage: "figure",
                        message: "Log your body weight to start a trend line.",
                        actionTitle: "Log Bodyweight",
                        action: { loggingType = MeasurementTypeSelection(type: .bodyweight) }
                    )
                    .padding(.vertical, Tokens.Spacing.xl)
                    .listRowBackground(Color.clear)
                }
            } else {
                Section("Tracked") {
                    ForEach(tracked, id: \.self) { type in
                        NavigationLink {
                            MeasurementDetailView(type: type)
                        } label: {
                            row(type: type, measurement: latest[type])
                        }
                    }
                }
            }

            Section("Not Tracked") {
                ForEach(untracked, id: \.self) { type in
                    Button {
                        loggingType = MeasurementTypeSelection(type: type)
                    } label: {
                        HStack {
                            Text(type.displayName)
                                .foregroundStyle(Tokens.Colors.primaryText)
                            Spacer()
                            Image(systemName: "plus.circle")
                                .foregroundStyle(Tokens.Colors.accent)
                        }
                    }
                }
            }
        }
        .navigationTitle("Measurements")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $loggingType) { selection in
            MeasurementEditorView(type: selection.type)
        }
    }

    private func row(type: BodyMeasurementType, measurement: BodyMeasurement?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(type.displayName)
                if let measurement {
                    Text(ProgressFormat.mediumDate(measurement.date))
                        .font(Tokens.TypeStyle.caption)
                        .foregroundStyle(Tokens.Colors.secondaryText)
                }
            }
            Spacer()
            if let measurement {
                Text(
                    MeasurementFormat.text(
                        measurement.valueKgOrCm,
                        type: type,
                        displayUnit: settings.displayUnit
                    )
                )
                .font(Tokens.TypeStyle.numeric)
                .foregroundStyle(Tokens.Colors.secondaryText)
            }
        }
    }
}

/// Sheet payload. A wrapper rather than a retroactive `Identifiable`
/// conformance on `BodyMeasurementType`, so no other feature can collide with it.
struct MeasurementTypeSelection: Identifiable {
    let type: BodyMeasurementType
    var id: String { type.rawValue }
}

// MARK: - One measurement type

/// Chart plus editable history for a single measurement type.
struct MeasurementDetailView: View {
    private let type: BodyMeasurementType

    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Query private var measurements: [BodyMeasurement]

    @State private var range: ChartRange = .sixMonths
    @State private var isAdding = false
    @State private var editing: BodyMeasurement?

    init(type: BodyMeasurementType) {
        self.type = type
        let raw = type.rawValue
        _measurements = Query(
            filter: #Predicate<BodyMeasurement> { $0.type == raw },
            sort: \.date,
            order: .reverse
        )
    }

    private var series: [DatedValue] {
        measurements
            .map {
                DatedValue(
                    date: $0.date,
                    value: MeasurementFormat.displayValue(
                        $0.valueKgOrCm, type: type, displayUnit: settings.displayUnit
                    )
                )
            }
            .sorted { $0.date < $1.date }
    }

    var body: some View {
        List {
            if measurements.isEmpty {
                Section {
                    EmptyStateView(
                        title: "No \(type.displayName) Entries",
                        systemImage: "chart.xyaxis.line",
                        message: "Add an entry and the trend line appears here.",
                        actionTitle: "Add Entry",
                        action: { isAdding = true }
                    )
                    .padding(.vertical, Tokens.Spacing.xl)
                    .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    Picker("Range", selection: $range) {
                        ForEach(ChartRange.allCases) { range in
                            Text(range.displayName).tag(range)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowSeparator(.hidden)

                    MeasurementChart(
                        series: ChartWindow.filter(series, to: range),
                        movingAverage: type == .bodyweight
                            ? ChartWindow.filter(
                                SeriesMath.movingAverage(series, windowDays: 7), to: range
                              )
                            : [],
                        unitLabel: MeasurementFormat.unitLabel(for: type, displayUnit: settings.displayUnit)
                    )
                    .listRowInsets(EdgeInsets(top: Tokens.Spacing.sm, leading: Tokens.Spacing.sm, bottom: Tokens.Spacing.md, trailing: Tokens.Spacing.lg))
                } footer: {
                    if type == .bodyweight {
                        Text("The dashed line is a 7-day moving average.")
                    }
                }

                Section("History") {
                    ForEach(measurements) { measurement in
                        Button {
                            editing = measurement
                        } label: {
                            HStack {
                                Text(ProgressFormat.mediumDate(measurement.date))
                                    .foregroundStyle(Tokens.Colors.primaryText)
                                Spacer()
                                Text(
                                    MeasurementFormat.text(
                                        measurement.valueKgOrCm,
                                        type: type,
                                        displayUnit: settings.displayUnit
                                    )
                                )
                                .font(Tokens.TypeStyle.numeric)
                                .foregroundStyle(Tokens.Colors.secondaryText)
                            }
                        }
                    }
                    .onDelete(perform: delete)
                }
            }
        }
        .navigationTitle(type.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Entry", systemImage: "plus") { isAdding = true }
            }
        }
        .sheet(isPresented: $isAdding) {
            MeasurementEditorView(type: type)
        }
        .sheet(item: $editing) { measurement in
            MeasurementEditorView(type: type, existing: measurement)
        }
    }

    private func delete(_ offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(measurements[index])
        }
        try? modelContext.save()
    }
}

/// Line chart for one measurement type, with an optional moving-average overlay.
struct MeasurementChart: View {
    let series: [DatedValue]
    var movingAverage: [DatedValue] = []
    let unitLabel: String

    var body: some View {
        Chart {
            ForEach(series) { point in
                LineMark(
                    x: .value("Date", point.date),
                    y: .value(unitLabel, point.value),
                    series: .value("Series", "reading")
                )
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                .foregroundStyle(Tokens.Colors.accent)

                PointMark(
                    x: .value("Date", point.date),
                    y: .value(unitLabel, point.value)
                )
                .symbolSize(series.count <= 60 ? 16 : 0)
                .foregroundStyle(Tokens.Colors.accent)
            }

            ForEach(movingAverage) { point in
                LineMark(
                    x: .value("Date", point.date),
                    y: .value(unitLabel, point.value),
                    series: .value("Series", "average")
                )
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                .foregroundStyle(Tokens.Colors.record)
            }
        }
        .chartYScale(domain: domain)
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(number.formatted(.number.precision(.fractionLength(0))))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) {
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .frame(height: 200)
        .accessibilityLabel("Trend in \(unitLabel)")
    }

    private var domain: ClosedRange<Double> {
        let values = series.map(\.value) + movingAverage.map(\.value)
        guard let lowest = values.min(), let highest = values.max() else { return 0...1 }
        let padding = max((highest - lowest) * 0.15, 0.5)
        return (lowest - padding)...(highest + padding)
    }
}

// MARK: - Editor

/// Add or edit one measurement. Input is in the display unit; storage is kg / cm / %.
struct MeasurementEditorView: View {
    let type: BodyMeasurementType
    var existing: BodyMeasurement?

    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    private let healthKit = HealthKitService.shared

    @State private var text: String = ""
    @State private var date: Date = Date()
    @State private var isImportingFromHealth = false
    @FocusState private var isFocused: Bool

    private var unitLabel: String {
        MeasurementFormat.unitLabel(for: type, displayUnit: settings.displayUnit)
    }

    /// Health only has bodyweight, so the import affordance only makes sense
    /// for that measurement type — and only once the user has actually
    /// turned the integration on.
    private var canImportFromHealth: Bool {
        type == .bodyweight && healthKit.isAvailable && healthKit.isEnabled
    }

    private var parsedDisplayValue: Double? {
        guard let value = WeightFormatting.displayValue(fromInput: text), value > 0 else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Value", text: $text)
                            .keyboardType(.decimalPad)
                            .font(Tokens.TypeStyle.numeric)
                            .focused($isFocused)
                        Text(unitLabel)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    }
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                } header: {
                    Text(type.displayName)
                }

                if canImportFromHealth {
                    Section {
                        Button {
                            Task { await importFromHealth() }
                        } label: {
                            if isImportingFromHealth {
                                ProgressView()
                            } else {
                                Label("Use Latest from Health", systemImage: "heart.fill")
                            }
                        }
                        .disabled(isImportingFromHealth)
                    }
                }
            }
            .navigationTitle(existing == nil ? "Log \(type.displayName)" : "Edit Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(parsedDisplayValue == nil)
                }
            }
            .onAppear {
                if let existing {
                    date = existing.date
                    text = MeasurementFormat.text(
                        existing.valueKgOrCm,
                        type: type,
                        displayUnit: settings.displayUnit,
                        includeUnit: false
                    )
                }
                isFocused = true
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        guard let display = parsedDisplayValue else { return }
        let stored = MeasurementFormat.storedValue(display, type: type, displayUnit: settings.displayUnit)
        if let existing {
            existing.date = date
            existing.valueKgOrCm = stored
        } else {
            modelContext.insert(
                BodyMeasurement(date: date, type: type, valueKgOrCm: stored)
            )
        }
        try? modelContext.save()
        if type == .bodyweight {
            Task { await healthKit.saveBodyMass(kg: stored, date: date) }
        }
        dismiss()
    }

    /// Pre-fills the editor from the latest Health body-mass sample. Leaves
    /// the fields untouched if there is nothing to import — the button just
    /// does nothing rather than showing an error for what is a routine case
    /// (no Health data yet, permission not actually granted, etc).
    private func importFromHealth() async {
        isImportingFromHealth = true
        defer { isImportingFromHealth = false }
        guard let latest = await healthKit.fetchLatestBodyMass() else { return }
        date = latest.date
        text = MeasurementFormat.text(
            latest.kg, type: type, displayUnit: settings.displayUnit, includeUnit: false
        )
    }
}

#Preview {
    NavigationStack {
        MeasurementsView()
    }
    .environment(AppSettings())
    .modelContainer(for: LudusSchema.models, inMemory: true)
}
