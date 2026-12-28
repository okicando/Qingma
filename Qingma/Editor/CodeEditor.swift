import SwiftUI
import UIKit

struct CodeEditor: UIViewRepresentable {
    let document: EditorDocument
    let controller: EditorController
    let focusOnLoad: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    private var options = EditorPreferences()

    init(document: EditorDocument, controller: EditorController, focusOnLoad: Bool) {
        self.document = document
        self.controller = controller
        self.focusOnLoad = focusOnLoad
    }

    func makeUIView(context: Context) -> CodeContainer {
        let container = CodeContainer(document: document, controller: controller)
        if focusOnLoad {
            DispatchQueue.main.async { container.textView.becomeFirstResponder() }
        }
        return container
    }

    func updateUIView(_ view: CodeContainer, context: Context) {
        if view.textView.isEditable != isEnabled { view.textView.isEditable = isEnabled }
        view.configure(fontSize: options.fontSize, numbers: options.showNumbers, wrap: options.wordWrap,
                       format: options.highlight ? document.format : .plain, dark: colorScheme == .dark,
                       autoIndent: options.autoIndent)
    }
}

/// A stationary gutter sits beside a horizontally or vertically scrolling TextKit view.
@MainActor
final class CodeContainer: UIView, UITextViewDelegate {
    let textView: EditorTextView = {
        let storage = NSTextStorage()
        let manager = NSLayoutManager()
        storage.addLayoutManager(manager)
        let container = CodeTextContainer(size: .zero)
        manager.addTextContainer(container)
        return EditorTextView(frame: .zero, textContainer: container)
    }()
    private let gutter = LineGutter()
    private lazy var fastScroll = EditorFastScrollBar(editor: textView)
    private let document: EditorDocument
    private let controller: EditorController
    private(set) var lines: LineIndex
    private var fontSize = 0
    private var tabWidth: CGFloat { CGFloat(fontSize) * 2.4 }
    private var format: TextFormat = .plain
    private var dark = false
    private var wrap = true
    private var autoIndent = true
    private var isStyling = false
    private var highlightTask: Task<Void, Never>?
    private var previousRange: NSRange?

    init(document: EditorDocument, controller: EditorController) {
        self.document = document
        self.controller = controller
        lines = LineIndex(document.text)
        super.init(frame: .zero)
        controller.view = self
        textView.backgroundColor = .clear
        textView.isOpaque = false
        textView.accessibilityIdentifier = "editor.text"
        textView.accessibilityLabel = "文本编辑区"
        textView.textContainerInset = .init(top: 17, left: 12, bottom: 45, right: 14)
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainer.widthTracksTextView = true
        textView.showsHorizontalScrollIndicator = false
        textView.autocapitalizationType = .none
        textView.autocorrectionType = .no
        textView.spellCheckingType = .no
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.smartInsertDeleteType = .no
        textView.keyboardDismissMode = .interactive
        textView.alwaysBounceVertical = true
        textView.contentInsetAdjustmentBehavior = .never
        textView.layoutManager.allowsNonContiguousLayout = true
        textView.text = document.text
        textView.selectedRange = NSRange(location: 0, length: 0)
        textView.delegate = self
        addSubview(textView)
        gutter.editor = self
        gutter.backgroundColor = .clear
        gutter.isUserInteractionEnabled = false
        addSubview(gutter)
        addSubview(fastScroll)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(fontSize: Int, numbers: Bool, wrap: Bool, format: TextFormat, dark: Bool, autoIndent: Bool) {
        let recolor = self.format != format || self.dark != dark || self.fontSize != fontSize
        let resizing = self.wrap != wrap || self.fontSize != fontSize || gutter.isHidden == numbers
        self.format = format
        self.dark = dark
        self.autoIndent = autoIndent
        gutter.isHidden = !numbers
        if self.fontSize != fontSize {
            self.fontSize = fontSize
            let font = UIFont.monospacedSystemFont(ofSize: CGFloat(fontSize), weight: .regular)
            let style = NSMutableParagraphStyle()
            style.lineSpacing = round(CGFloat(fontSize) * 0.32)
            style.defaultTabInterval = tabWidth
            style.tabStops = []
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: style]
            isStyling = true
            textView.font = font
            textView.textStorage.addAttributes(attrs, range: NSRange(location: 0, length: textView.textStorage.length))
            textView.typingAttributes = attrs
            isStyling = false
        }
        if self.wrap != wrap {
            self.wrap = wrap
            textView.textContainer.widthTracksTextView = wrap
            textView.showsHorizontalScrollIndicator = !wrap
            if wrap { textView.contentOffset.x = 0 }
        }
        if resizing { setNeedsLayout() }
        if recolor { applyColors() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = gutter.isHidden ? 0 : max(42, CGFloat(String(lines.starts.count).count) * numberFont.pointSize * 0.62 + 18)
        gutter.frame = CGRect(x: 0, y: 0, width: width, height: bounds.height)
        textView.frame = CGRect(x: width, y: 0, width: max(0, bounds.width - width), height: bounds.height)
        let insets = textView.textContainerInset
        let available = max(1, textView.bounds.width - insets.left - insets.right)
        // Reserve enough layout space even for a file of tabs. The scroll range
        // is based on the actual glyph positions in EditorTextView.
        let lineWidth = wrap ? available : CGFloat(DocumentIO.byteLimit) * ceil(tabWidth)
        if textView.textContainer.size.width != lineWidth {
            textView.textContainer.size = CGSize(width: lineWidth, height: .greatestFiniteMagnitude)
        }
        gutter.setNeedsDisplay()
        fastScroll.updatePosition()
    }

    var numberFont: UIFont {
        .monospacedSystemFont(ofSize: max(10, CGFloat(fontSize) - 2), weight: .regular)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        gutter.setNeedsDisplay()
        fastScroll.didScroll()
    }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                   targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        fastScroll.willEndDragging(velocity: velocity, target: &targetContentOffset.pointee)
    }

