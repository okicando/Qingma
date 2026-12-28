import UIKit
import XCTest
@testable import Qingma

@MainActor
final class LongSelectionTests: XCTestCase {
    func testSelectAllAcrossSixtyThousandLines() async throws {
        let text = (0..<60_000).map { String(format: "%05d", $0) + "  轻码测试 🌍 Abcdef 123456" }
            .joined(separator: "\n")
        try await checkSelection(in: text)
    }

    func testSelectAllInOneLongWrappedLine() async throws {
        try await checkSelection(in: String(repeating: "12345  a", count: 16_000))
    }

    private func checkSelection(in text: String) async throws {
        // A real key window is required for UIKit to draw the selection and its handles.
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let oldWindow = scene.keyWindow
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.overrideUserInterfaceStyle = .light
        window.makeKeyAndVisible()
        defer { window.isHidden = true; oldWindow?.makeKeyAndVisible() }

        let doc = EditorDocument(name: "Long.txt", url: nil, data: Data(text.utf8),
                                 decoded: .init(text: text, encoding: .utf8, lineEnding: .lf))
        let controller = EditorController()
        let container = CodeContainer(document: doc, controller: controller)
        container.frame = CGRect(x: 0, y: 64, width: 402, height: 330)
        container.backgroundColor = .white
        root.view.addSubview(container)
        container.configure(fontSize: 15, numbers: true, wrap: true, format: .plain, dark: false, autoIndent: true)
        container.layoutIfNeeded()
        let editor = container.textView
        editor.tintColor = .systemBlue
        let length = text.utf16.count
        controller.selectAll()

        for offset in [length / 2, length - 1, 0] {
            try await reveal(offset, in: editor)
            XCTAssertEqual(editor.selectedRange, NSRange(location: 0, length: length))
            let image = UIGraphicsImageRenderer(bounds: container.bounds).image { _ in
                container.drawHierarchy(in: container.bounds, afterScreenUpdates: true)
            }
            let capture = XCTAttachment(image: image)
            capture.name = "scroll-\(length)-\(offset)"
            add(capture)
            let font = try XCTUnwrap(editor.font)
            let column = ("000000" as NSString).size(withAttributes: [.font: font]).width
            try assertBlueBackground(image, x: editor.frame.minX + editor.textContainerInset.left + column)
        }

        controller.insert("A")
        XCTAssertEqual(editor.text, "A")
        controller.undo()
        XCTAssertTrue(editor.text == text)
    }

    private func reveal(_ offset: Int, in editor: UITextView) async throws {
        let target = NSRange(location: offset, length: 1)
        let layout = editor.layoutManager
        layout.ensureLayout(forCharacterRange: target)
        // The first jump may race UIKit's automatic scroll when the keyboard opens.
        for _ in 0..<3 {
            editor.scrollRangeToVisible(target)
            try await Task.sleep(for: .milliseconds(450))
            let inset = editor.textContainerInset
            let viewport = editor.bounds.offsetBy(dx: -inset.left, dy: -inset.top)
            let glyphs = layout.glyphRange(forBoundingRect: viewport, in: editor.textContainer)
            let visible = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            if NSLocationInRange(offset, visible) { return }
        }
        XCTFail("The editor never reached UTF-16 offset \(offset)")
    }

    // A correct selectedRange alone doesn't prove that the screen has been painted.
    // Sample a vertical strip inside the text, excluding the top and bottom margins.
    private func assertBlueBackground(_ image: UIImage, x: CGFloat) throws {
        let strip = CGRect(x: x, y: 25, width: 1, height: image.size.height - 80)
        let source = try XCTUnwrap(image.cgImage?.cropping(to: strip.applying(.init(scaleX: image.scale, y: image.scale))))
        let context = try XCTUnwrap(CGContext(data: nil, width: 1, height: source.height, bitsPerComponent: 8,
                                             bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(source, in: CGRect(x: 0, y: 0, width: 1, height: source.height))
        let pixels = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        let tinted = (0..<source.height).filter { Int(pixels[4 * $0 + 2]) - Int(pixels[4 * $0]) > 15 }
        XCTAssertEqual(tinted.count, source.height, "Selection background has gaps at x = \(x)")
    }
}
