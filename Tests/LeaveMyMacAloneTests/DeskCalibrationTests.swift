import XCTest
@testable import LeaveMyMacAloneCore

final class DeskCalibrationTests: XCTestCase {
    private func sit(_ c: inout DeskCalibration, from: Double = 0, seconds: Double, every: Double = 2,
                     signal: (Int) -> Int = { _ in -50 }) {
        for (i, t) in stride(from: from, to: from + seconds, by: every).enumerated() { c.add(signal(i), now: t) }
    }

    func testSuggestsAfterOneMinute() {
        var c = DeskCalibration()
        XCTAssertEqual(c.secondsLeft(now: 0), 60)
        sit(&c, seconds: 40)
        XCTAssertNil(c.suggestion)
        XCTAssertEqual(c.secondsLeft(now: 38), 22)
        XCTAssertEqual(c.secondsLeft(now: 39), 21)
        sit(&c, from: 40, seconds: 24)
        XCTAssertEqual(c.secondsLeft(now: 62), 0)
        XCTAssertEqual(c.suggestion, -57) // seven below the usual level
    }

    /// Reaching for something for a few seconds must not move the lock.
    func testShortDipsChangeNothing() {
        var c = DeskCalibration()
        sit(&c, seconds: 64) { $0 % 4 == 0 ? -80 : -50 }
        XCTAssertEqual(c.suggestion, -57)
    }

    /// Broadcasts arrive several times a second; they must not make the minute pass sooner.
    func testManyReadingsPerSecondDoNotFinishEarly() {
        var c = DeskCalibration()
        sit(&c, seconds: 30, every: 0.1)
        XCTAssertNil(c.suggestion)
        XCTAssertGreaterThan(c.secondsLeft(now: 30), 25)
    }

    /// Silence, or the time the Mac was locked, isn't time spent measuring.
    func testGapsDoNotCount() {
        var c = DeskCalibration()
        c.add(-50, now: 0)
        c.add(-50, now: 300)
        XCTAssertGreaterThan(c.secondsLeft(now: 300), 50)
    }

    func testInvalidReadingsAreIgnored() {
        var c = DeskCalibration()
        sit(&c, seconds: 100) { _ in 127 }
        XCTAssertEqual(c.secondsLeft(now: 100), 60)
    }
}
