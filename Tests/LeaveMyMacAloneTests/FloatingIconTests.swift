import XCTest
@testable import LeaveMyMacAlone
@testable import LeaveMyMacAloneCore

final class BounceMathTests: XCTestCase {
    func testStartsAtPhase() {
        XCTAssertEqual(BounceMath.position(elapsed: 0, speed: 100, travel: 300, phase: 50), 50, accuracy: 0.001)
    }

    func testMovesForwardUntilTheEdge() {
        XCTAssertEqual(BounceMath.position(elapsed: 2, speed: 100, travel: 300, phase: 0), 200, accuracy: 0.001)
        XCTAssertEqual(BounceMath.position(elapsed: 3, speed: 100, travel: 300, phase: 0), 300, accuracy: 0.001)
    }

    func testReflectsOffTheFarEdge() {
        XCTAssertEqual(BounceMath.position(elapsed: 4, speed: 100, travel: 300, phase: 0), 200, accuracy: 0.001)
    }

    func testReflectsOffTheNearEdgeAndRepeats() {
        XCTAssertEqual(BounceMath.position(elapsed: 6, speed: 100, travel: 300, phase: 0), 0, accuracy: 0.001)
        XCTAssertEqual(BounceMath.position(elapsed: 7, speed: 100, travel: 300, phase: 0), 100, accuracy: 0.001)
    }

    func testStaysInsideTravelForLongRuns() {
        for second in stride(from: 0.0, through: 36_000, by: 137.3) {
            let p = BounceMath.position(elapsed: second, speed: 173, travel: 1180, phase: 411)
            XCTAssertTrue((0...1180).contains(p), "\(p) at \(second)s")
        }
    }

    func testZeroTravelPinsToZero() {
        XCTAssertEqual(BounceMath.position(elapsed: 5, speed: 100, travel: 0, phase: 0), 0)
    }
}

final class IconFitTests: XCTestCase {
    /// A wide image (the 313×138 DVD logo) fills the box's width, not its height,
    /// so it must bounce off the screen's top and bottom with its own height.
    func testWideImageFitsToTheBoxWidth() {
        let fit = IconFit.size(width: 313, height: 138, box: 144)
        XCTAssertEqual(fit.width, 144, accuracy: 0.001)
        XCTAssertEqual(fit.height, 144 * 138 / 313, accuracy: 0.001)
    }

    func testTallImageFitsToTheBoxHeight() {
        let fit = IconFit.size(width: 100, height: 400, box: 200)
        XCTAssertEqual(fit.width, 50, accuracy: 0.001)
        XCTAssertEqual(fit.height, 200, accuracy: 0.001)
    }

    func testSquareImageFillsTheBox() {
        let fit = IconFit.size(width: 64, height: 64, box: 104)
        XCTAssertEqual(fit.width, 104, accuracy: 0.001)
        XCTAssertEqual(fit.height, 104, accuracy: 0.001)
    }

    func testDegenerateImageCollapsesToZero() {
        let fit = IconFit.size(width: 0, height: 50, box: 144)
        XCTAssertEqual(fit.width, 0)
        XCTAssertEqual(fit.height, 0)
    }
}

final class ReturnTimeStepsTests: XCTestCase {
    func testStepsUpAndDown() {
        XCTAssertEqual(ReturnTimeSteps.next(after: 30), 45)
        XCTAssertEqual(ReturnTimeSteps.previous(before: 30), 15)
        XCTAssertEqual(ReturnTimeSteps.next(after: 60), 90)
    }

    func testClampsAtTheEnds() {
        XCTAssertEqual(ReturnTimeSteps.previous(before: 15), 15)
        XCTAssertEqual(ReturnTimeSteps.next(after: 240), 240)
    }

    func testOffGridValueSnapsToNeighbour() {
        XCTAssertEqual(ReturnTimeSteps.next(after: 50), 60)
        XCTAssertEqual(ReturnTimeSteps.previous(before: 50), 45)
    }