    func textViewDidBeginEditing(_ textView: UITextView) {
        controller.editing = true
        if controller.finding { controller.endSearch() }
        controller.updatePosition()
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        controller.editing = false
        if textView.markedTextRange == nil { scheduleColors() }
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
        guard !isStyling else { return }
        if !wrap { self.textView.refreshOverflow() }
        gutter.setNeedsDisplay()
        // TextKit may move the selection before notifying us about a deletion.
        DispatchQueue.main.async { [weak self] in self?.controller.updatePosition() }
    }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        if text.utf8.contains(13), textView.markedTextRange == nil {
            let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
            replace(range, with: normalized)
            return false
        }
        if autoIndent && text == "\n" && textView.markedTextRange == nil {
            let prefix = TextTools.leadingSpace(in: textView.textStorage.string as NSString, before: range.location)
            if !prefix.isEmpty {
                replace(range, with: "\n" + prefix)
                return false
            }
        }
        return true
    }

    func commitInput() {
        guard textView.markedTextRange != nil else { return }
        textView.unmarkText()
        if !TextTools.identical(document.text, textView.text) { textViewDidChange(textView) }
    }

    func replace(_ range: NSRange, with replacement: String) {
        guard let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
              let end = textView.position(from: start, offset: range.length),
              let selection = textView.textRange(from: start, to: end) else { return }
        textView.replace(selection, withText: replacement)
        textView.selectedRange = NSRange(location: range.location + replacement.utf16.count, length: 0)
        if !TextTools.identical(document.text, textView.text) { textViewDidChange(textView) }
    }

    func textViewDidChange(_ textView: UITextView) {
        guard !isStyling else { return }
        let text = textView.text ?? ""
        document.text = text
        let oldDigits = String(lines.starts.count).count
        lines = LineIndex(text)
        if String(lines.starts.count).count != oldDigits { setNeedsLayout() }
        controller.updatePosition()
        if controller.finding { controller.search(select: false) }
        if !wrap { self.textView.refreshOverflow() }
        gutter.setNeedsDisplay()
        scheduleColors()
    }

    private func scheduleColors() {
        highlightTask?.cancel()
        guard textView.markedTextRange == nil, textView.textStorage.length <= 120_000 else { return }
        highlightTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(110))
            if !Task.isCancelled { self?.applyColors() }
        }
    }

    private func applyColors() {
        guard textView.markedTextRange == nil else { return }
        isStyling = true
        defer { isStyling = false }
        SyntaxHighlighter.apply(to: textView.textStorage, format: format, dark: dark)
        textView.typingAttributes[.foregroundColor] = SyntaxHighlighter.foregroundColor(dark: dark)
        if !wrap { self.textView.refreshOverflow() }
        gutter.setNeedsDisplay()
    }

    func mark(_ range: NSRange?) {
        let storage = textView.textStorage
        if previousRange != nil {
            storage.removeAttribute(.backgroundColor, range: NSRange(location: 0, length: textView.textStorage.length))
        }
        if let range {
            storage.addAttribute(.backgroundColor, value: UIColor.systemYellow.withAlphaComponent(0.55), range: range)
        }
        previousRange = range
        if !wrap { self.textView.refreshOverflow() }
    }
}

