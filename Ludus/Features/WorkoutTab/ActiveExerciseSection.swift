import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Everything the set rows can ask the active workout to do.
struct SetActions {
    var focus: (WorkoutSet, NumericFieldKind) -> Void
    var toggleComplete: (WorkoutSet) -> Void
    var delete: (WorkoutSet) -> Void
    var changeType: (WorkoutSet, SetType) -> Void
    var copyPrevious: (WorkoutSet, PreviousSetRecord) -> Void
    var editRPE: (WorkoutSet) -> Void
}

/// Everything the exercise header can ask the active workout to do.
struct ExerciseActions {
    var addSet: (WorkoutExercise) -> Void
    var remove: (WorkoutExercise) -> Void
    var replace: (WorkoutExercise) -> Void
    var makeSuperset: (WorkoutExercise) -> Void
    var ungroup: (WorkoutExercise) -> Void
    var reorder: () -> Void
    var openDetail: (WorkoutExercise) -> Void
}

/// A superset's identity in the UI: "Superset A" plus the colour every member
/// is tinted with.
struct SupersetTag: Equatable {
    var label: String
    var color: Color

    /// Colours cycle; the label follows the workout's group order, so the first
    /// superset in the list is always A.
    static func make(groupIndex: Int) -> SupersetTag {
        let palette: [Color] = [.blue, .purple, .pink, .teal, .indigo, .brown]
        let letter = String(UnicodeScalar(UInt8(65 + groupIndex % 26)))
        return SupersetTag(
            label: "Superset \(letter)",
            color: palette[groupIndex % palette.count]
        )
    }
}

/// One exercise's card in the active workout: header, notes, set grid.
struct ActiveExerciseSection: View {
    @Bindable var exercise: WorkoutExercise
    let previous: PreviousPerformance?
    let unit: MassUnit
    let supersetTag: SupersetTag?
    let focus: SetFieldFocus?
    let isInSuperset: Bool
    let setActions: SetActions
    let exerciseActions: ExerciseActions

    private var sets: [WorkoutSet] { exercise.orderedSets }

    private var exerciseName: String {
        exercise.exercise?.name ?? exercise.exerciseID
    }

    /// Notes stay hidden until the exercise has one or the user asks via the
    /// ⋯ menu — an always-visible empty field on every card is noise.
    @State private var showNotesField = false
    @FocusState private var notesFocused: Bool

    private var notesVisible: Bool {
        showNotesField || !(exercise.notes ?? "").isEmpty
    }

    var body: some View {
        Section {
            header
            if notesVisible {
                notesField
            }
            columnHeader
            ForEach(Array(sets.enumerated()), id: \.element.persistentModelID) { index, set in
                SetRow(
                    set: set,
                    index: index,
                    displayNumber: displayNumber(for: index),
                    previous: previous?.matchingSet(at: index),
                    unit: unit,
                    focus: focus,
                    actions: setActions
                )
            }
            addSetButton
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: Tokens.Spacing.md) {
            Button {
                exerciseActions.openDetail(exercise)
            } label: {
                HStack(spacing: Tokens.Spacing.md) {
                    ExerciseThumbnail(
                        url: exercise.exercise.flatMap {
                            ExerciseMedia.thumbnailURL(for: $0, in: .main)
                        },
                        size: 36,
                        isAnimating: false
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exerciseName)
                            .font(Tokens.TypeStyle.sectionTitle)
                            .foregroundStyle(supersetTag?.color ?? Tokens.Colors.accent)
                            .multilineTextAlignment(.leading)
                        if let supersetTag {
                            Text(supersetTag.label)
                                .font(Tokens.TypeStyle.badge)
                                .foregroundStyle(supersetTag.color)
                                .padding(.horizontal, Tokens.Spacing.sm)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule().fill(supersetTag.color.opacity(0.16))
                                )
                        }
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)

            Menu {
                Button("Add Set", systemImage: "plus") { exerciseActions.addSet(exercise) }
                if !notesVisible {
                    Button("Add Note", systemImage: "note.text") {
                        showNotesField = true
                        notesFocused = true
                    }
                }
                Button("Replace Exercise", systemImage: "arrow.triangle.2.circlepath") {
                    exerciseActions.replace(exercise)
                }
                Button("Reorder Exercises", systemImage: "arrow.up.arrow.down") {
                    exerciseActions.reorder()
                }
                if isInSuperset {
                    Button("Remove from Superset", systemImage: "rectangle.on.rectangle.slash") {
                        exerciseActions.ungroup(exercise)
                    }
                } else {
                    Button("Add to Superset", systemImage: "rectangle.on.rectangle") {
                        exerciseActions.makeSuperset(exercise)
                    }
                }
                Divider()
                Button("Remove Exercise", systemImage: "trash", role: .destructive) {
                    exerciseActions.remove(exercise)
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.semibold))
                    .frame(width: Tokens.Size.minimumTapTarget, height: 32)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("\(exerciseName) options")
        }
    }