    func testParsesTypedMinutes() {
        XCTAssertEqual(ReturnTimeSteps.parseDuration("50"), 50)
        XCTAssertEqual(ReturnTimeSteps.parseDuration(" 5 "), 5)
    }

    func testParsesHoursColonMinutes() {
        XCTAssertEqual(ReturnTimeSteps.parseDuration("1:30"), 90)
        XCTAssertEqual(ReturnTimeSteps.parseDuration("2.15"), 135)
        XCTAssertEqual(ReturnTimeSteps.parseDuration("0:45"), 45)
    }

    func testRejectsInvalidOrOutOfRangeDurations() {
        XCTAssertNil(ReturnTimeSteps.parseDuration(""))
        XCTAssertNil(ReturnTimeSteps.parseDuration("abc"))
        XCTAssertNil(ReturnTimeSteps.parseDuration("0"))
        XCTAssertNil(ReturnTimeSteps.parseDuration("1:75"))
        XCTAssertNil(ReturnTimeSteps.parseDuration("13:00"))   // over 12 hours
        XCTAssertNil(ReturnTimeSteps.parseDuration("-5"))
    }

    func testSplitsIntoHoursAndMinutes() {
        XCTAssertTrue(ReturnTimeSteps.split(90) == (1, 30))
        XCTAssertTrue(ReturnTimeSteps.split(45) == (0, 45))
        XCTAssertTrue(ReturnTimeSteps.split(120) == (2, 0))
    }
}

final class EmojiCatalogTests: XCTestCase {
    func testContainsCommonEmoji() {
        for emoji in ["😀", "🍔", "🐱", "🚀", "☕", "❤️", "🦄"] {
            XCTAssertTrue(EmojiCatalog.all.contains(emoji), emoji)
        }
    }

    func testFacesComeFirst() {
        XCTAssertEqual(EmojiCatalog.all.first, "😀")
    }

    func testExcludesNonStandaloneScalars() {
        XCTAssertFalse(EmojiCatalog.all.contains("🇹"))   // regional indicator
        XCTAssertFalse(EmojiCatalog.all.contains("🏽"))   // skin-tone modifier
    }

    func testHasNoDuplicatesAndIsLarge() {
        XCTAssertEqual(Set(EmojiCatalog.all).count, EmojiCatalog.all.count)
        XCTAssertGreaterThan(EmojiCatalog.all.count, 1000)
    }

    func testSearchesByName() {
        XCTAssertTrue(EmojiCatalog.search("cat").contains("🐱"))
        XCTAssertTrue(EmojiCatalog.search("  HAMBURGER ").contains("🍔"))
        XCTAssertFalse(EmojiCatalog.search("hamburger").contains("😀"))
    }

    func testEmptySearchReturnsEverything() {
        XCTAssertEqual(EmojiCatalog.search("").count, EmojiCatalog.all.count)
    }
}

final class BounceContinuityTests: XCTestCase {
    /// Dragging a slider must not make the icon jump.
    func testChangingTheSpeedKeepsThePlaceAndDirection() {
        for elapsed in [0.0, 1.3, 2.9, 7.7, 40] {
            let phase = BounceMath.rebasedPhase(elapsed: elapsed, speed: 130, phase: 411, travel: 300, newTravel: 300)
            let before = BounceMath.position(elapsed: elapsed, speed: 130, travel: 300, phase: 411)
            XCTAssertEqual(BounceMath.position(elapsed: 0, speed: 390, travel: 300, phase: phase), before, accuracy: 0.001)
            let ahead = BounceMath.position(elapsed: elapsed + 0.01, speed: 130, travel: 300, phase: 411)
            XCTAssertEqual(BounceMath.position(elapsed: 0.01, speed: 130, travel: 300, phase: phase), ahead, accuracy: 0.001)
        }
    }