final class EditorTextView: UITextView {
    private var selectionBounds: CGRect?
    private var lastRange: NSRange?
    private lazy var overflow: UIView = {
        let view = HorizontalText()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }()

    override func scrollRangeToVisible(_ range: NSRange) {
        // A search match can be far beyond the native text drawing surface.
        guard !textContainer.widthTracksTextView, range.location != NSNotFound,
              let start = position(from: beginningOfDocument, offset: range.location),
              let end = position(from: start, offset: range.length) else {
            super.scrollRangeToVisible(range)
            return
        }
        let first = caretRect(for: start)
        let match = first.union(caretRect(for: end))
        let target = match.width + 2 * textContainerInset.left < bounds.width ? match : first
        setNeedsLayout()
        layoutIfNeeded()
        super.scrollRectToVisible(target.insetBy(dx: -textContainerInset.left, dy: -4), animated: false)
    }

    override func scrollRectToVisible(_ rect: CGRect, animated: Bool) {
        // TextKit sometimes asks to reveal the entire line after moving the
        // insertion point. UIScrollView would align its left edge to the screen.
        guard !textContainer.widthTracksTextView, rect.width > bounds.width,
              let selection = selectedTextRange else {
            super.scrollRectToVisible(rect, animated: animated)
            return
        }
        var target = caretRect(for: selection.start)
        if !selection.isEmpty { target = target.union(caretRect(for: selection.end)) }
        if target.width >= bounds.width {
            target.origin.x = bounds.minX
            target.size.width = bounds.width
        }
        super.scrollRectToVisible(target, animated: false)
    }

    fileprivate func refreshOverflow() {
        overflow.setNeedsDisplay()
        setNeedsLayout()
    }

    private func layoutUnwrappedText() {
        let inset = textContainerInset
        let width = layoutManager.usedRect(for: textContainer).maxX
        let target = max(bounds.width, ceil(width + inset.left + inset.right + 2))
        if contentSize.width != target { contentSize.width = target }

        let selection = selectedRange
        defer { lastRange = selection }
        if isFirstResponder, selection.length == 0, selection != lastRange,
           !isDragging, !isDecelerating, let position = selectedTextRange?.end {
            let caret = caretRect(for: position)
            if caret.maxX + inset.right > bounds.maxX {
                contentOffset.x = min(target - bounds.width, caret.maxX + inset.right - bounds.width)
            } else if caret.minX - inset.left < bounds.minX {
                contentOffset.x = max(0, caret.minX - inset.left)
            }
        }

        let edge = textInputView.frame.maxX
        guard bounds.maxX > edge, target > bounds.width else {
            overflow.removeFromSuperview()
            return
        }
        if overflow.superview == nil { addSubview(overflow) }
        let visible = CGRect(x: max(edge, bounds.minX), y: bounds.minY,
                             width: bounds.maxX - max(edge, bounds.minX), height: bounds.height)
        if !overflow.frame.contains(visible) || overflow.frame.height != bounds.height
            || overflow.frame.minX < edge {
            // A screen of extra space on each side lets a swipe reuse the rendered text.
            let left = max(edge, bounds.minX - bounds.width)
            overflow.frame = CGRect(x: left, y: bounds.minY,
                                    width: bounds.maxX + bounds.width - left, height: bounds.height)
            overflow.setNeedsDisplay()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if !textContainer.widthTracksTextView {
            layoutUnwrappedText()
        } else if lastRange != nil {
            lastRange = nil
            overflow.removeFromSuperview()
        }
        // UIKit computes selection geometry for a window around the visible text.
        // With noncontiguous layout that window can lag behind a scroll or keyboard resize.
        let range = selectedRange
        guard isFirstResponder, range.length > 0, range.location == 0, range.length == textStorage.length else {
            selectionBounds = nil
            return
        }
        guard bounds != selectionBounds else { return }
        selectionBounds = bounds
        for case let display as UITextSelectionDisplayInteraction in interactions where display.textInput === self {
            display.layoutManagedSubviews()
        }
    }
}

private final class LineGutter: UIView {
    weak var editor: CodeContainer?

