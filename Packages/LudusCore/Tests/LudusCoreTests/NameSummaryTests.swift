import Foundation
import Testing
@testable import LudusCore

@Suite("Name summary")
struct NameSummaryTests {
    @Test("Empty input is an empty string")
    func empty() {
        #expect(NameSummary.summarize([]) == "")
    }

    @Test("A count at or below the max shown lists everything")
    func withinLimit() {
        #expect(NameSummary.summarize(["Bench Press"]) == "Bench Press")
        #expect(NameSummary.summarize(["Bench Press", "Squat", "Deadlift"]) == "Bench Press, Squat, Deadlift")
    }

    @Test("Extra names collapse into a +N suffix")
    func overLimit() {
        let names = ["Bench Press", "Squat", "Deadlift", "Row", "Curl"]
        #expect(NameSummary.summarize(names) == "Bench Press, Squat, Deadlift +2")
    }

    @Test("maxShown is configurable")
    func customLimit() {
        let names = ["Bench Press", "Squat", "Deadlift"]
        #expect(NameSummary.summarize(names, maxShown: 1) == "Bench Press +2")
        #expect(NameSummary.summarize(names, maxShown: 5) == "Bench Press, Squat, Deadlift")
    }

    @Test("Empty strings are dropped before counting")
    func dropsEmpty() {
        #expect(NameSummary.summarize(["", "Bench Press", ""]) == "Bench Press")
    }
}
