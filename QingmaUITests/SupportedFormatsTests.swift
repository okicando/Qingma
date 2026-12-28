import XCTest

@MainActor
final class SupportedFormatsTests: XCTestCase {
    func testExpandAndCollapseSupportedFormats() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let settings = app.buttons["home.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()

        let elements = app.descendants(matching: .any)
        let row = elements.matching(identifier: "settings.formats").firstMatch
        let plain = elements.matching(NSPredicate(format: "label CONTAINS '纯文本' AND label CONTAINS '.txt'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        if !row.isHittable { app.swipeUp() }
        XCTAssertTrue(row.label.contains("19") || (row.value as? String)?.contains("19") == true)
        XCTAssertFalse(plain.exists)
        capture("FormatsCollapsed")

        let count = CGVector(dx: 0.86, dy: 0.5)
        row.coordinate(withNormalizedOffset: count).tap()
        XCTAssertTrue(plain.waitForExistence(timeout: 5))
        XCTAssertTrue(plain.isHittable)
        capture("FormatsExpanded")
        row.coordinate(withNormalizedOffset: count).tap()
        XCTAssertTrue(plain.waitForNonExistence(timeout: 5))

        row.tap()
        XCTAssertTrue(plain.waitForExistence(timeout: 5))
        let go = elements.matching(NSPredicate(format: "label CONTAINS 'Go' AND label CONTAINS '.go'")).firstMatch
        for _ in 0..<4 {
            if go.exists && go.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(go.isHittable)
        capture("FormatsEnd")
        app.buttons["完成"].tap()
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
