import Foundation
import Testing
@testable import LudusCore

@Suite("Personal record detection")
struct PRDetectorTests {
    /// Fixed reference date so ordering in the tests is explicit.
    let day0 = Date(timeIntervalSince1970: 1_700_000_000)
    func day(_ offset: Int) -> Date { day0.addingTimeInterval(Double(offset) * 86_400) }

    // A single baseline set: 100 kg x 5. e1RM 116.67, volume 500.
    var baseline: [SetPerformance] { [SetPerformance(date: day(0), weightKg: 100, reps: 5)] }

    @Test("Set performance derives volume and e1RM")
    func derivedValues() {
        let set = SetPerformance(date: day(0), weightKg: 100, reps: 5)
        #expect(set.volumeKg == 500)
        #expect(abs(set.estimatedOneRepMaxKg - 116.6666666667) < 1e-9)
        #expect(set.countsTowardRecords)
    }

    @Test("Sets with no weight or no reps do not count")
    func nonQualifyingSets() {
        #expect(!SetPerformance(date: day(0), weightKg: 0, reps: 10).countsTowardRecords)
        #expect(!SetPerformance(date: day(0), weightKg: 100, reps: 0).countsTowardRecords)
    }

    @Test("An empty history has no records")
    func emptyHistory() {
        let records = PRDetector.records(from: [])
        #expect(records.isEmpty)
        #expect(records.maxWeight == nil)
    }

    @Test("A history of only invalid sets has no records")
    func allInvalidHistory() {
        let history = [
            SetPerformance(date: day(0), weightKg: 0, reps: 5),
            SetPerformance(date: day(1), weightKg: 100, reps: 0),
        ]
        #expect(PRDetector.records(from: history).isEmpty)
    }

    @Test("Records pick the best set for each metric")
    func picksBestPerMetric() {
        let history = [
            SetPerformance(date: day(0), weightKg: 110, reps: 1),  // heaviest, e1RM 110
            SetPerformance(date: day(1), weightKg: 100, reps: 8),  // best e1RM, 126.67
            SetPerformance(date: day(2), weightKg: 60, reps: 20),  // best volume, 1200
        ]
        let records = PRDetector.records(from: history)
        #expect(records.maxWeight?.weightKg == 110)
        #expect(records.bestSetVolume?.volumeKg == 1200)
        #expect(records.bestEstimatedOneRepMax?.weightKg == 100)
        #expect(records.bestEstimatedOneRepMax?.reps == 8)
    }

    @Test("Ties keep the earlier set as record holder")
    func tiesPreferEarlier() {
        let history = [
            SetPerformance(date: day(5), weightKg: 100, reps: 5),
            SetPerformance(date: day(1), weightKg: 100, reps: 5),
        ]
        #expect(PRDetector.records(from: history).maxWeight?.date == day(1))
    }

    @Test("Invalid sets are ignored when computing records")
    func ignoresInvalidSets() {
        let history = baseline + [SetPerformance(date: day(1), weightKg: 0, reps: 50)]
        #expect(PRDetector.records(from: history).maxWeight?.weightKg == 100)
    }

    @Test("Subscript reads the same values as the properties")
    func subscriptAccess() {
        let records = PRDetector.records(from: baseline)
        #expect(records[.maxWeight] == records.maxWeight)
        #expect(records[.bestSetVolume] == records.bestSetVolume)
        #expect(records[.bestEstimatedOneRepMax] == records.bestEstimatedOneRepMax)
    }

    @Test("The first ever set sets every record")
    func firstEverSet() {
        let set = SetPerformance(date: day(0), weightKg: 60, reps: 10)
        let beaten = PRDetector.newRecords(for: set, against: [])
        #expect(beaten == Set(PRKind.allCases))
        #expect(beaten.count == 3)
    }

    @Test("The first valid set after an all-invalid history still sets every record")
    func firstValidSet() {
        let history = [SetPerformance(date: day(0), weightKg: 0, reps: 10)]
        let set = SetPerformance(date: day(1), weightKg: 60, reps: 10)
        #expect(PRDetector.newRecords(for: set, against: history) == Set(PRKind.allCases))
    }

    @Test("A set with no weight or reps never sets a record")
    func nonQualifyingSetSetsNothing() {
        #expect(PRDetector.newRecords(for: SetPerformance(date: day(1), weightKg: 0, reps: 10), against: baseline).isEmpty)
        #expect(PRDetector.newRecords(for: SetPerformance(date: day(1), weightKg: 100, reps: 0), against: []).isEmpty)
    }

    @Test("Repeating the previous best is not a PR")
    func repeatIsNotAPR() {
        let repeated = SetPerformance(date: day(1), weightKg: 100, reps: 5)
        #expect(PRDetector.newRecords(for: repeated, against: baseline).isEmpty)
    }

    @Test("A heavier low-rep single beats only the weight record")
    func heavierSingleOnly() {
        // 105 x 3: heavier, but e1RM 115.5 < 116.67 and volume 315 < 500.
        let set = SetPerformance(date: day(1), weightKg: 105, reps: 3)
        #expect(PRDetector.newRecords(for: set, against: baseline) == [.maxWeight])
    }

    @Test("A light high-rep set beats only the volume record")
    func volumeOnly() {
        // 80 x 12: e1RM 112 < 116.67, volume 960 > 500.
        let set = SetPerformance(date: day(1), weightKg: 80, reps: 12)
        #expect(PRDetector.newRecords(for: set, against: baseline) == [.bestSetVolume])
    }

    @Test("An extra rep at the same weight beats e1RM and volume but not weight")
    func extraRep() {
        // 100 x 6: e1RM 120 > 116.67, volume 600 > 500, weight ties at 100.
        let set = SetPerformance(date: day(1), weightKg: 100, reps: 6)
        #expect(PRDetector.newRecords(for: set, against: baseline) == [.bestEstimatedOneRepMax, .bestSetVolume])
    }

    @Test("A clearly better set beats everything")
    func beatsEverything() {
        let set = SetPerformance(date: day(1), weightKg: 120, reps: 6)
        #expect(PRDetector.newRecords(for: set, against: baseline) == Set(PRKind.allCases))
    }

    @Test("A worse set beats nothing")
    func beatsNothing() {
        let set = SetPerformance(date: day(1), weightKg: 60, reps: 3)
        #expect(PRDetector.newRecords(for: set, against: baseline).isEmpty)
    }

    @Test("PR kinds have stable raw values for persistence")
    func stableRawValues() {
        #expect(PRKind.maxWeight.rawValue == "maxWeight")
        #expect(PRKind(rawValue: "bestSetVolume") == .bestSetVolume)
        #expect(PRKind.allCases.count == 3)
        #expect(PRKind.allCases.allSatisfy { !$0.displayName.isEmpty })
    }
}
