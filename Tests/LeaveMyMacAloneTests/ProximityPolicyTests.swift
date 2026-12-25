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
    private func leaving(lockWithin: Int = 30) -> (ProximityPolicy, Double) {
        var p = ProximityPolicy(threshold: -75, nearMargin: 6, lockWithin: lockWithin)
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

    /// Starting over happens when the owner is at the Mac (unlocked it, changed a setting),
    /// so any signal above the threshold is enough; waiting for more leaves it unguarded.
    func testArmsAtTheThreshold() {
        var p = policy()
        feed(&p, -76, from: 0)
        XCTAssertEqual(p.state, .waiting)
        feed(&p, -75, from: 10)
        XCTAssertEqual(p.state, .near)
    }

    func testComingBackNeedsTheMargin() {
        var (p, since) = leaving()
        XCTAssertTrue(p.tick(now: since + 8, idleSeconds: away))
        feed(&p, -72, from: since + 60)
        XCTAssertEqual(p.state, .away)
        feed(&p, -69, from: since + 70)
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

    /// The chosen time is a hard limit, typing or not; an empty desk never waits longer for it.
    func testLocksWithinTheChosenTime() {
        for limit in LockDelay.steps where limit != LockDelay.instant {
            var (p, since) = leaving(lockWithin: limit)
            XCTAssertFalse(p.tick(now: since + Double(limit) - 0.1, idleSeconds: 0), "\(limit)")
            XCTAssertTrue(p.tick(now: since + Double(limit), idleSeconds: 0), "\(limit)")
            var (empty, left) = leaving(lockWithin: limit)
            XCTAssertTrue(empty.tick(now: left + min(8, Double(limit)), idleSeconds: away), "\(limit)")
        }
    }

    private func instantPolicy() -> ProximityPolicy {
        ProximityPolicy(threshold: -75, nearMargin: 6, lockWithin: LockDelay.instant)
    }

    /// Two weak readings out of three are enough, and there is no wait after them.
    func testInstantLocksOnTheSecondWeakReading() {
        var p = instantPolicy()
        let t = feed(&p, -60, from: 0)
        p.sample(-90, source: .connection, now: t + 2)
        XCTAssertFalse(p.tick(now: t + 2, idleSeconds: away), "one bad reading is noise")
        p.sample(-90, source: .connection, now: t + 4)
        XCTAssertTrue(p.tick(now: t + 4, idleSeconds: 5))
    }

    /// Typing or moving the mouse holds it off, but not for a stranger who keeps at it.
    func testInstantWaitsForInputToStopAtMostFifteenSeconds() {
        var (p, since) = leaving(lockWithin: LockDelay.instant)
        XCTAssertFalse(p.tick(now: since, idleSeconds: 4.9))
        XCTAssertFalse(p.tick(now: since + 14.9, idleSeconds: 0))
        XCTAssertTrue(p.tick(now: since + 15, idleSeconds: 0))
    }

    /// An iPhone is silent for up to nine seconds about once a minute.
    func testAShortLimitDoesNotTurnABriefSilenceIntoALock() {
        var p = ProximityPolicy(threshold: -75, nearMargin: 6, lockWithin: 5)
        let t = feed(&p, -60, from: 0)
        XCTAssertFalse(p.tick(now: t + 29, idleSeconds: away))
        XCTAssertTrue(p.tick(now: t + 30, idleSeconds: 0))
        var instant = instantPolicy()
        feed(&instant, -60, from: 0)
        XCTAssertFalse(instant.tick(now: t + 29, idleSeconds: away))
    }

    func testLockDelaySteps() {
        XCTAssertEqual(LockDelay.steps, [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60])
        XCTAssertEqual(LockDelay.clamp(-4), LockDelay.instant)
        XCTAssertEqual(LockDelay.clamp(3), 5)
        XCTAssertEqual(LockDelay.clamp(13), 15)
        XCTAssertEqual(LockDelay.clamp(500), 60)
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
