import UIKit
import XCTest
@testable import Qingma

@MainActor
final class HorizontalScrollTests: XCTestCase {
    private func makeEditor(_ text: String) -> (CodeContainer, EditorController) {
        let document = EditorDocument(name: "Wide.txt", url: nil, data: Data(text.utf8),
                                      decoded: .init(text: text, encoding: .utf8, lineEnding: .lf))
        let controller = EditorController()
        let view = CodeContainer(document: document, controller: controller)
        view.frame = CGRect(x: 0, y: 64, width: 402, height: 260)
        view.backgroundColor = .white
        configure(view, wrap: false)
        return (view, controller)
    }

    private func configure(_ view: CodeContainer, wrap: Bool, size: Int = 15) {
        view.configure(fontSize: size, numbers: true, wrap: wrap, format: .plain, dark: false, autoIndent: true)
        view.layoutIfNeeded()
    }

    func testLineWiderThanDefaultTextKitProposalStaysOnOneRow() {
        let text = String(repeating: "0123456789", count: 120_000) + "END"
        let (view, _) = makeEditor(text)
        let editor = view.textView
        let manager = editor.layoutManager
        var range = NSRange()
        let line = manager.lineFragmentUsedRect(forGlyphAt: 0, effectiveRange: &range)
        XCTAssertEqual(range.length, text.utf16.count)
        XCTAssertGreaterThan(line.width, 10_000_000)
        XCTAssertGreaterThan(editor.contentSize.width, line.width)
    }

    func testHorizontalRangeAfterChangingFontAndWrapping() {
        let (view, _) = makeEditor("short\n" + String(repeating: "\t中文🌍 code  ", count: 100) + "\nend")
        let editor = view.textView
        let width = editor.contentSize.width
        XCTAssertGreaterThan(width, editor.bounds.width)
        configure(view, wrap: false, size: 24)
        XCTAssertGreaterThan(editor.contentSize.width, width)
        editor.contentOffset.x = editor.contentSize.width - editor.bounds.width
        configure(view, wrap: true)
        XCTAssertEqual(editor.contentOffset.x, 0, accuracy: 1)
        XCTAssertEqual(editor.contentSize.width, editor.bounds.width, accuracy: 1)
        configure(view, wrap: false)
        XCTAssertEqual(editor.contentSize.width, width, accuracy: 1)
    }

    func testScrollSearchAndEditAtEndOfLongLine() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let oldWindow = scene.keyWindow
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.overrideUserInterfaceStyle = .light
        window.makeKeyAndVisible()
        defer { window.isHidden = true; oldWindow?.makeKeyAndVisible() }

        let text = "BEGIN-- " + String(repeating: "12345678", count: 16_000) + " --END!!"
        let (view, controller) = makeEditor(text)
        root.view.addSubview(view)
        view.layoutIfNeeded()
        let editor = view.textView
        let extent = editor.contentSize.width - editor.bounds.width
        XCTAssertGreaterThan(extent, 1_000_000)
        for x in [extent / 2, extent] {
            editor.setContentOffset(CGPoint(x: x, y: 0), animated: false)
            editor.layoutIfNeeded()
            XCTAssertEqual(editor.contentOffset.x, x, accuracy: 1)
            try assertTextIsVisible(in: editor)
        }

        editor.contentOffset.x = 0
        controller.query = "END!!"
        controller.beginSearch()
        XCTAssertEqual(editor.selectedRange, (text as NSString).range(of: "END!!"))
        XCTAssertGreaterThan(editor.bounds.maxX, editor.contentSize.width - 20)
        controller.endSearch()
        editor.becomeFirstResponder()
        editor.selectedRange = NSRange(location: text.utf16.count, length: 0)
        controller.insert("ABCD")
        // UIKit may issue an animated scroll request after the keyboard opens.
        try await Task.sleep(for: .milliseconds(800))
        XCTAssertTrue(editor.text.hasSuffix("END!!ABCD"))
        XCTAssertTrue(editor.bounds.contains(editor.caretRect(for: editor.endOfDocument)))
        XCTAssertGreaterThan(editor.contentSize.width - editor.bounds.width, extent)

        controller.selectAll()
        XCTAssertEqual(editor.selectedRange, NSRange(location: 0, length: text.utf16.count + 4))
        controller.insert("OK")
        editor.layoutIfNeeded()
        XCTAssertEqual(editor.text, "OK")
        XCTAssertEqual(editor.contentSize.width, editor.bounds.width, accuracy: 1)
        XCTAssertEqual(editor.contentOffset.x, 0, accuracy: 1)
        controller.undo()
        editor.layoutIfNeeded()
        XCTAssertGreaterThan(editor.contentSize.width, extent)
    }

    // Increasing contentSize alone can leave a blank page past the first screen.
    private func assertTextIsVisible(in editor: UITextView) throws {
        let image = UIGraphicsImageRenderer(size: editor.bounds.size).image { _ in
            editor.drawHierarchy(in: CGRect(origin: .zero, size: editor.bounds.size), afterScreenUpdates: true)
        }
        let source = try XCTUnwrap(image.cgImage)
        let context = try XCTUnwrap(CGContext(data: nil, width: 100, height: 65, bitsPerComponent: 8, bytesPerRow: 100,
                                             space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        let rect = CGRect(x: 0, y: 0, width: 100, height: 65)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(rect)
        context.draw(source, in: rect)
        let pixels = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        XCTAssertGreaterThan((0..<6500).filter { pixels[$0] < 230 }.count, 80)
    }
}
