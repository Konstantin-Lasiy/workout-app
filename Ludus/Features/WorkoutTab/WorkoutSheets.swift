import LudusCore
import LudusUI
import SwiftData
import SwiftUI

// MARK: - Formatting helpers

/// Elapsed time in the two shapes the workout screen needs.
enum ElapsedFormatting {
    /// `12:34`, or `1:02:03` once past an hour — a stopwatch, not a duration.
    static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let (hours, minutes, seconds) = (total / 3_600, (total % 3_600) / 60, total % 60)
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%d:%02d", minutes, seconds)
    }

    /// `1h 23m` — for summaries, where seconds are noise.
    static func compact(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let (hours, minutes) = (total / 3_600, (total % 3_600) / 60)
        if hours > 0 { return "\(hours)h \(minutes)m" }
        if minutes > 0 { return "\(minutes)m" }
        return "\(total)s"
    }
}

/// RPE renders as `@8` or `@8.5` — half steps, no trailing zero.
enum RPEFormatting {
    static func text(_ rpe: Double) -> String {
        rpe == rpe.rounded() ? String(format: "%.0f", rpe) : String(format: "%.1f", rpe)
    }

    static func badge(_ rpe: Double) -> String { "@\(text(rpe))" }

    /// The scale offered in the picker: 6 to 10 in half steps.
    static let scale: [Double] = stride(from: 6.0, through: 10.0, by: 0.5).map { $0 }

    static func caption(for rpe: Double) -> String {
        switch rpe {
        case 10: "Maximal — nothing left"
        case 9.5: "No more reps, maybe more weight"
        case 9: "1 rep left"
        case 8.5: "1–2 reps left"
        case 8: "2 reps left"
        case 7.5: "2–3 reps left"
        case 7: "3 reps left"
        case 6.5: "3–4 reps left"
        default: "4+ reps left"
        }
    }
}

// MARK: - Supersets