    private var notesField: some View {
        TextField(
            "Add note",
            text: Binding(
                get: { exercise.notes ?? "" },
                set: { exercise.notes = $0.isEmpty ? nil : $0 }
            ),
            axis: .vertical
        )
        .font(Tokens.TypeStyle.rowSubtitle)
        .lineLimit(1...4)
        .focused($notesFocused)
        .accessibilityLabel("Note for \(exerciseName)")
    }

    // MARK: - Sets

    private var columnHeader: some View {
        HStack(spacing: SetRowMetrics.spacing) {
            Text("SET")
                .frame(width: SetRowMetrics.badge)
            Text("PREVIOUS")
                .frame(maxWidth: .infinity)
            Text(unit.shortName.uppercased())
                .frame(width: SetRowMetrics.weight)
            Text("REPS")
                .frame(width: SetRowMetrics.reps)
            Color.clear
                .frame(width: SetRowMetrics.check, height: 1)
        }
        .font(Tokens.TypeStyle.badge)
        .foregroundStyle(Tokens.Colors.secondaryText)
        .listRowInsets(SetRowMetrics.insets)
        .accessibilityHidden(true)
    }

    private var addSetButton: some View {
        Button {
            exerciseActions.addSet(exercise)
        } label: {
            Label("Add Set", systemImage: "plus")
                .font(Tokens.TypeStyle.rowSubtitle)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Tokens.Colors.accent)
    }

    /// Warm-ups carry a W instead of a number, so working sets stay numbered
    /// 1, 2, 3 no matter how many warm-ups sit above them.
    private func displayNumber(for index: Int) -> Int {
        sets.prefix(index + 1).count { $0.setType != .warmup }
    }
}

/// Shared column widths, so the header and every row line up.
enum SetRowMetrics {
    static let badge: CGFloat = 34
    static let weight: CGFloat = 74
    static let reps: CGFloat = 58
    static let check: CGFloat = 34
    static let spacing: CGFloat = 8
    static let insets = EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 12)
}

/// One logged set: number, what you did last time, weight, reps, done.
struct SetRow: View {
    let set: WorkoutSet
    let index: Int
    let displayNumber: Int
    let previous: PreviousSetRecord?
    let unit: MassUnit
    let focus: SetFieldFocus?
    let actions: SetActions

    var body: some View {
        HStack(spacing: SetRowMetrics.spacing) {
            setTypeMenu
            previousColumn
            field(.weight)
            field(.reps)
            completeButton
        }
        .listRowInsets(SetRowMetrics.insets)
        .listRowBackground(set.isCompleted ? Tokens.Colors.success.opacity(0.16) : nil)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                actions.delete(set)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .swipeActions(edge: .leading) {
            Button {
                actions.editRPE(set)
            } label: {
                Label("RPE", systemImage: "gauge.with.dots.needle.50percent")
            }
            .tint(.indigo)
        }
    }

    // MARK: - Set number / type

