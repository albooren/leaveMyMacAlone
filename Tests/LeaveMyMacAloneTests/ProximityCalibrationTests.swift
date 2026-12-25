import XCTest
@testable import LeaveMyMacAloneCore

final class ProximityCalibrationTests: XCTestCase {
    private func evaluate(_ desk: Int, _ spot: Int) -> ProximityCalibration.Result {
        ProximityCalibration.evaluate(desk: Array(repeating: desk, count: 5), spot: Array(repeating: spot, count: 5))
    }

    func testClearGap() {
        XCTAssertEqual(evaluate(-50, -80), .success(threshold: -77, nearMargin: 6))
    }

    /// The gap measured in the owner's office: about 8 dB.
    func testSameRoomGapNarrowsTheMargin() {
        XCTAssertEqual(evaluate(-53, -61), .success(threshold: -58, nearMargin: 2))
    }

    func testSixDecibelsIsTooClose() {
        XCTAssertEqual(evaluate(-60, -66), .tooClose)
        XCTAssertEqual(evaluate(-70, -60), .tooClose)
    }

    func testLostSignalIsNotEnough() {
        XCTAssertEqual(ProximityCalibration.evaluate(desk: [-50, -50, -50], spot: [-80, -80]), .notEnoughSamples)
        XCTAssertEqual(ProximityCalibration.evaluate(desk: [], spot: [-80, -80, -80]), .notEnoughSamples)
        XCTAssertEqual(ProximityCalibration.evaluate(desk: [-50, -50, -50], spot: [127, 127, -80, -80]), .notEnoughSamples)
    }

    func testDistanceLineRunsFromTheDeskOutwards() {
        XCTAssertEqual(ProximityThreshold.position(of: -40), 0)
        XCTAssertEqual(ProximityThreshold.position(of: -90), 1)
        XCTAssertEqual(ProximityThreshold.position(of: -20), 0)
        XCTAssertEqual(ProximityThreshold.position(of: -110), 1)
        for value in ProximityThreshold.range {
            XCTAssertEqual(ProximityThreshold.value(at: ProximityThreshold.position(of: value)), value)
        }
        XCTAssertEqual(ProximityThreshold.value(at: 3), -90)
    }

    /// Four decibels above the line is inside the normal wobble at a desk.
    func testTooCloseToTheDesk() {
        XCTAssertTrue(ProximityThreshold.isTooClose(-51, toDesk: -47))
        XCTAssertFalse(ProximityThreshold.isTooClose(-55, toDesk: -47))
    }

    /// Whatever it accepts must arm at the desk and lock at the spot.
    func testEverySuccessWorksAtBothPlaces() {
        for desk in -90 ... -30 {
            for spot in -100 ... -35 {
                guard case .success(let threshold, let margin) = evaluate(desk, spot) else { continue }
                XCTAssertTrue(ProximityThreshold.range.contains(threshold))
                var p = ProximityPolicy(threshold: threshold, nearMargin: margin)
                for i in 0..<5 { p.sample(desk, source: .connection, now: Double(i)) }
                XCTAssertEqual(p.state, .near, "\(desk)/\(spot)")
                for i in 5..<10 { p.sample(spot, source: .connection, now: Double(i)) }
                XCTAssertEqual(p.state, .leaving, "\(desk)/\(spot)")
            }
        }
    }
}
