import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// About / History / Charts / PRs detail screen for one exercise.
///
/// Only About is fully built here. History, Charts and PRs are clean
/// `EmptyStateView` placeholders — see the `// INTEGRATION:` comments below
/// for what the History and Analytics workstreams are expected to fill in.
struct ExerciseDetailView: View {
    @Bindable var exercise: Exercise

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: DetailTab = .about
    @State private var showingEdit = false
    @State private var showingDeleteConfirmation = false
    @State private var vocabulary = ExerciseVocabulary.Values()

    enum DetailTab: String, CaseIterable, Identifiable {
        case about = "About"
        case history = "History"
        case charts = "Charts"
        case prs = "PRs"
        var id: String { rawValue }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Tokens.Spacing.lg) {
                GIFView(url: ExerciseMedia.gifURL(for: exercise, in: .main))
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .background(Tokens.Colors.placeholderFill)
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous))
                    .padding(.horizontal, Tokens.Spacing.lg)

                header
                    .padding(.horizontal, Tokens.Spacing.lg)

                Picker("Section", selection: $selectedTab) {
                    ForEach(DetailTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Tokens.Spacing.lg)

                content
                    .padding(.horizontal, Tokens.Spacing.lg)
            }
            .padding(.vertical, Tokens.Spacing.lg)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .sheet(isPresented: $showingEdit) {
            NewExerciseView(editing: exercise, vocabulary: vocabulary)
        }
        .task { vocabulary = ExerciseVocabulary.load(context: modelContext) }
        .confirmationDialog(
            deleteConfirmationTitle,
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button(deleteConfirmationActionTitle, role: .destructive) { performDelete() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            Text(exercise.name)
                .font(Tokens.TypeStyle.screenTitle)
            if exercise.isArchived {
                Label("Archived", systemImage: "archivebox")
                    .font(Tokens.TypeStyle.caption)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var content: some View {
        switch selectedTab {
        case .about:
            AboutSection(exercise: exercise)
        case .history:
            ExerciseHistorySection(exerciseID: exercise.id)
        case .charts:
            ExerciseChartsView(exerciseID: exercise.id, exerciseName: exercise.name, includesRecords: false)
        case .prs:
            PRSummaryView(exerciseID: exercise.id, showsHeader: false)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                if exercise.isCustom {
                    Button {
                        showingEdit = true
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                }
                Button {
                    toggleArchive()
                } label: {
                    Label(
                        exercise.isArchived ? "Unarchive" : "Archive",
                        systemImage: exercise.isArchived ? "tray.and.arrow.up" : "archivebox"
                    )
                }
                if exercise.isCustom {
                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }

    private func toggleArchive() {
        exercise.isArchived.toggle()
        try? modelContext.save()
    }

    /// History survives an exercise being deleted (workouts/templates keep
    /// `exerciseID` as the source of truth), but a hard delete here would
    /// still orphan the convenience `exercise` relationship, so exercises
    /// with any logged reference are archived instead.
    private var isReferenced: Bool {
        let id = exercise.id
        let workoutCount = (try? modelContext.fetchCount(
            FetchDescriptor<WorkoutExercise>(predicate: #Predicate { $0.exerciseID == id })
        )) ?? 0
        let templateCount = (try? modelContext.fetchCount(
            FetchDescriptor<TemplateExercise>(predicate: #Predicate { $0.exerciseID == id })
        )) ?? 0
        return workoutCount > 0 || templateCount > 0
    }

    private var deleteConfirmationTitle: String {
        isReferenced
            ? "This exercise has logged history, so it will be archived instead of deleted."
            : "Delete this exercise? This cannot be undone."
    }

    private var deleteConfirmationActionTitle: String {
        isReferenced ? "Archive Instead" : "Delete"
    }

    private func performDelete() {
        if isReferenced {
            exercise.isArchived = true
            try? modelContext.save()
        } else {
            modelContext.delete(exercise)
            try? modelContext.save()
            dismiss()
        }
    }
}

/// The "History" tab: every finished session that logged a completed set of
/// this exercise, newest first, each set shown as `135 lb × 8`.
///
/// Built from `WorkoutSet` directly rather than going through
/// `ProgressAggregator` — that pipeline answers "what is the trend", this tab
/// answers "what did I actually do that day", so the raw sets are the right
/// shape.
private struct ExerciseHistorySection: View {
    let exerciseID: String

    @Environment(AppSettings.self) private var settings
    @Query private var workoutExercises: [WorkoutExercise]

    init(exerciseID: String) {
        self.exerciseID = exerciseID
        let id = exerciseID
        _workoutExercises = Query(
            filter: #Predicate<WorkoutExercise> { $0.exerciseID == id },
            sort: \.order
        )
    }

    private struct Session: Identifiable {
        let id: PersistentIdentifier
        let date: Date
        let sets: [WorkoutSet]
    }

    /// One row per finished session that logged at least one completed set,
    /// most recent first.
    private var sessions: [Session] {
        workoutExercises
            .compactMap { exercise -> Session? in
                guard let workout = exercise.workout, let finishedAt = workout.finishedAt else { return nil }
                let completed = exercise.orderedSets.filter(\.isCompleted)
                guard !completed.isEmpty else { return nil }
                return Session(id: exercise.persistentModelID, date: finishedAt, sets: completed)
            }
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        if sessions.isEmpty {
            EmptyStateView(
                title: "No History Yet",
                systemImage: "clock.arrow.circlepath",
                message: "Sets you log for this exercise will show up here."
            )
            .frame(maxWidth: .infinity)
            .padding(.vertical, Tokens.Spacing.xl)
        } else {
            VStack(alignment: .leading, spacing: Tokens.Spacing.lg) {
                ForEach(sessions) { session in
                    VStack(alignment: .leading, spacing: Tokens.Spacing.sm) {
                        Text(ProgressFormat.mediumDate(session.date))
                            .font(Tokens.TypeStyle.sectionTitle)
                        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
                            ForEach(Array(session.sets.enumerated()), id: \.element.persistentModelID) { index, set in
                                HStack(spacing: Tokens.Spacing.sm) {
                                    SetTypeBadge(setType: set.setType, setNumber: index + 1)
                                    Text(
                                        ProgressFormat.setDescription(
                                            weightKg: set.weightKg,
                                            reps: set.reps,
                                            unit: settings.displayUnit
                                        )
                                    )
                                    .font(Tokens.TypeStyle.numeric)
                                    .foregroundStyle(Tokens.Colors.secondaryText)
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The fully-built "About" tab: classification, instructions, rest default
/// and user notes.
private struct AboutSection: View {
    @Bindable var exercise: Exercise
    @Environment(\.modelContext) private var modelContext

    /// nil means "fall back to the app-wide default".
    private static let restOptions: [Int?] = [nil, 30, 45, 60, 75, 90, 120, 150, 180, 210, 240, 270, 300]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.lg) {
            if !infoRows.isEmpty { infoRowsCard }
            if !exercise.secondaryMuscles.isEmpty { secondaryMusclesFlow }
            if !exercise.instructions.isEmpty { instructionsSection }
            restPicker
            notesEditor
        }
    }

    private var infoRows: [(label: String, value: String)] {
        [
            ("Body Part", exercise.bodyPart),
            ("Target Muscle", exercise.target),
            ("Equipment", exercise.equipment),
        ].filter { !$0.value.isEmpty }
    }

    private var infoRowsCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(infoRows.enumerated()), id: \.offset) { index, row in
                if index > 0 { Divider() }
                HStack {
                    Text(row.label)
                        .foregroundStyle(Tokens.Colors.secondaryText)
                    Spacer()
                    Text(row.value.capitalized)
                }
                .font(Tokens.TypeStyle.rowTitle)
                .padding(.vertical, Tokens.Spacing.sm)
            }
        }
        .padding(.horizontal, Tokens.Spacing.md)
        .background(Tokens.Colors.secondaryBackground, in: RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous))
    }

    private var secondaryMusclesFlow: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.sm) {
            Text("Secondary Muscles").font(Tokens.TypeStyle.sectionTitle)
            FlowChips(items: exercise.secondaryMuscles)
        }
    }

    private var instructionsSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.sm) {
            Text("Instructions").font(Tokens.TypeStyle.sectionTitle)
            VStack(alignment: .leading, spacing: Tokens.Spacing.sm) {
                ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: Tokens.Spacing.sm) {
                        Text("\(index + 1).")
                            .font(Tokens.TypeStyle.numeric)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                        Text(step).font(Tokens.TypeStyle.rowTitle)
                    }
                }
            }
        }
    }

    private var restPicker: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.sm) {
            Text("Default Rest").font(Tokens.TypeStyle.sectionTitle)
            Picker(
                "Default Rest",
                selection: Binding(
                    get: { exercise.defaultRestSeconds },
                    set: { newValue in
                        exercise.defaultRestSeconds = newValue
                        try? modelContext.save()
                    }
                )
            ) {
                ForEach(Self.restOptions, id: \.self) { seconds in
                    Text(label(for: seconds)).tag(seconds)
                }
            }
            .pickerStyle(.menu)
        }
    }

    private func label(for seconds: Int?) -> String {
        guard let seconds else { return "App Default" }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private var notesEditor: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.sm) {
            Text("Notes").font(Tokens.TypeStyle.sectionTitle)
            TextEditor(
                text: Binding(
                    get: { exercise.notes ?? "" },
                    set: { exercise.notes = $0.isEmpty ? nil : $0 }
                )
            )
            .frame(minHeight: 100)
            .padding(Tokens.Spacing.xs)
            .background(Tokens.Colors.secondaryBackground, in: RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous))
            .onChange(of: exercise.notes) { _, _ in
                try? modelContext.save()
            }
        }
    }
}

/// Wrapping chip layout for secondary muscles.
private struct FlowChips: View {
    let items: [String]

    var body: some View {
        FlowLayout(spacing: Tokens.Spacing.sm) {
            ForEach(items, id: \.self) { item in
                Text(item.capitalized)
                    .font(Tokens.TypeStyle.caption)
                    .padding(.horizontal, Tokens.Spacing.sm)
                    .padding(.vertical, Tokens.Spacing.xs)
                    .background(Tokens.Colors.secondaryBackground, in: Capsule())
            }
        }
    }
}

/// Minimal wrapping layout — no third-party dependency needed for chip flow.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
