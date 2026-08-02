import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Which number the custom keypad is pointed at, and what has been typed into
/// it so far.
///
/// The typed text is kept apart from the model value because a half-typed
/// number ("13", on the way to "135") is not a weight yet, and because an empty
/// buffer must still show last session's number as a placeholder.
struct SetFieldFocus: Equatable {
    var setID: PersistentIdentifier
    var field: NumericFieldKind
    var text: String
}

/// The logging screen: the app's flagship, and the screen a user spends their
/// whole workout in.
struct ActiveWorkoutView: View {
    @Bindable var workout: Workout

    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    private let session = WorkoutSession.shared

    @State private var focus: SetFieldFocus?
    @State private var previous: [String: PreviousPerformance] = [:]
    @State private var scrollTarget: PersistentIdentifier?

    @State private var addingExercises = false
    @State private var replacing: WorkoutExercise?
    @State private var detailExercise: Exercise?
    @State private var supersetAnchor: WorkoutExercise?
    @State private var reordering = false
    @State private var rpeTarget: WorkoutSet?
    @State private var finishing = false
    @State private var confirmingDiscard = false
    @State private var renaming = false
    @State private var draftName = ""

    private var unit: MassUnit { settings.displayUnit }

    /// Deleted models can linger in a relationship array for a frame; filtering
    /// them keeps `ForEach` from rendering a tombstone.
    private var exercises: [WorkoutExercise] {
        workout.orderedExercises.filter { !$0.isDeleted }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    if exercises.isEmpty {
                        emptySection
                    }
                    ForEach(exercises, id: \.persistentModelID) { exercise in
                        ActiveExerciseSection(
                            exercise: exercise,
                            previous: previous[exercise.exerciseID],
                            unit: unit,
                            supersetTag: supersetTag(for: exercise),
                            focus: focus,
                            isInSuperset: exercise.supersetGroup != nil,
                            setActions: setActions,
                            exerciseActions: exerciseActions
                        )
                    }
                    footerSection
                }
                .listStyle(.insetGrouped)
                .onChange(of: scrollTarget) { _, target in
                    guard let target else { return }
                    withAnimation(.easeOut(duration: 0.25)) {
                        proxy.scrollTo(target, anchor: .center)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .safeAreaInset(edge: .bottom, spacing: 0) { keypadInset }
            .animation(.snappy(duration: 0.2), value: focus?.setID)
            .animation(.snappy(duration: 0.2), value: focus?.field)
            .navigationDestination(item: $detailExercise) { exercise in
                ExerciseDetailView(exercise: exercise)
            }
        }
        .task { refreshPrevious() }
        .onChange(of: exercises.map(\.exerciseID)) { _, _ in refreshPrevious() }
        .alert("Workout Name", isPresented: $renaming) {
            TextField("Name", text: $draftName)
            Button("Save") {
                let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
                workout.name = trimmed.isEmpty ? WorkoutSession.defaultName(for: workout.startedAt) : trimmed
                save()
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            "Discard this workout? Everything logged will be lost.",
            isPresented: $confirmingDiscard,
            titleVisibility: .visible
        ) {
            Button("Discard Workout", role: .destructive) {
                focus = nil
                session.discard(in: context)
            }
            Button("Keep Logging", role: .cancel) {}
        }
        .sheet(isPresented: $addingExercises) {
            ExercisePickerView(allowsMultiSelect: true) { picked in
                add(picked)
            }
        }
        .sheet(item: $replacing) { target in
            ExercisePickerView(allowsMultiSelect: false) { picked in
                if let replacement = picked.first { replace(target, with: replacement) }
            }
        }
        .sheet(item: $supersetAnchor) { anchor in
            SupersetPickerSheet(
                anchorName: anchor.exercise?.name ?? anchor.exerciseID,
                candidates: exercises.filter { $0.persistentModelID != anchor.persistentModelID }
            ) { chosen in
                group(anchor, with: chosen)
            }
        }
        .sheet(isPresented: $reordering) {
            ReorderExercisesSheet(exercises: exercises, onMove: move)
        }
        .sheet(item: $rpeTarget) { target in
            RPEPickerSheet(currentRPE: target.rpe) { value in
                target.rpe = value
                save()
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $finishing) {
            FinishWorkoutSheet(
                discardSummary: session.summary(for: workout),
                completingSummary: session.summary(for: workout, completingUnfinished: true),
                unit: unit,
                uncompletedSetCount: uncompletedSetCount,
                onFinish: { completingUnfinished in
                    finishing = false
                    focus = nil
                    session.finish(in: context, completingUnfinished: completingUnfinished)
                },
                onCancelWorkout: {
                    finishing = false
                    confirmingDiscard = true
                }
            )
        }
        .restTimerPresentation()
    }

    // MARK: - Chrome

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                focus = nil
                save()
                session.minimize()
            } label: {
                Image(systemName: "chevron.down")
            }
            .accessibilityLabel("Minimize workout")
        }