    private var setTypeMenu: some View {
        Menu {
            Picker("Set Type", selection: setTypeBinding) {
                ForEach(SetType.allCases, id: \.self) { type in
                    Text(type.displayName).tag(type)
                }
            }
            Divider()
            Button("Set RPE…", systemImage: "gauge.with.dots.needle.50percent") {
                actions.editRPE(set)
            }
        } label: {
            SetTypeBadge(setType: set.setType, setNumber: displayNumber)
                .frame(width: SetRowMetrics.badge, height: 32)
                .contentShape(Rectangle())
        }
    }

    private var setTypeBinding: Binding<SetType> {
        Binding(get: { set.setType }, set: { actions.changeType(set, $0) })
    }

    // MARK: - Previous

    @ViewBuilder
    private var previousColumn: some View {
        if let previous {
            Button {
                actions.copyPrevious(set, previous)
            } label: {
                HStack(spacing: Tokens.Spacing.xs) {
                    Text(previous.displayText(in: unit))
                        .font(Tokens.TypeStyle.rowSubtitle)
                        .monospacedDigit()
                        .foregroundStyle(Tokens.Colors.secondaryText)
                        .lineLimit(1)
                    if let rpe = set.rpe {
                        Text(RPEFormatting.badge(rpe))
                            .font(Tokens.TypeStyle.badge)
                            .foregroundStyle(.indigo)
                    }
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous: \(previous.displayText(in: unit)). Tap to copy.")
        } else {
            HStack(spacing: Tokens.Spacing.xs) {
                Text("—")
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(.tertiary)
                if let rpe = set.rpe {
                    Text(RPEFormatting.badge(rpe))
                        .font(Tokens.TypeStyle.badge)
                        .foregroundStyle(.indigo)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Fields

    private func field(_ kind: NumericFieldKind) -> some View {
        let state = fieldState(kind)
        return Button {
            actions.focus(set, kind)
        } label: {
            Text(state.text)
                .font(Tokens.TypeStyle.numeric)
                .foregroundStyle(state.isPlaceholder ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background {
                    RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
                        .fill(state.isFocused
                            ? Tokens.Colors.accent.opacity(0.18)
                            : Color(uiColor: .tertiarySystemFill))
                }
                .overlay {
                    if state.isFocused {
                        RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
                            .strokeBorder(Tokens.Colors.accent, lineWidth: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .frame(width: kind == .weight ? SetRowMetrics.weight : SetRowMetrics.reps)
        .accessibilityLabel("\(kind.title), set \(displayNumber)")
        .accessibilityValue(state.isPlaceholder ? "empty" : state.text)
    }

    private struct FieldState {
        var text: String
        var isPlaceholder: Bool
        var isFocused: Bool
    }

    /// A field shows, in order of preference: what is being typed into it, what
    /// it holds, or — greyed — what the same set held last time.
    private func fieldState(_ kind: NumericFieldKind) -> FieldState {
        let isFocused = focus?.setID == set.persistentModelID && focus?.field == kind
        if isFocused, let typed = focus?.text, !typed.isEmpty {
            return FieldState(text: typed, isPlaceholder: false, isFocused: true)
        }

        let stored: String? = switch kind {
        case .weight:
            set.weightKg > 0 ? WeightFormatting.string(fromKilograms: set.weightKg, in: unit) : nil
        case .reps:
            set.reps > 0 ? "\(set.reps)" : nil
        }
        if let stored {
            return FieldState(text: stored, isPlaceholder: false, isFocused: isFocused)
        }

        let hint: String = switch kind {
        case .weight:
            previous.map { WeightFormatting.string(fromKilograms: $0.weightKg, in: unit) } ?? "0"
        case .reps:
            previous.map { "\($0.reps)" } ?? "0"
        }
        return FieldState(text: hint, isPlaceholder: true, isFocused: isFocused)
    }

    // MARK: - Completion

    private var completeButton: some View {
        Button {
            actions.toggleComplete(set)
        } label: {
            Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "checkmark.circle")
                .font(.title2)
                .foregroundStyle(set.isCompleted ? Tokens.Colors.success : Color.secondary.opacity(0.5))
                .frame(width: SetRowMetrics.check, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(set.isCompleted ? "Completed set \(displayNumber)" : "Complete set \(displayNumber)")
    }
}
