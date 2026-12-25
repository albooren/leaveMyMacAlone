import XCTest

/// Panel texts are Turkish keys; one missing from en.lproj shows Turkish to English users.
final class PanelLocalizationTests: XCTestCase {
    func testEveryPanelTextHasAnEnglishTranslation() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let table = root.appendingPathComponent("Resources/en.lproj/Localizable.strings")
        let english = try XCTUnwrap(NSDictionary(contentsOf: table) as? [String: String])
        let sources = root.appendingPathComponent("Sources/LeaveMyMacAlone")
        let files = ["SettingsView", "PanelPreview", "PanelPages", "PanelIconPage", "PanelShortcutPage",
                     "PanelProximityPage", "PanelComponents", "StatusBarIcon"]
        // A literal starting with a letter, passed as text or a label or returned as one.
        let pattern = try NSRegularExpression(
            pattern: #"(?:Text\(|GroupLabel\(|title: |label: |subtitle: |info: |placeholder: |return |\.help\(|accessibilityLabel\(|TextField\(|Toggle\(|Picker\(|Button\(|NSLocalizedString\()"([^"\\]*\p{L}[^"\\]*)""#)
        var found = 0
        for file in files {
            let text = try String(contentsOf: sources.appendingPathComponent("\(file).swift"), encoding: .utf8)
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                let key = String(text[Range(match.range(at: 1), in: text)!])
                found += 1
                XCTAssertNotNil(english[key], "\(file): \"\(key)\"")
            }
        }
        XCTAssertGreaterThan(found, 40)
    }
}
