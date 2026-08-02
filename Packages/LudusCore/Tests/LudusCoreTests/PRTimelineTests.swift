import Foundation
import Testing
@testable import LudusCore

@Suite("Personal record timeline")
struct PRTimelineTests {
    func day(_ d: Int, hour: Int = 12) -> Date { ProgressFixture.day(d, hour: hour) }
    func set(
        _ d: Int,
        hour: Int = 12,
        _ id: String = "bench",
        _ w: Double,
        _ r: Int,
        type: SetType = .normal,
        completed: Bool = true
    ) -> PerformedSet {
        ProgressFixture.set(d, hour: hour, id, w, r, type: type, completed: completed)
    }

    @Test("An empty history has no events")
    func emptyHistory() {
        #expect(PRTimeline.events(in: []).isEmpty)
        #expect(PRTimeline.mostRecent(10, in: []).isEmpty)
    }

    @Test("The first qualifying set sets all three records")
    func firstSet() {
        let events = PRTimeline.events(in: [set(1, "bench", 100, 5)])
        #expect(events.count == 3)
        #expect(Set(events.map(\.kind)) == Set(PRKind.allCases))
        #expect(events.allSatisfy { $0.date == day(1) && $0.exerciseID == "bench" })

        let byKind = Dictionary(uniqueKeysWithValues: events.map { ($0.kind, $0.valueKg) })
        #expect(byKind[.maxWeight] == 100)
        #expect(byKind[.bestSetVolume] == 500)
        #expect(abs((byKind[.bestEstimatedOneRepMax] ?? 0) - 116.6666666667) < 1e-9)
    }

    @Test("Repeating the best performance is not a new record")
    func tiesAreNotRecords() {
        let history = [set(1, "bench", 100, 5), set(8, "bench", 100, 5)]
        let events = PRTimeline.events(in: history)
        #expect(events.count == 3)
        #expect(events.allSatisfy { $0.date == day(1) })
    }

    @Test("A heavier low-rep single sets only the weight record")
    func weightOnly() {
        // 105x3 after 100x5: heavier, but e1RM 115.5 < 116.67 and volume 315 < 500.
        let events = PRTimeline.events(in: [set(1, "bench", 100, 5), set(8, "bench", 105, 3)])
        let later = events.filter { $0.date == day(8) }
        #expect(later.map(\.kind) == [.maxWeight])
        #expect(later[0].valueKg == 105)
        #expect(later[0].reps == 3)
    }

    @Test("An extra rep at the same weight sets e1RM and volume but not weight")
    func extraRep() {
        let events = PRTimeline.events(in: [set(1, "bench", 100, 5), set(8, "bench", 100, 6)])
        let later = events.filter { $0.date == day(8) }
        #expect(Set(later.map(\.kind)) == [.bestEstimatedOneRepMax, .bestSetVolume])
        #expect(later.count == 2)
    }

    @Test("A deload week produces no records")
    func deloadIsQuiet() {
        let history = [
            set(1, "bench", 100, 5),
            set(8, "bench", 105, 5),
            set(15, "bench", 70, 5),    // deload
            set(22, "bench", 72.5, 5),  // still below the pre-deload bests
        ]
        let events = PRTimeline.events(in: history)
        #expect(events.map(\.date).allSatisfy { $0 == day(1) || $0 == day(8) })
        #expect(events.filter { $0.date == day(8) }.count == 3)
    }

    @Test("Events are newest first across exercises")
    func newestFirst() {
        let history = [
            set(1, "bench", 100, 5),
            set(2, "squat", 140, 5),
            set(9, "bench", 110, 5),
        ]
        let events = PRTimeline.events(in: history)
        #expect(events.count == 9)
        #expect(events[0].date == day(9))
        #expect(events[0].exerciseID == "bench")
        let dates = events.map(\.date)
        #expect(dates == dates.sorted(by: >))
    }

    @Test("Multiple records from one set keep a stable kind order")
    func stableKindOrder() {
        let events = PRTimeline.events(in: [set(1, "bench", 100, 5)])
        #expect(events.map(\.kind) == PRKind.allCases)
    }

    @Test("Warm-ups, unfinished sets and zero-value sets never produce records")
    func nonQualifyingSets() {
        let history = [
            set(1, "bench", 200, 1, type: .warmup),
            set(2, "bench", 200, 1, completed: false),
            set(3, "bench", 0, 10),
            set(4, "bench", 100, 0),
        ]
        #expect(PRTimeline.events(in: history).isEmpty)
    }

    @Test("Events can be scoped to one exercise")
    func scopedToExercise() {
        let history = [set(1, "bench", 100, 5), set(2, "squat", 140, 5)]
        let benchEvents = PRTimeline.events(for: "bench", in: history)
        #expect(benchEvents.count == 3)
        #expect(benchEvents.allSatisfy { $0.exerciseID == "bench" })
    }

    @Test("Most recent trims the feed")
    func mostRecentLimit() {
        let history = [set(1, "bench", 100, 5), set(8, "bench", 110, 5), set(15, "squat", 140, 5)]
        let recent = PRTimeline.mostRecent(4, in: history)
        #expect(recent.count == 4)
        #expect(recent[0].date == day(15))
        #expect(PRTimeline.mostRecent(0, in: history).isEmpty)
    }

    @Test("Identifiers separate exercise, kind and date")
    func identifiers() {
        let events = PRTimeline.events(in: [set(1, "bench", 100, 5), set(1, "squat", 140, 5)])
        #expect(Set(events.map(\.id)).count == events.count)
        #expect(events.first { $0.kind == .bestSetVolume }?.isWeightValued == false)
        #expect(events.first { $0.kind == .maxWeight }?.isWeightValued == true)
    }

    @Test("The timeline agrees with PRDetector replayed set by set")
    func agreesWithPRDetector() {
        let history = [
            set(1, "bench", 100, 5),
            set(8, "bench", 100, 5),     // tie
            set(15, "bench", 105, 3),    // weight only
            set(22, "bench", 100, 8),    // e1RM + volume
            set(29, "bench", 60, 20),    // volume only (e1RM clamps to 12 reps)
            set(36, "bench", 120, 6),    // everything but volume
        ]
        var replayed: [PREvent] = []
        for (index, current) in history.enumerated() {
            let earlier = history.prefix(index).map(\.performance)
            let kinds = PRDetector.newRecords(for: current.performance, against: earlier)
            for kind in PRKind.allCases where kinds.contains(kind) {
                replayed.append(
                    PREvent(
                        date: current.date,
                        exerciseID: current.exerciseID,
                        kind: kind,
                        valueKg: current.performance.value(for: kind),
                        weightKg: current.weightKg,
                        reps: current.reps
                    )
                )
            }
        }
        // Compare in a canonical order so the check is about *which* records were
        // set, not about tie-break ordering (covered by `newestFirst`).
        func canonical(_ events: [PREvent]) -> [PREvent] {
            events.sorted { lhs, rhs in
                lhs.date == rhs.date ? lhs.kind.rawValue < rhs.kind.rawValue : lhs.date < rhs.date
            }
        }
        #expect(canonical(PRTimeline.events(in: history)) == canonical(replayed))
    }

    @Test("Set performance exposes the value behind each record kind")
    func performanceValues() {
        let performance = SetPerformance(date: day(1), weightKg: 100, reps: 5)
        #expect(performance.value(for: .maxWeight) == 100)
        #expect(performance.value(for: .bestSetVolume) == 500)
        #expect(performance.value(for: .bestEstimatedOneRepMax) == performance.estimatedOneRepMaxKg)
    }
}
