import XCTest
@testable import LeaveMyMacAloneCore

final class DeskCalibrationTests: XCTestCase {
    /// A reading every two seconds; the owner touches the Mac every `inputEvery` seconds.
    private func sit(_ c: inout DeskCalibration, from: Double, seconds: Double, inputEvery: Double = 10,
                     signal: (Int) -> Int = { _ in -53 }) {
        var i = 0
        for t in stride(from: from, to: from + seconds, by: 2) {
            c.add(signal(i), now: t, idleSeconds: (t - from).truncatingRemainder(dividingBy: inputEvery))
            i += 1
        }
    }

    func testSuggestsAfterTenMinutesAtTheDesk() {
        var c = DeskCalibration()
        sit(&c, from: 0, seconds: 580)
        XCTAssertNil(c.suggestion)
        XCTAssertEqual(c.minutesLeft, 1)
        sit(&c, from: 580, seconds: 60)
        XCTAssertEqual(c.suggestion, -55) // two below the weakest usual level
    }

    /// One second in ten weaker than usual is still part of sitting there.
    func testCoversTheUsualWeakMoments() {
        var c = DeskCalibration()
        sit(&c, from: 0, seconds: 700) { ($0 / 5) % 10 == 0 ? -58 : -52 }
        XCTAssertEqual(c.suggestion, -60)
    }

    func testASingleBadReadingChangesNothing() {
        var c = DeskCalibration()
        sit(&c, from: 0, seconds: 700) { $0 % 20 == 0 ? -90 : -52 }
        XCTAssertEqual(c.suggestion, -54)
    }

    /// Readings from the walk out, right after the last keystroke, must not count.
    func testLeavingTheDeskDoesNotSpoilIt() {
        var c = DeskCalibration()
        sit(&c, from: 0, seconds: 300)
        for trip in 0..<3 {
            let start = 300 + Double(trip) * 200
            for t in stride(from: 0.0, to: 100, by: 2) { c.add(-80, now: start + t, idleSeconds: t + 2) }
            sit(&c, from: start + 100, seconds: 100)
        }
        sit(&c, from: 900, seconds: 120)
        XCTAssertEqual(c.suggestion, -55)
    }

    func testReadingWithoutTouchingForUnderAMinuteCounts() {
        var c = DeskCalibration()
        sit(&c, from: 0, seconds: 720, inputEvery: 50)
        XCTAssertEqual(c.suggestion, -55)
    }

    func testAnUntouchedMacNeverFinishes() {
        var c = DeskCalibration()
        for t in stride(from: 0.0, to: 3000, by: 2) { c.add(-53, now: t, idleSeconds: t + 100) }
        XCTAssertNil(c.suggestion)
        XCTAssertEqual(c.minutesLeft, 10)
    }

    /// Broadcasts arrive several times a second; they must not make ten minutes pass sooner.
    func testManyReadingsPerSecondDoNotFinishEarly() {
        var c = DeskCalibration()
        for i in 0..<3000 { c.add(-53, now: Double(i) * 0.1, idleSeconds: 0) } // five minutes
        XCTAssertNil(c.suggestion)
    }

    func testInterruptionDropsUnconfirmedReadings() {
        var c = DeskCalibration()
        sit(&c, from: 0, seconds: 100)
        let before = c.collectedSeconds
        c.add(-80, now: 102, idleSeconds: 12) // still the touch from second 90
        c.interrupt()
        c.add(-53, now: 104, idleSeconds: 0)
        XCTAssertEqual(c.collectedSeconds, before)
    }
}
