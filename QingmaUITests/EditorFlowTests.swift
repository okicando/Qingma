import XCTest

@MainActor
final class EditorFlowTests: XCTestCase {
    func testCreateSaveDiscardAndReplacePythonFile() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let filename = "test_\(UUID().uuidString.prefix(8).lowercased()).py"
        let editor = app.textViews["editor.text"]
        let original = "print(42)"

        tap(app.buttons["home.new"])
        let name = app.textFields["name.input"]
        tap(name)
        name.typeText(filename)
        tap(app.buttons["name.create"])

        tap(editor)
        editor.typeText(original)
        expectValue(original, in: editor)
        tap(app.buttons["editor.save"])
        tap(app.buttons["editor.back"])

        tap(app.buttons["本机文件"])
        openRow(filename, in: app)
        expectValue(original, in: editor)
        tap(editor)
        editor.typeText("x")
        tap(app.buttons["editor.back"])
        tap(app.buttons["放弃更改"].firstMatch)

        openRow(filename, in: app)
        expectValue(original, in: editor)
        tap(app.buttons["editor.find"])
        let search = app.textFields["search.input"]
        tap(search)
        search.typeText("42")
        tap(app.buttons["search.expand"])
        let replacement = app.textFields["search.replacement"]
        tap(replacement)
        replacement.typeText("123")
        tap(app.buttons["search.all"])
        expectValue("print(123)", in: editor)
        tap(app.buttons["完成"])
        tap(editor)
        tap(app.buttons["撤销"])
        expectValue(original, in: editor)
        tap(app.buttons["重做"])
        expectValue("print(123)", in: editor)
        tap(app.buttons["editor.back"])
        tap(app.buttons["放弃更改"].firstMatch)
    }

    func testSelectAllReplacesEntireDocumentAndUndoes() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        tap(app.buttons["示例文件"])
        tap(app.buttons["hello.py"])

        let editor = app.textViews["editor.text"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        let original = try XCTUnwrap(editor.value as? String)
        XCTAssertTrue(original.contains("你好"))
        let selectAll = app.buttons["editor.selectAll"]
        let save = app.buttons["editor.save"]
        XCTAssertLessThanOrEqual(selectAll.frame.maxX, save.frame.minX)
        XCTAssertEqual(selectAll.frame.midY, save.frame.midY, accuracy: 3)

        tap(selectAll)
        screenshot("SelectAll")
        editor.typeText("1")
        expectValue("1", in: editor)
        tap(app.buttons["撤销"])
        expectValue(original, in: editor)

        tap(app.buttons["editor.find"])
        tap(app.textFields["search.input"])
        tap(selectAll)
        editor.typeText("2")
        expectValue("2", in: editor)
        tap(app.buttons["撤销"])
        expectValue(original, in: editor)
        tap(app.buttons["editor.back"])
    }

    func testDraftSurvivesBackgroundTermination() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        tap(app.buttons["示例文件"])
        tap(app.buttons["settings.json"])
        let editor = app.textViews["editor.text"]
        tap(editor)
        editor.typeText("draft")
        let snapshot = editor.value as? String
        XCTAssertTrue(snapshot?.contains("draft") == true)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
        app.terminate()
        app.launch()
        expectValue(snapshot ?? "", in: editor)
        tap(app.buttons["editor.back"])
        tap(app.buttons["放弃更改"].firstMatch)
        XCTAssertTrue(app.buttons["home.new"].waitForExistence(timeout: 5))
    }

    func testBrowseExamples() {
        let app = XCUIApplication()
        app.launch()
        tap(app.buttons["示例文件"])
        screenshot("Library")
        tap(app.buttons["hello.py"])
        let editor = app.textViews["editor.text"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertTrue((editor.value as? String)?.contains("def hello") == true)
        screenshot("Python")
        tap(editor)
        screenshot("Keyboard")
        tap(app.buttons["editor.back"])
        tap(app.buttons["settings.json"])
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertTrue((editor.value as? String)?.contains("fontSize") == true)
        screenshot("JSON")
    }

    private func screenshot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.6)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openRow(_ filename: String, in app: XCUIApplication) {
        XCTAssertTrue(app.buttons["home.new"].waitForExistence(timeout: 8))
        let row = NSPredicate(format: "label CONTAINS %@ AND elementType IN %@", filename,
                              [XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.staticText.rawValue])
        tap(app.descendants(matching: .any).matching(row).firstMatch)
    }

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        if element.exists && element.isHittable && element.isEnabled { element.tap(); return }
        XCTAssertTrue(element.waitForExistence(timeout: 8), "未找到 \(element)", file: file, line: line)
        let ready = NSPredicate(format: "hittable == true AND enabled == true")
        let condition = XCTNSPredicateExpectation(predicate: ready, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [condition], timeout: 5), .completed,
                       "无法点击 \(element)", file: file, line: line)
        element.tap()
    }

    private func expectValue(_ text: String, in editor: XCUIElement,
                             file: StaticString = #filePath, line: UInt = #line) {
        if editor.exists, (editor.value as? String) == text { return }
        XCTAssertTrue(editor.waitForExistence(timeout: 8), file: file, line: line)
        let condition = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text),
                                                  object: editor)
        XCTAssertEqual(XCTWaiter.wait(for: [condition], timeout: 5), .completed,
                       "期望 \(text)，实际为 \(editor.value as? String ?? "空")", file: file, line: line)
    }
}