    /// A bigger icon has less room: it stays at the same share of the way across.
    func testChangingTheSizeKeepsTheShareOfTheWay() {
        let phase = BounceMath.rebasedPhase(elapsed: 5, speed: 130, phase: 411, travel: 300, newTravel: 200)
        let before = BounceMath.position(elapsed: 5, speed: 130, travel: 300, phase: 411)
        XCTAssertEqual(BounceMath.position(elapsed: 0, speed: 130, travel: 200, phase: phase), before * 2 / 3, accuracy: 0.001)
    }

    func testNoRoomToMove() {
        XCTAssertEqual(BounceMath.rebasedPhase(elapsed: 5, speed: 130, phase: 411, travel: 0, newTravel: 200), 0)
        XCTAssertEqual(BounceMath.rebasedPhase(elapsed: 5, speed: 130, phase: 411, travel: 300, newTravel: 0), 0)
    }
}

final class FloatingIconScaleTests: XCTestCase {
    func testHundredPercentIsTheUsualSizeAndSpeed() {
        XCTAssertEqual(FloatingIconSize.lockScreenPoints(100), 288)
        XCTAssertEqual(FloatingIconSize.lockScreenPoints(175), 504)
        XCTAssertEqual(FloatingIconSpeed.lockScreenPointsPerSecond(100), 130)
        XCTAssertEqual(FloatingIconSpeed.lockScreenPointsPerSecond(300), 390)
    }

    func testValuesStayInRangeInStepsOfFive() {
        XCTAssertEqual(FloatingIconSize.clamp(0), 35)
        XCTAssertEqual(FloatingIconSize.clamp(999), 175)
        XCTAssertEqual(FloatingIconSize.clamp(98), 100)
        XCTAssertEqual(FloatingIconSpeed.clamp(0), 25)
        XCTAssertEqual(FloatingIconSpeed.clamp(999), 300)
        XCTAssertEqual(FloatingIconSpeed.clamp(142), 140)
    }

    func testPreviewIsAScaledDownLockScreen() {
        for percent in [35, 100, 175] {
            XCTAssertLessThan(FloatingIconSize.previewPoints(percent), FloatingIconSize.lockScreenPoints(percent))
            XCTAssertGreaterThanOrEqual(FloatingIconSize.previewPoints(percent), 12)
        }
    }
}

@MainActor
final class FloatingIconSettingsTests: XCTestCase {
    func testSizeAndSpeedAreRemembered() {
        let defaults = InMemoryDefaults()
        let store = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(store.floatingSize, 100)
        XCTAssertEqual(store.floatingSpeed, 100)
        store.floatingSize = 140
        store.floatingSpeed = 200
        let again = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(again.floatingSize, 140)
        XCTAssertEqual(again.floatingSpeed, 200)
    }

    /// Up to 1.4.0 the size was one of three names.
    func testSizeFromAnOlderVersionIsKept() {
        for (name, percent) in [("small", 70), ("medium", 100), ("large", 140), ("nonsense", 100)] {
            let defaults = InMemoryDefaults()
            defaults.set(name, forKey: "floatingIconSize")
            XCTAssertEqual(AppSettingsStore(defaults: defaults).floatingSize, percent, name)
        }
    }

    /// Opening the picture tab without a picture must not take the current icon away.
    func testTabsChangeTheIconOnlyWhenThereIsOneToShow() {
        XCTAssertEqual(IconPage.kind(for: .image, hasImage: false, current: .emoji), .emoji)
        XCTAssertEqual(IconPage.kind(for: .image, hasImage: true, current: .emoji), .image)
        XCTAssertEqual(IconPage.kind(for: .emoji, hasImage: false, current: .none), .emoji)
        XCTAssertEqual(IconPage.kind(for: .none, hasImage: true, current: .image), .none)
    }

    func testChosenEmojiComesFirstAndNothingRepeats() {
        let list = IconPage.emojis(first: "🧠")
        XCTAssertEqual(Array(list.prefix(3)), ["🧠", "☕", "🍔"])
        XCTAssertEqual(Set(list).count, list.count)
        XCTAssertEqual(Set(list), Set(EmojiCatalog.all).union(IconPage.presetEmojis))
    }
}
