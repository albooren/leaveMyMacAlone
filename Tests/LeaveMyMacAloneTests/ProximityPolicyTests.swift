import XCTest
@testable import LeaveMyMacAloneCore

final class ProximityPolicyTests: XCTestCase {
    private let away = 60.0 // seconds without input: nobody is typing

    /// Threshold −75, near from −69.
    private func policy() -> ProximityPolicy { ProximityPolicy(threshold: -75, nearMargin: 6) }

    @discardableResult
    private func feed(_ p: inout ProximityPolicy, _ rssi: Int, from: Double, count: Int = 5,
                      source: SignalSource = .connection) -> Double {
        for i in 0..<count { p.sample(rssi, source: source, now: from + Double(i) * 2) }
        return from + Double(count - 1) * 2
    }

    /// Near until t=8, then weak; returns the policy and the moment it started leaving.
    private func leaving() -> (ProximityPolicy, Double) {
        var p = policy()
        feed(&p, -60, from: 0)
        var now = 8.0
        while p.state != .leaving { now += 2; p.sample(-90, source: .connection, now: now) }
        return (p, now)
    }

    func testTwoSamplesAreNotEnough() {
        var p = policy()
        feed(&p, -50, from: 0, count: 2)
        XCTAssertEqual(p.state, .waiting)
    }

    func testNearNeedsTheMargin() {
        var p = policy()
        feed(&p, -72, from: 0)
        XCTAssertEqual(p.state, .waiting)
        feed(&p, -69, from: 10)
        XCTAssertEqual(p.state, .near)
    }

    func testNeverLocksBeforeSeenNear() {
        var p = policy()
        feed(&p, -90, from: 0)
        XCTAssertFalse(p.tick(now: 100, idleSeconds: away))
    }

    func testSingleDropDoesNotLeave() {
        var p = policy()
        let t = feed(&p, -60, from: 0)
        p.sample(-95, source: .connection, now: t + 2)
        XCTAssertEqual(p.state, .near)
    }

    func testLocksOnceAfterEightWeakSeconds() {
        var (p, since) = leaving()
        XCTAssertFalse(p.tick(now: since + 7.9, idleSeconds: away))
        XCTAssertTrue(p.tick(now: since + 8, idleSeconds: away))
        XCTAssertEqual(p.state, .away)
        XCTAssertFalse(p.tick(now: since + 9, idleSeconds: away))
    }

    func testStrongerSignalCancelsLeaving() {
        var (p, since) = leaving()
        feed(&p, -74, from: since + 1, count: 5)
        XCTAssertEqual(p.state, .near)
    }

    func testWeakThenSilentStillLocksAfterEightSeconds() {
        var (p, since) = leaving()
        XCTAssertTrue(p.tick(now: since + 8, idleSeconds: away))
    }

    func testSilenceLocksAtThirtySeconds() {
        var p = policy()
        let t = feed(&p, -60, from: 0)
        XCTAssertFalse(p.tick(now: t + 29, idleSeconds: away))
        XCTAssertTrue(p.tick(now: t + 30, idleSeconds: away))
    }

    /// Weak signal while the owner types is noise, but a stranger typing can't hold the lock off.
    func testInputDefersUntilThirtyWeakSeconds() {
        var (p, since) = leaving()
        XCTAssertFalse(p.tick(now: since + 8, idleSeconds: 0))
        XCTAssertFalse(p.tick(now: since + 29.9, idleSeconds: 0))
        XCTAssertTrue(p.tick(now: since + 30, idleSeconds: 0))
    }

    func testTenIdleSecondsEndTheDeferral() {
        var (p, since) = leaving()
        XCTAssertFalse(p.tick(now: since + 12, idleSeconds: 9.9))
        XCTAssertTrue(p.tick(now: since + 13, idleSeconds: 10))
    }

    func testBluetoothOffLocksOnlyWhileLeaving() {
        var (p, _) = leaving()
        XCTAssertTrue(p.bluetoothOff())
        var near = policy()
        feed(&near, -60, from: 0)
        XCTAssertFalse(near.bluetoothOff())
        XCTAssertEqual(near.state, .waiting)
    }

    func testResetForgetsEverything() {
        var p = policy()
        feed(&p, -60, from: 0)
        p.reset()
        XCTAssertEqual(p.state, .waiting)
        XCTAssertNil(p.smoothed(now: 8))
        XCTAssertFalse(p.tick(now: 100, idleSeconds: away))
    }

    func testSourceChangeKeepsStateDropsSamples() {
        var p = policy()
        feed(&p, -60, from: 0)
        p.sample(-90, source: .advertisement, now: 10)
        XCTAssertEqual(p.state, .near)
        XCTAssertNil(p.smoothed(now: 10))
    }

    func testOldSamplesExpire() {
        var p = policy()
        let t = feed(&p, -60, from: 0)
        XCTAssertNotNil(p.smoothed(now: t))
        XCTAssertNil(p.smoothed(now: t + 11))
    }

    /// readRSSI() reports 127 for "unavailable"; it must not read as a strong signal.
    func testUnavailableReadingIsIgnored() {
        var p = policy()
        let t = feed(&p, -60, from: 0)
        p.sample(127, source: .connection, now: t + 20)
        XCTAssertTrue(p.tick(now: t + 30, idleSeconds: away))
    }

    func testAwayRearmsWhenNear() {
        var (p, since) = leaving()
        XCTAssertTrue(p.tick(now: since + 8, idleSeconds: away))
        feed(&p, -60, from: since + 60)
        XCTAssertEqual(p.state, .near)
    }
}
