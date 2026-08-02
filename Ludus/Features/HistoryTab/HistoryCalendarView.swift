import LudusCore
import LudusUI
import SwiftUI

/// The calendar presentation of history: a month grid with a dot on days
/// that have a finished workout, chevrons (and a swipe gesture) to move
/// between months, and a drill-in list of the selected day's workouts.
struct HistoryCalendarView: View {
    let workouts: [Workout]

    @State private var displayedMonth: Date = Date()
    @State private var selectedDay: Date?

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible()), count: 7)

    private var days: [CalendarGridDay] {
        CalendarMonthGrid.days(monthContaining: displayedMonth, calendar: calendar)
    }

    private var workoutCountByDay: [Date: Int] {
        Dictionary(grouping: workouts) { calendar.startOfDay(for: $0.startedAt) }
            .mapValues(\.count)
    }

    private var selectedDayWorkouts: [Workout] {
        guard let selectedDay else { return [] }
        return workouts.filter { calendar.isDate($0.startedAt, inSameDayAs: selectedDay) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.lg) {
                monthHeader
                weekdayHeader
                grid
                    .gesture(
                        DragGesture(minimumDistance: 24)
                            .onEnded { value in
                                if value.translation.width < -24 {
                                    changeMonth(by: 1)
                                } else if value.translation.width > 24 {
                                    changeMonth(by: -1)
                                }
                            }
                    )
                Divider()
                daySection
            }
            .padding(Tokens.Spacing.lg)
        }
        .onAppear {
            if selectedDay == nil { selectToday() }
        }
    }

    // MARK: - Header

    private var monthHeader: some View {
        HStack {
            Button {
                changeMonth(by: -1)
            } label: {
                Image(systemName: "chevron.left")
            }
            .accessibilityLabel("Previous month")

            Spacer()

            VStack(spacing: 2) {
                Text(HistoryFormatting.monthTitle.string(from: displayedMonth))
                    .font(Tokens.TypeStyle.sectionTitle)
                if !calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month) {
                    Button("Today", action: selectToday)
                        .font(Tokens.TypeStyle.caption)
                }
            }

            Spacer()

            Button {
                changeMonth(by: 1)
            } label: {
                Image(systemName: "chevron.right")
            }
            .accessibilityLabel("Next month")
        }
    }

    private var weekdayHeader: some View {
        HStack {
            ForEach(Array(orderedWeekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(Tokens.TypeStyle.caption)
                    .foregroundStyle(Tokens.Colors.secondaryText)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    /// `veryShortWeekdaySymbols` always starts on Sunday; rotate it so the
    /// header lines up with `CalendarMonthGrid`, which starts on `firstWeekday`.
    private var orderedWeekdaySymbols: [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let startIndex = (calendar.firstWeekday - 1 + symbols.count) % symbols.count
        return Array(symbols[startIndex...] + symbols[..<startIndex])
    }

    // MARK: - Grid

    private var grid: some View {
        LazyVGrid(columns: columns, spacing: Tokens.Spacing.sm) {
            ForEach(days) { day in
                dayCell(day)
            }
        }
    }

    private func dayCell(_ day: CalendarGridDay) -> some View {
        let dayStart = calendar.startOfDay(for: day.date)
        let count = workoutCountByDay[dayStart] ?? 0
        let isToday = calendar.isDateInToday(day.date)
        let isSelected = selectedDay.map { calendar.isDate($0, inSameDayAs: day.date) } ?? false

        return Button {
            selectedDay = dayStart
        } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day.date))")
                    .font(Tokens.TypeStyle.rowTitle)
                    .fontWeight(isToday ? .bold : .regular)
                    .foregroundStyle(
                        day.isWithinDisplayedMonth
                            ? (isToday ? Tokens.Colors.accent : Tokens.Colors.primaryText)
                            : Tokens.Colors.secondaryText.opacity(0.4)
                    )
                Circle()
                    .fill(count > 0 ? Tokens.Colors.accent : Color.clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.minimumTapTarget)
            .background {
                Circle()
                    .fill(isSelected ? Tokens.Colors.accent.opacity(0.15) : Color.clear)
                    .padding(4)
            }
            .overlay {
                if isToday {
                    Circle()
                        .stroke(Tokens.Colors.accent, lineWidth: 1)
                        .padding(4)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(HistoryFormatting.weekdayDate.string(from: day.date))
        .accessibilityHint(count > 0 ? "\(count) workout\(count == 1 ? "" : "s")" : "No workouts")
    }

    // MARK: - Day drill-in

    @ViewBuilder
    private var daySection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.sm) {
            Text(selectedDay.map(dayTitle) ?? "Select a day")
                .font(Tokens.TypeStyle.sectionTitle)

            if selectedDayWorkouts.isEmpty {
                Text("No workouts on this day.")
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(selectedDayWorkouts.enumerated()), id: \.element.id) { index, workout in
                        NavigationLink {
                            WorkoutDetailView(workout: workout)
                        } label: {
                            WorkoutSummaryRow(workout: workout)
                        }
                        .buttonStyle(.plain)
                        if index < selectedDayWorkouts.count - 1 {
                            Divider()
                        }
                    }
                }
            }
        }
    }

    private func dayTitle(for day: Date) -> String {
        calendar.isDateInToday(day) ? "Today" : HistoryFormatting.weekdayDate.string(from: day)
    }

    // MARK: - Navigation

    private func changeMonth(by delta: Int) {
        guard let next = calendar.date(byAdding: .month, value: delta, to: displayedMonth) else { return }
        displayedMonth = next
    }

    private func selectToday() {
        let today = Date()
        displayedMonth = today
        selectedDay = calendar.startOfDay(for: today)
    }
}
