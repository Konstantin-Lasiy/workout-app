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

// MARK: - Exercise picker

/// Picks exercises out of the library.
///
/// INTEGRATION: replace with ExercisePickerView — the Exercise Library
/// workstream owns the real picker (muscle/equipment filters, recents,
/// create-custom). This is a deliberately plain stand-in over the same seeded
/// `Exercise` rows; swap the body and keep `onCommit`, which takes the chosen
/// exercises in tap order.
struct ExercisePickerSheet: View {
    enum Mode: Equatable {
        /// Multi-select, adds new exercises to the workout.
        case add
        /// Single-select, swaps one exercise for another and keeps the sets.
        case replace(currentName: String)
    }

    let mode: Mode
    let onCommit: ([Exercise]) -> Void

    @Environment(\.dismiss) private var dismiss

    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: [SortDescriptor(\Exercise.name)])
    private var exercises: [Exercise]

    @State private var search = ""
    /// Exercise ids in the order they were tapped, so the workout gains them in
    /// the order the user picked.
    @State private var selection: [String] = []

    private var filtered: [Exercise] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return exercises }
        return exercises.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.target.localizedCaseInsensitiveContains(query)
                || $0.equipment.localizedCaseInsensitiveContains(query)
                || $0.bodyPart.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if exercises.isEmpty {
                    EmptyStateView(
                        title: "No Exercises",
                        systemImage: "list.bullet",
                        message: "The exercise library has not been seeded yet."
                    )
                } else if filtered.isEmpty {
                    EmptyStateView(
                        title: "No Matches",
                        systemImage: "magnifyingglass",
                        message: "Nothing in the library matches “\(search)”."
                    )
                } else {
                    list
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if mode == .add {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(selection.isEmpty ? "Add" : "Add (\(selection.count))") { commit() }
                            .disabled(selection.isEmpty)
                            .fontWeight(.semibold)
                    }
                }
            }
        }
    }

    private var title: String {
        switch mode {
        case .add: "Add Exercises"
        case .replace(let name): "Replace \(name)"
        }
    }

    private var list: some View {
        List(filtered, id: \.persistentModelID) { exercise in
            Button {
                tap(exercise)
            } label: {
                HStack(spacing: Tokens.Spacing.md) {
                    ExerciseThumbnail(
                        url: ExerciseMedia.thumbnailURL(for: exercise, in: .main),
                        size: Tokens.Size.thumbnail,
                        isAnimating: false
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name)
                            .font(Tokens.TypeStyle.rowTitle)
                            .foregroundStyle(Tokens.Colors.primaryText)
                        Text(subtitle(for: exercise))
                            .font(Tokens.TypeStyle.caption)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    }
                    Spacer(minLength: 0)
                    if let position = selection.firstIndex(of: exercise.id) {
                        Image(systemName: "\(position + 1).circle.fill")
                            .foregroundStyle(Tokens.Colors.accent)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .listStyle(.plain)
    }

    private func subtitle(for exercise: Exercise) -> String {
        [exercise.target, exercise.equipment]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
            .capitalized
    }

    private func tap(_ exercise: Exercise) {
        switch mode {
        case .replace:
            onCommit([exercise])
            dismiss()
        case .add:
            if let index = selection.firstIndex(of: exercise.id) {
                selection.remove(at: index)
            } else {
                selection.append(exercise.id)
            }
        }
    }

    private func commit() {
        let byID = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        onCommit(selection.compactMap { byID[$0] })
        dismiss()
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
struct FinishWorkoutSheet: View {
    let summary: WorkoutSummary
    let unit: MassUnit
    let uncompletedSetCount: Int
    let onFinish: () -> Void

    @Environment(\.dismiss) private var dismiss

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

                if uncompletedSetCount > 0 {
                    Section {
                        Label(
                            "\(uncompletedSetCount) unfinished \(uncompletedSetCount == 1 ? "set" : "sets") will be discarded.",
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(Tokens.TypeStyle.rowSubtitle)
                        .foregroundStyle(Tokens.Colors.warmup)
                    }
                }

                Section {
                    Button {
                        onFinish()
                    } label: {
                        Text("Finish Workout")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("Finish")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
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
