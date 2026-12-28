import XCTest

@MainActor
final class ThemeTests: XCTestCase {
    func testRepeatedSwitchesWhileSettingsIsPresented() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let settings = app.buttons["home.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()

        let control = app.segmentedControls.firstMatch
        let form = app.collectionViews.firstMatch
        XCTAssertTrue(control.waitForExistence(timeout: 5))
        XCTAssertTrue(form.waitForExistence(timeout: 5))
        let original = try XCTUnwrap(["跟随系统", "浅色", "深色"].first { control.buttons[$0].isSelected })
        let initialIsDark = try isDark(form)

        func switchTheme(_ mode: String, dark: Bool) throws {
            control.buttons[mode].tap()
            let deadline = Date().addingTimeInterval(2)
            var actual = try isDark(form)
            while actual != dark && Date() < deadline {
                actual = try isDark(form)
            }
            XCTAssertEqual(actual, dark, "设置页没有切换为\(mode)")
        }

        let opposite = initialIsDark ? "浅色" : "深色"
        let matching = initialIsDark ? "深色" : "浅色"
        try switchTheme(opposite, dark: !initialIsDark)
        try switchTheme(matching, dark: initialIsDark)
        try switchTheme(opposite, dark: !initialIsDark)
        try switchTheme(original, dark: initialIsDark)
        app.buttons["完成"].tap()

        app.buttons["示例文件"].tap()
        app.buttons["hello.py"].tap()
        app.buttons["editor.more"].tap()
        app.buttons["编辑器设置"].tap()
        XCTAssertTrue(control.waitForExistence(timeout: 5))
        XCTAssertTrue(control.buttons[original].isSelected)
        try switchTheme(opposite, dark: !initialIsDark)
        try switchTheme(original, dark: initialIsDark)
        app.buttons["完成"].tap()
        XCTAssertTrue(app.textViews["editor.text"].waitForExistence(timeout: 5))
        XCTAssertEqual(try isDark(app.textViews["editor.text"]), initialIsDark)
    }

    // Check the rendered form. The segmented control can change even when the sheet stays the old color.
    private func isDark(_ element: XCUIElement) throws -> Bool {
        let image = try XCTUnwrap(element.screenshot().image.cgImage)
        var level: UInt8 = 0
        try withUnsafeMutableBytes(of: &level) { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: 1, height: 1,
                bitsPerComponent: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return level < 128
    }
}
