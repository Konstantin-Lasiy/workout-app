import Foundation
import Testing
@testable import LudusCore

@Suite("Rest timer")
struct RestTimerStateTests {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    func later(_ seconds: TimeInterval) -> Date { now.addingTimeInterval(seconds) }

    @Test("Starting a timer sets the end date and total")
    func start() {
        let timer = RestTimerState(duration: 90, startingAt: now)
        #expect(timer.endDate == later(90))
        #expect(timer.totalDuration == 90)
        #expect(timer.remaining(at: now) == 90)
        #expect(!timer.isFinished(at: now))
        #expect(timer.progress(at: now) == 0)
    }

    @Test("Remaining time counts down")
    func countdown() {
        let timer = RestTimerState(duration: 90, startingAt: now)
        #expect(timer.remaining(at: later(30)) == 60)
        #expect(timer.remaining(at: later(45)) == 45)
        #expect(timer.progress(at: later(45)) == 0.5)
    }

    @Test("The timer finishes at zero and never goes negative")
    func finishes() {
        let timer = RestTimerState(duration: 90, startingAt: now)
        #expect(timer.remaining(at: later(90)) == 0)
        #expect(timer.isFinished(at: later(90)))
        #expect(timer.remaining(at: later(500)) == 0)
        #expect(timer.progress(at: later(500)) == 1)
    }

    @Test("An end date in the past reads as finished, which is how relaunch works")
    func survivesRelaunch() {
        // Simulates decoding a timer started before the app was killed.
        let restored = RestTimerState(endDate: later(-10), totalDuration: 90)
        #expect(restored.isFinished(at: now))
        #expect(restored.remaining(at: now) == 0)

        let stillRunning = RestTimerState(endDate: later(20), totalDuration: 90)
        #expect(!stillRunning.isFinished(at: now))
        #expect(stillRunning.remaining(at: now) == 20)
        #expect(abs(stillRunning.progress(at: now) - (70.0 / 90.0)) < 1e-9)
    }

    @Test("A zero-length timer is immediately complete")
    func zeroDuration() {
        let timer = RestTimerState(duration: 0, startingAt: now)
        #expect(timer.isFinished(at: now))
        #expect(timer.progress(at: now) == 1)
    }

    @Test("Negative durations clamp to zero")
    func negativeDuration() {
        let timer = RestTimerState(duration: -30, startingAt: now)
        #expect(timer.totalDuration == 0)
        #expect(timer.isFinished(at: now))
    }

    @Test("The adjustment step is 30 seconds")
    func stepSize() {
        #expect(RestTimerState.adjustmentStep == 30)
    }

    @Test("+30s extends the end date and the total")
    func addStep() {
        var timer = RestTimerState(duration: 90, startingAt: now)
        timer.addStep(now: later(30))  // 60 remaining
        #expect(timer.remaining(at: later(30)) == 90)
        #expect(timer.totalDuration == 120)
        #expect(timer.progress(at: later(30)) == 0.25)
    }

    @Test("-30s shortens the end date and the total")
    func subtractStep() {
        var timer = RestTimerState(duration: 90, startingAt: now)
        timer.subtractStep(now: now)
        #expect(timer.remaining(at: now) == 60)
        #expect(timer.totalDuration == 60)
    }

    @Test("Subtracting more than remains finishes the timer instead of going negative")
    func subtractPastZero() {
        var timer = RestTimerState(duration: 90, startingAt: now)
        timer.subtractStep(now: later(80))  // 10 remaining, minus 30
        #expect(timer.remaining(at: later(80)) == 0)
        #expect(timer.isFinished(at: later(80)))
    }

    @Test("Adding to a finished timer restarts it from now")
    func addAfterFinish() {
        var timer = RestTimerState(duration: 90, startingAt: now)
        let t = later(200)  // long finished
        timer.addStep(now: t)
        #expect(timer.remaining(at: t) == 30)
        #expect(timer.totalDuration == 30)
        #expect(!timer.isFinished(at: t))
    }

    @Test("Subtracting from a finished timer does nothing")
    func subtractAfterFinish() {
        var timer = RestTimerState(duration: 90, startingAt: now)
        let t = later(200)
        timer.subtractStep(now: t)
        #expect(timer.isFinished(at: t))
        #expect(timer.remaining(at: t) == 0)
    }

    @Test("Repeated additions keep progress within bounds")
    func repeatedAdditions() {
        var timer = RestTimerState(duration: 60, startingAt: now)
        for _ in 0..<5 { timer.addStep(now: later(10)) }
        #expect(timer.remaining(at: later(10)) == 200)
        #expect(timer.totalDuration >= 200)
        let progress = timer.progress(at: later(10))
        #expect(progress >= 0 && progress <= 1)
    }

    @Test("Restarting replaces the timer entirely")
    func restart() {
        var timer = RestTimerState(duration: 90, startingAt: now)
        timer.restart(duration: 120, now: later(45))
        #expect(timer.totalDuration == 120)
        #expect(timer.remaining(at: later(45)) == 120)
        #expect(timer.endDate == later(165))
    }

    @Test("Remaining time formats as m:ss")
    func formatting() {
        let timer = RestTimerState(duration: 90, startingAt: now)
        #expect(timer.formattedRemaining(at: now) == "1:30")
        #expect(timer.formattedRemaining(at: later(85)) == "0:05")
        #expect(timer.formattedRemaining(at: later(90)) == "0:00")
        #expect(timer.formattedRemaining(at: later(200)) == "0:00")
    }

    @Test("Long rests format past ten minutes")
    func longFormatting() {
        let timer = RestTimerState(duration: 630, startingAt: now)
        #expect(timer.formattedRemaining(at: now) == "10:30")
    }

    @Test("The timer round-trips through Codable so it can be persisted")
    func codableRoundTrip() throws {
        let timer = RestTimerState(duration: 90, startingAt: now)
        let data = try JSONEncoder().encode(timer)
        let decoded = try JSONDecoder().decode(RestTimerState.self, from: data)
        #expect(decoded == timer)
        #expect(decoded.remaining(at: now) == 90)
    }
}
