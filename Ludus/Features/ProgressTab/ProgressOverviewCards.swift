import Charts
import LudusCore
import LudusUI
import SwiftUI

// MARK: - This week

/// Workouts, volume and sets for the current week, with a change against last week.
struct WeekSummaryCard: View {
    let current: PeriodSummary
    let previous: PeriodSummary
    let unit: MassUnit

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.sm) {
            tile(
                value: "\(current.workoutCount)",
                label: current.workoutCount == 1 ? "Workout" : "Workouts",
                delta: delta(Double(current.workoutCount), Double(previous.workoutCount))
            )
            Divider()
            tile(
                value: ProgressFormat.volume(kilograms: current.volumeKg, unit: unit, includeUnit: false),
                label: "Volume (\(unit.shortName))",
                delta: delta(current.volumeKg, previous.volumeKg)
            )
            Divider()
            tile(
                value: "\(current.setCount)",
                label: current.setCount == 1 ? "Set" : "Sets",
                delta: delta(Double(current.setCount), Double(previous.setCount))
            )
        }
        .frame(maxWidth: .infinity)
    }

    private func tile(value: String, label: String, delta: String?) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title2.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(Tokens.TypeStyle.caption)
                .foregroundStyle(Tokens.Colors.secondaryText)
            Text(delta ?? " ")
                .font(Tokens.TypeStyle.caption)
                .foregroundStyle(
                    (delta?.hasPrefix("+") ?? false) ? Tokens.Colors.success : Tokens.Colors.secondaryText
                )
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// Percentage change against last week, omitted when there is nothing to compare to.
    private func delta(_ current: Double, _ previous: Double) -> String? {
        guard previous > 0 else { return nil }
        let change = (current - previous) / previous * 100
        guard abs(change) >= 1 else { return "even" }
        let sign = change > 0 ? "+" : ""
        return "\(sign)\(change.formatted(.number.precision(.fractionLength(0))))%"
    }
}

// MARK: - Weekly volume

/// Twelve weeks of working volume, already converted to the display unit.
struct WeeklyVolumeChart: View {
    let series: [DatedValue]
    let unit: MassUnit

    var body: some View {
        Chart(series) { point in
            BarMark(
                x: .value("Week", point.date, unit: .weekOfYear),
                y: .value("Volume", point.value)
            )
            .foregroundStyle(Tokens.Colors.accent.gradient)
            .cornerRadius(Tokens.Radius.small)
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(ProgressFormat.compact(number))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .weekOfYear, count: 3)) {
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .frame(height: 170)
        .accessibilityLabel("Weekly volume in \(unit.shortName), last 12 weeks")
    }
}

// MARK: - Muscle split

/// Working sets per muscle group, busiest group first.
struct MuscleSplitChart: View {
    let counts: [MuscleGroupCount]

    private var labelled: [(group: String, sets: Int)] {
        counts.map { (group: $0.group.capitalized, sets: $0.setCount) }
    }

    var body: some View {
        Chart(labelled, id: \.group) { row in
            BarMark(
                x: .value("Sets", row.sets),
                y: .value("Muscle group", row.group)
            )
            .foregroundStyle(Tokens.Colors.accent.gradient)
            .cornerRadius(Tokens.Radius.small)
            .annotation(position: .trailing, alignment: .leading) {
                Text("\(row.sets)")
                    .font(Tokens.TypeStyle.caption)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            }
        }
        .chartYScale(domain: labelled.map(\.group))
        .chartXAxis(.hidden)
        .chartPlotStyle { plot in
            plot.padding(.trailing, Tokens.Spacing.xl)
        }
        .frame(height: max(CGFloat(labelled.count) * 32, 60))
        .accessibilityLabel("Sets per muscle group over the last four weeks")
    }
}

// MARK: - PR feed

/// One row in the recent-records feed.
struct RecentPRRow: View {
    let event: PREvent
    let exerciseName: String
    let unit: MassUnit

    var body: some View {
        HStack(spacing: Tokens.Spacing.md) {
            Image(systemName: "trophy.fill")
                .foregroundStyle(Tokens.Colors.record)
                .frame(width: 22)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(exerciseName)
                    .font(Tokens.TypeStyle.rowTitle)
                    .lineLimit(1)
                Text("\(event.kind.displayName) · \(ProgressFormat.shortDate(event.date))")
                    .font(Tokens.TypeStyle.caption)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            }

            Spacer(minLength: Tokens.Spacing.sm)

            VStack(alignment: .trailing, spacing: 2) {
                Text(ProgressFormat.recordValue(kilograms: event.valueKg, kind: event.kind, unit: unit))
                    .font(Tokens.TypeStyle.numeric)
                    .fontWeight(.semibold)
                Text(ProgressFormat.setDescription(weightKg: event.weightKg, reps: event.reps, unit: unit))
                    .font(Tokens.TypeStyle.caption)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