/// Groups an exercise with one or more others into a superset.
struct SupersetPickerSheet: View {
    let anchorName: String
    let candidates: [WorkoutExercise]
    let onCommit: ([PersistentIdentifier]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<PersistentIdentifier> = []

    var body: some View {
        NavigationStack {
            Group {
                if candidates.isEmpty {
                    EmptyStateView(
                        title: "Nothing to Pair With",
                        systemImage: "rectangle.on.rectangle",
                        message: "Add another exercise to the workout first."
                    )
                } else {
                    List(candidates, id: \.persistentModelID) { exercise in
                        Button {
                            toggle(exercise.persistentModelID)
                        } label: {
                            HStack {
                                Text(exercise.exercise?.name ?? exercise.exerciseID)
                                    .foregroundStyle(Tokens.Colors.primaryText)
                                Spacer()
                                Image(systemName: selection.contains(exercise.persistentModelID)
                                    ? "checkmark.circle.fill"
                                    : "circle")
                                    .foregroundStyle(selection.contains(exercise.persistentModelID)
                                        ? Tokens.Colors.accent
                                        : Color.secondary.opacity(0.5))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("Superset")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Group") {
                        onCommit(Array(selection))
                        dismiss()
                    }
                    .disabled(selection.isEmpty)
                    .fontWeight(.semibold)
                }
            }
            .safeAreaInset(edge: .top) {
                Text("Pair \(anchorName) with:")
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(Tokens.Colors.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Tokens.Spacing.lg)
                    .padding(.vertical, Tokens.Spacing.sm)
            }
        }
    }

    private func toggle(_ id: PersistentIdentifier) {
        if selection.contains(id) {
            selection.remove(id)
        } else {
            selection.insert(id)
        }
    }
}

// MARK: - Reordering

/// Drag-to-reorder over the workout's exercises.
struct ReorderExercisesSheet: View {
    let exercises: [WorkoutExercise]
    let onMove: (IndexSet, Int) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(exercises, id: \.persistentModelID) { exercise in
                    HStack {
                        Text(exercise.exercise?.name ?? exercise.exerciseID)
                        Spacer()
                        Text("\(exercise.orderedSets.count) sets")
                            .font(Tokens.TypeStyle.caption)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    }
                }
                .onMove(perform: onMove)
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Reorder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - RPE

/// Rate of perceived exertion for one set.
struct RPEPickerSheet: View {
    let currentRPE: Double?
    let onSelect: (Double?) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(RPEFormatting.scale.reversed(), id: \.self) { value in
                        Button {
                            onSelect(value)
                            dismiss()
                        } label: {
                            HStack {
                                Text(RPEFormatting.text(value))
                                    .font(Tokens.TypeStyle.numeric)
                                    .frame(width: 44, alignment: .leading)
                                Text(RPEFormatting.caption(for: value))
                                    .font(Tokens.TypeStyle.rowSubtitle)
                                    .foregroundStyle(Tokens.Colors.secondaryText)
                                Spacer()
                                if currentRPE == value {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Tokens.Colors.accent)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    Text("How hard the set felt, on the reps-in-reserve scale.")
                }

                if currentRPE != nil {
                    Section {
                        Button("Clear RPE", role: .destructive) {
                            onSelect(nil)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("RPE")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Finish

/// Confirmation before a workout becomes history.
///
/// Two summaries come in from `WorkoutSession.summary(for:completingUnfinished:)`
/// — one for each unfinished-sets policy — so flipping the local toggle below
/// swaps between them instantly, with no store access from inside the sheet.
struct FinishWorkoutSheet: View {
    /// What finishing records if unfinished sets are discarded (the default).
    let discardSummary: WorkoutSummary
    /// What finishing records if unfinished sets are marked complete instead.
    let completingSummary: WorkoutSummary
    let unit: MassUnit
    let uncompletedSetCount: Int
    let onFinish: (_ completingUnfinished: Bool) -> Void
    let onCancelWorkout: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var completeUnfinished = false

    private var summary: WorkoutSummary { completeUnfinished ? completingSummary : discardSummary }

    /// Nothing already ticked off, and the toggle isn't rescuing anything —
    /// finishing right now would write an empty history entry.
    private var wouldSaveNothing: Bool { discardSummary.completedSetCount == 0 && !completeUnfinished }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row("Duration", ElapsedFormatting.compact(summary.duration), "clock")
                    row(
                        "Volume",
                        WeightFormatting.string(fromKilograms: summary.totalVolumeKg, in: unit, includeUnit: true),
                        "scalemass"
                    )
                    row("Sets", "\(summary.completedSetCount)", "checkmark.circle")
                    row("Exercises", "\(summary.exerciseCount)", "dumbbell")
                } header: {
                    Text(summary.name)
                }

                if uncompletedSetCount > 0 || wouldSaveNothing {
                    Section {
                        if uncompletedSetCount > 0 {
                            unfinishedOptionRow(title: "Discard them", isSelected: !completeUnfinished) {
                                completeUnfinished = false
                            }
                            unfinishedOptionRow(title: "Mark them complete", isSelected: completeUnfinished) {
                                completeUnfinished = true
                            }
                        }
                    } header: {
                        if uncompletedSetCount > 0 {
                            Text(questionHeader)
                        }
                    } footer: {
                        Text(footerText)
                            .foregroundStyle(wouldSaveNothing ? Tokens.Colors.warmup : Tokens.Colors.secondaryText)
                    }
                }
            }
            // Pinned outside the List so it is visible at every detent — as a
            // list row it sat below the fold at `.medium` and forced a drag
            // up before the workout could be finished.
            .safeAreaInset(edge: .bottom) {
                Button(role: wouldSaveNothing ? .destructive : nil) {
                    if wouldSaveNothing {
                        onCancelWorkout()
                    } else {
                        onFinish(completeUnfinished)
                    }
                } label: {
                    Text(wouldSaveNothing ? "Cancel Workout" : "Finish Workout")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, Tokens.Spacing.lg)
                .padding(.bottom, Tokens.Spacing.sm)
            }
            .navigationTitle("Finish")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        // Full height from the moment it opens — everything the user needs to
        // decide (numbers, the unfinished-sets question, the action) should be
        // on screen at once, with no half-height stop to drag past first.
        .presentationDetents([.large])
    }

    /// "What should we do with the 1 unfinished set?" / "...the 3 unfinished sets?"
    private var questionHeader: String {
        "What should we do with the \(uncompletedSetCount) unfinished "
            + (uncompletedSetCount == 1 ? "set" : "sets") + "?"
    }

    private var footerText: String {
        let unfinishedPart: String? = uncompletedSetCount > 0
            ? (completeUnfinished
                ? "They'll be saved as completed at finish time."
                : "Discarded sets won't count toward volume or history.")
            : nil
        let emptyPart = wouldSaveNothing ? "No completed sets — nothing will be saved." : nil
        return [unfinishedPart, emptyPart].compactMap { $0 }.joined(separator: " ")
    }

    private func unfinishedOptionRow(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .foregroundStyle(Tokens.Colors.primaryText)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Tokens.Colors.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func row(_ title: String, _ value: String, _ symbol: String) -> some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            Text(value)
                .font(Tokens.TypeStyle.numeric)
                .foregroundStyle(Tokens.Colors.secondaryText)
        }
    }
}
