import UIKit
import XCTest
@testable import Qingma

@MainActor
final class FastScrollTests: XCTestCase {
    private func makeEditor() -> UITextView {
        let view = UITextView(usingTextLayoutManager: false)
        view.frame = CGRect(x: 44, y: 0, width: 340, height: 600)
        view.textContainer.widthTracksTextView = false
        view.contentSize = CGSize(width: 2_340, height: 10_600)
        return view
    }

    func testFastFlickOnlyAcceleratesItsPrimaryAxis() {
        let editor = makeEditor()
        let bar = EditorFastScrollBar(editor: editor)
        var target = CGPoint(x: 10, y: 500)
        bar.willEndDragging(velocity: CGPoint(x: 0.1, y: 0.4), target: &target)
        XCTAssertTrue(bar.isHidden)
        XCTAssertEqual(target, CGPoint(x: 10, y: 500))

        bar.willEndDragging(velocity: CGPoint(x: 0.1, y: 2.5), target: &target)
        XCTAssertFalse(bar.isHidden)
        XCTAssertEqual(target, CGPoint(x: 10, y: 1250))
        XCTAssertEqual(bar.frame.maxX, editor.frame.maxX)
        XCTAssertFalse(editor.showsVerticalScrollIndicator)
        editor.contentOffset.y = 5_000
        bar.updatePosition()
        XCTAssertEqual(bar.center.y, editor.frame.midY, accuracy: 1)
        bar.accessibilityIncrement()
        XCTAssertEqual(editor.contentOffset.y, 6_000, accuracy: 1)
        XCTAssertEqual(editor.selectedRange, NSRange(location: 0, length: 0))
    }

    func testHorizontalScrollClampsAndHidesWhenWrapping() {
        let editor = makeEditor()
        let bar = EditorFastScrollBar(editor: editor)
        var target = CGPoint(x: 1_900, y: 50)
        bar.willEndDragging(velocity: CGPoint(x: 2, y: 0.1), target: &target)
        XCTAssertEqual(target, CGPoint(x: 2_000, y: 50))
        XCTAssertEqual(bar.frame.maxY, editor.frame.maxY)
        editor.contentOffset.x = 1_000
        bar.updatePosition()
        XCTAssertEqual(bar.center.x, editor.frame.midX, accuracy: 1)
        target.x = 10
        bar.willEndDragging(velocity: CGPoint(x: -2, y: 0), target: &target)
        XCTAssertEqual(target.x, 0)
        editor.textContainer.widthTracksTextView = true
        bar.updatePosition()
        XCTAssertTrue(bar.isHidden)
        bar.willEndDragging(velocity: CGPoint(x: 3, y: 0), target: &target)
        XCTAssertTrue(bar.isHidden)
    }

    func testShortDocumentDoesNotShowBar() {
        let editor = makeEditor()
        editor.contentSize = editor.bounds.size
        let bar = EditorFastScrollBar(editor: editor)
        var target = CGPoint.zero
        bar.willEndDragging(velocity: CGPoint(x: 0, y: -3), target: &target)
        XCTAssertTrue(bar.isHidden)
        XCTAssertEqual(target, .zero)
    }
}