    override func draw(_ rect: CGRect) {
        guard let editor, let context = UIGraphicsGetCurrentContext() else { return }
        let view = editor.textView
        let manager = view.layoutManager
        let inset = view.textContainerInset
        let font = editor.numberFont
        let index = editor.lines
        let selected = index.line(at: view.selectedRange.location)
        let yOffset = inset.top - view.contentOffset.y
        context.setFillColor(UIColor(Color.faint).cgColor)
        context.fill(CGRect(x: bounds.width - 0.5, y: 0, width: 0.5, height: bounds.height))

        func drawNumber(_ line: Int, baseline: CGFloat) {
            let y = baseline + yOffset - font.ascender
            guard y >= -font.lineHeight && y < bounds.height else { return }
            let color = line == selected ? UIColor(Color.action) : UIColor(Color.muted).withAlphaComponent(0.76)
            let label = String(line + 1) as NSString
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            let x = bounds.width - 11 - label.size(withAttributes: attributes).width
            label.draw(at: CGPoint(x: x, y: y), withAttributes: attributes)
        }

        let visible = CGRect(x: 0, y: max(0, -yOffset), width: max(view.bounds.width, 1), height: bounds.height + inset.top)
        let glyphs = manager.glyphRange(forBoundingRect: visible, in: view.textContainer)
        if glyphs.length > 0 {
            manager.enumerateLineFragments(forGlyphRange: glyphs) { _, used, _, range, _ in
                guard range.length > 0 else { return }
                let character = manager.characterIndexForGlyph(at: range.location)
                let line = index.line(at: character)
                if index.starts[line] == character {
                    let baseline = used.minY + manager.location(forGlyphAt: range.location).y
                    drawNumber(line, baseline: baseline)
                }
            }
        }
        if index.starts.last == view.textStorage.length,
           view.textStorage.length == 0 || (manager.extraLineFragmentTextContainer === view.textContainer &&
                                           !manager.extraLineFragmentRect.isEmpty) {
            let y = manager.extraLineFragmentRect.minY
            drawNumber(index.starts.count - 1, baseline: y + (view.font?.ascender ?? font.ascender))
        }
    }
}

/// TextKit 1 lays out the entire line but UIKit's text drawing surface may be only
/// one screen wide. Draw the part beyond that surface in a viewport-sized view.
private final class HorizontalText: UIView {
    override func draw(_ rect: CGRect) {
        guard let view = superview as? UITextView else { return }
        let manager = view.layoutManager
        let origin = CGPoint(x: view.textContainerInset.left - frame.minX,
                             y: view.textContainerInset.top - frame.minY)
        let viewport = bounds.offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphs = manager.glyphRange(forBoundingRect: viewport, in: view.textContainer)
        guard glyphs.length > 0 else { return }
        manager.drawBackground(forGlyphRange: glyphs, at: origin)
        manager.drawGlyphs(forGlyphRange: glyphs, at: origin)
    }
}

/// TextKit can propose a fragment narrower than the container for very long lines.
/// In the rectangular, unwrapped editor a physical line can use the full width.
private final class CodeTextContainer: NSTextContainer {
    // Preserve TextKit's noncontiguous layout optimizations in the default mode.
    override var isSimpleRectangularTextContainer: Bool {
        widthTracksTextView && exclusionPaths.isEmpty && maximumNumberOfLines == 0
    }

    override func lineFragmentRect(forProposedRect proposed: CGRect, at index: Int,
                                   writingDirection: NSWritingDirection, remaining remainingRect: UnsafeMutablePointer<CGRect>?) -> CGRect {
        var rect = super.lineFragmentRect(forProposedRect: proposed, at: index,
                                          writingDirection: writingDirection, remaining: remainingRect)
        if !widthTracksTextView, size.width > rect.width, !rect.isEmpty {
            rect.size.width = size.width
        }
        return rect
    }
}