        ToolbarItem(placement: .principal) {
            Button {
                draftName = workout.name
                renaming = true
            } label: {
                VStack(spacing: 0) {
                    Text(workout.name)
                        .font(Tokens.TypeStyle.sectionTitle)
                        .foregroundStyle(Tokens.Colors.primaryText)
                        .lineLimit(1)
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        Text(ElapsedFormatting.clock(workout.duration(now: timeline.date)))
                            .font(Tokens.TypeStyle.caption)
                            .monospacedDigit()
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Workout name, \(workout.name). Tap to rename.")
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button("Finish") {
                focus = nil
                save()
                finishing = true
            }
            .fontWeight(.semibold)
        }
    }

    private var emptySection: some View {
        Section {
            EmptyStateView(
                title: "No Exercises",
                systemImage: "dumbbell",
                message: "Add an exercise to start logging sets.",
                actionTitle: "Add Exercises",
                action: { addingExercises = true }
            )
            .frame(maxWidth: .infinity)
            .padding(.vertical, Tokens.Spacing.xl)
        }
        .listRowBackground(Color.clear)
    }

    private var footerSection: some View {
        Section {
            Button {
                addingExercises = true
            } label: {
                Label("Add Exercises", systemImage: "plus.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Tokens.Colors.accent)

            Button(role: .destructive) {
                confirmingDiscard = true
            } label: {
                Label("Discard Workout", systemImage: "trash")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Tokens.Colors.destructive)
        }
    }

    // MARK: - Keypad

    @ViewBuilder
    private var keypadInset: some View {
        if let focus, let set = resolveSet(focus.setID), let exercise = set.workoutExercise {
            NumericKeypad(
                context: keypadContext(for: set, exercise: exercise, focus: focus),
                onDigit: append,
                onDecimal: appendDecimal,
                onBackspace: backspace,
                onStep: step,
                onNext: advance,
                onDismiss: { dismissKeypad() }
            )
        }
    }

    private func keypadContext(
        for set: WorkoutSet,
        exercise: WorkoutExercise,
        focus: SetFieldFocus
    ) -> KeypadContext {
        KeypadContext(
            exerciseName: exercise.exercise?.name ?? exercise.exerciseID,
            setNumber: (exercise.orderedSets.firstIndex { $0.persistentModelID == set.persistentModelID } ?? 0) + 1,
            field: focus.field,
            unit: unit,
            plateText: PlateMathText.usesBarbell(equipment: exercise.exercise?.equipment)
                ? PlateMathText.summary(
                    targetKg: set.weightKg,
                    inventory: settings.selectedInventory,
                    unit: unit
                )
                : nil,
            hasNextField: focus.field == .weight || WorkoutSequencing.setAfter(set, in: workout) != nil
        )
    }

    private func append(_ digit: Int) {
        guard var focus else { return }
        var text = focus.text == "0" ? "" : focus.text
        guard text.count < focus.field.maximumDigits else { return }
        text.append(String(digit))
        focus.text = text
        self.focus = focus
        commit(focus)
    }

    private func appendDecimal() {
        guard var focus, focus.field.allowsDecimal, !focus.text.contains(".") else { return }
        focus.text = focus.text.isEmpty ? "0." : focus.text + "."
        self.focus = focus
        commit(focus)
    }

    private func backspace() {
        guard var focus, !focus.text.isEmpty else { return }
        focus.text.removeLast()
        self.focus = focus
        commit(focus)
    }

    /// Steppers work on the value, not the text: `+5` from an empty field starts
    /// from what the field shows, which is last session's number.
    private func step(_ delta: Double) {
        guard var focus, let set = resolveSet(focus.setID) else { return }
        let current = currentValue(of: set, field: focus.field, typed: focus.text)
        let next = max(0, current + delta)
        focus.text = switch focus.field {
        case .weight: WeightFormatting.string(displayValue: next, in: unit)
        case .reps: "\(Int(next.rounded()))"
        }
        self.focus = focus
        commit(focus)
    }

    /// Weight → reps → the next set's weight, following superset rotation.
    private func advance() {
        guard let focus, let set = resolveSet(focus.setID) else { return }
        if focus.field == .weight {
            beginEditing(set, field: .reps)
        } else if let next = WorkoutSequencing.setAfter(set, in: workout) {
            beginEditing(next, field: .weight)
        } else {
            dismissKeypad()
        }
    }

    private func dismissKeypad() {
        focus = nil
        save()
    }

    private func beginEditing(_ set: WorkoutSet, field: NumericFieldKind) {
        let text: String = switch field {
        case .weight:
            set.weightKg > 0 ? WeightFormatting.string(fromKilograms: set.weightKg, in: unit) : ""
        case .reps:
            set.reps > 0 ? "\(set.reps)" : ""
        }
        focus = SetFieldFocus(setID: set.persistentModelID, field: field, text: text)
        scrollTarget = set.persistentModelID
    }

    /// Writes the typed text back into the model. Called on every key so the row
    /// and the plate maths track what is being typed.
    private func commit(_ focus: SetFieldFocus) {
        guard let set = resolveSet(focus.setID) else { return }
        switch focus.field {
        case .weight:
            let value = WeightFormatting.displayValue(fromInput: focus.text) ?? 0
            set.weightKg = unit.toKilograms(value)
        case .reps:
            set.reps = min(999, max(0, Int(focus.text) ?? 0))
        }
    }

    /// The number a field currently stands for: what is typed, else what is
    /// stored, else the greyed-out previous value the user is looking at.
    private func currentValue(of set: WorkoutSet, field: NumericFieldKind, typed: String) -> Double {
        if !typed.isEmpty {
            switch field {
            case .weight: return WeightFormatting.displayValue(fromInput: typed) ?? 0
            case .reps: return Double(Int(typed) ?? 0)
            }
        }
        let hint = previousRecord(for: set)
        switch field {
        case .weight:
            let kg = set.weightKg > 0 ? set.weightKg : (hint?.weightKg ?? 0)
            return unit.fromKilograms(kg)
        case .reps:
            return Double(set.reps > 0 ? set.reps : (hint?.reps ?? 0))
        }
    }

    // MARK: - Actions

    private var setActions: SetActions {
        SetActions(
            focus: { set, field in beginEditing(set, field: field) },
            toggleComplete: toggleComplete,
            delete: deleteSet,
            changeType: { set, type in
                set.setType = type
                save()
            },
            copyPrevious: { set, record in
                set.weightKg = record.weightKg
                set.reps = record.reps
                if focus?.setID == set.persistentModelID, let field = focus?.field {
                    beginEditing(set, field: field)
                }
                save()
            },
            editRPE: { set in
                focus = nil
                rpeTarget = set
            }
        )
    }

    private var exerciseActions: ExerciseActions {
        ExerciseActions(
            addSet: addSet,
            remove: remove,
            replace: { replacing = $0 },
            makeSuperset: { supersetAnchor = $0 },
            ungroup: { exercise in
                exercise.supersetGroup = nil
                WorkoutSequencing.pruneEmptySupersetGroups(in: workout)
                save()
            },
            reorder: { reordering = true },
            openDetail: { workoutExercise in
                detailExercise = workoutExercise.exercise
            }
        )
    }

    private func toggleComplete(_ set: WorkoutSet) {
        if set.isCompleted {
            set.isCompleted = false
            set.completedAt = nil
            save()
            return
        }

        // Ticking a blank set off means "same as last time" — the greyed
        // placeholder the user is looking at becomes the logged value.
        if let hint = previousRecord(for: set) {
            if set.weightKg == 0 { set.weightKg = hint.weightKg }
            if set.reps == 0 { set.reps = hint.reps }
        }
        set.isCompleted = true
        set.completedAt = .now
        save()

        let exercise = set.workoutExercise
        let name = exercise?.exercise?.name ?? exercise?.exerciseID ?? ""
        let rest = settings.restSeconds(
            exerciseOverride: exercise?.restSeconds ?? exercise?.exercise?.defaultRestSeconds
        )
        // INTEGRATION: RestTimer — no-op until the Rest Timer workstream
        // installs its handler.
        RestTimerHook.setCompleted(restSeconds: rest, exerciseName: name)

        let next = WorkoutSequencing.setAfter(set, in: workout)
        if focus != nil, let next {
            beginEditing(next, field: .weight)
        } else {
            scrollTarget = next?.persistentModelID ?? set.persistentModelID
        }
    }

    private func deleteSet(_ set: WorkoutSet) {
        guard let exercise = set.workoutExercise else { return }
        if focus?.setID == set.persistentModelID { focus = nil }
        let survivors = exercise.orderedSets.filter { $0.persistentModelID != set.persistentModelID }
        context.delete(set)
        WorkoutSequencing.renumber(survivors)
        save()
    }

    private func addSet(_ exercise: WorkoutExercise) {
        let existing = exercise.orderedSets
        let template = existing.last
        let new = WorkoutSet(
            order: existing.count,
            // Starting point, not a logged value: the user still has to tick it.
            weightKg: template?.weightKg ?? 0,
            reps: template?.reps ?? 0,
            type: .normal
        )
        context.insert(new)
        new.workoutExercise = exercise
        save()
        scrollTarget = new.persistentModelID
    }

    private func remove(_ exercise: WorkoutExercise) {
        if let focusedSet = focus?.setID,
           exercise.orderedSets.contains(where: { $0.persistentModelID == focusedSet }) {
            focus = nil
        }
        let survivors = exercises.filter { $0.persistentModelID != exercise.persistentModelID }
        context.delete(exercise)
        WorkoutSequencing.renumber(survivors)
        WorkoutSequencing.pruneEmptySupersetGroups(in: workout)
        save()
    }

    private func replace(_ target: WorkoutExercise, with replacement: Exercise) {
        target.exerciseID = replacement.id
        target.exercise = replacement
        save()
        refreshPrevious()
    }

    private func add(_ picked: [Exercise]) {
        var order = exercises.count
        for exercise in picked {
            let workoutExercise = WorkoutExercise(
                order: order,
                exerciseID: exercise.id,
                exercise: exercise,
                restSeconds: exercise.defaultRestSeconds
            )
            context.insert(workoutExercise)
            workoutExercise.workout = workout

            // Open with as many blank sets as the user did last time, so the
            // previous column is useful from the first tap.
            let history = try? PreviousPerformanceLookup.mostRecent(
                exerciseID: exercise.id,
                excludingWorkoutWith: workout.persistentModelID,
                in: context
            )
            let setCount = min(max(history?.sets.count ?? 1, 1), 8)
            for index in 0..<setCount {
                let set = WorkoutSet(order: index)
                context.insert(set)
                set.workoutExercise = workoutExercise
            }
            order += 1
        }
        save()
        refreshPrevious()
    }

    private func group(_ anchor: WorkoutExercise, with chosen: [PersistentIdentifier]) {
        guard !chosen.isEmpty else { return }
        let group = anchor.supersetGroup ?? WorkoutSequencing.nextSupersetGroup(in: workout)
        anchor.supersetGroup = group
        for exercise in exercises where chosen.contains(exercise.persistentModelID) {
            exercise.supersetGroup = group
        }
        WorkoutSequencing.pruneEmptySupersetGroups(in: workout)
        save()
    }

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = exercises
        ordered.move(fromOffsets: source, toOffset: destination)
        WorkoutSequencing.renumber(ordered)
        save()
    }

    // MARK: - Support

    private func supersetTag(for exercise: WorkoutExercise) -> SupersetTag? {
        guard let group = exercise.supersetGroup,
              let index = WorkoutSequencing.supersetGroupOrder(in: workout).firstIndex(of: group)
        else { return nil }
        return SupersetTag.make(groupIndex: index)
    }

    private func resolveSet(_ id: PersistentIdentifier) -> WorkoutSet? {
        exercises.lazy.flatMap(\.orderedSets).first { $0.persistentModelID == id }
    }

    /// What this set's position produced last time the exercise was trained.
    private func previousRecord(for set: WorkoutSet) -> PreviousSetRecord? {
        guard let exercise = set.workoutExercise,
              let history = previous[exercise.exerciseID],
              let index = exercise.orderedSets.firstIndex(where: {
                  $0.persistentModelID == set.persistentModelID
              })
        else { return nil }
        return history.matchingSet(at: index)
    }

    private var uncompletedSetCount: Int {
        exercises.reduce(0) { total, exercise in
            total + exercise.orderedSets.count(where: { !$0.isCompleted })
        }
    }

    private func refreshPrevious() {
        previous = (try? PreviousPerformanceLookup.mostRecent(
            exerciseIDs: exercises.map(\.exerciseID),
            excludingWorkoutWith: workout.persistentModelID,
            in: context
        )) ?? [:]
    }

    private func save() {
        do {
            try context.save()
        } catch {
            // Nothing actionable mid-workout: the context keeps the change in
            // memory and the next save retries it.
            print("[Ludus] Could not save the active workout: \(error)")
        }
    }
}
