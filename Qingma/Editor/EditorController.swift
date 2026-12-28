import UIKit
import Observation

@MainActor @Observable
final class EditorController {
    @ObservationIgnored weak var view: CodeContainer?
    private(set) var line = 1
    private(set) var column = 1
    private(set) var canUndo = false
    private(set) var canRedo = false
    var editing = false
    var finding = false
    var showReplacement = false
    var query = ""
    var replacement = ""
    var caseSensitive = false
    private(set) var matches: [NSRange] = []
    private(set) var current = 0
    var message: String?

    var tooMany: Bool { matches.count > 100_000 }

    func updatePosition() {
        guard let view else { return }
        let editor = view.textView
        let location = min(editor.selectedRange.location, editor.textStorage.length)
        let index = view.lines.line(at: location)
        let start = view.lines.starts[index]
        let length = max(0, location - start)
        line = index + 1
        if length < 40_000 {
            let range = NSRange(location: start, length: length)
            column = (editor.textStorage.string as NSString).substring(with: range).count + 1
        } else {
            column = length + 1
        }
        canUndo = editor.undoManager?.canUndo == true
        canRedo = editor.undoManager?.canRedo == true
    }

    func undo() {
        view?.commitInput()
        view?.textView.undoManager?.undo()
        updatePosition()
    }

    func redo() {
        view?.commitInput()
        view?.textView.undoManager?.redo()
        updatePosition()
    }

    func selectAll() {
        guard let view else { return }
        view.commitInput()
        if finding { endSearch() }
        view.textView.becomeFirstResponder()
        view.textView.selectAll(nil)
    }

    func insert(_ text: String) {
        guard let editor = view?.textView else { return }
        view?.commitInput()
        editor.becomeFirstResponder()
        editor.insertText(text)
    }

    func move(_ direction: UITextLayoutDirection) {
        view?.commitInput()
        guard let editor = view?.textView, let range = editor.selectedTextRange else { return }
        let start = direction == .left ? range.start : range.end
        guard let position = editor.position(from: start, in: direction, offset: 1) else { return }
        editor.selectedTextRange = editor.textRange(from: position, to: position)
        editor.scrollRangeToVisible(editor.selectedRange)
    }

    func beginSearch() {
        view?.commitInput()
        guard let editor = view?.textView else { return }
        if editor.selectedRange.length > 0 && editor.selectedRange.length < 200 {
            query = (editor.text as NSString).substring(with: editor.selectedRange)
        }
        editor.resignFirstResponder()
        finding = true
        search()
    }

    func endSearch() {
        view?.mark(nil)
        finding = false
        showReplacement = false
        matches = []
    }

    func search(start: Int = 0, select: Bool = true) {
        guard finding, let editor = view?.textView else { return }
        matches = TextTools.matches(in: editor.text, query: query, caseSensitive: caseSensitive)
        current = matches.firstIndex { $0.location >= start } ?? 0
        if select { reveal() } else { view?.mark(nil) }
    }

    func next(_ offset: Int) {
        guard !matches.isEmpty else { return }
        current = (current + matches.count + offset) % matches.count
        reveal()
    }

    private func reveal() {
        guard let editor = view?.textView else { return }
        guard matches.indices.contains(current) else { view?.mark(nil); return }
        let range = matches[current]
        editor.selectedRange = range
        editor.scrollRangeToVisible(range)
        view?.mark(range)
    }

    func replace(all: Bool) {
        guard let view, matches.indices.contains(current), !tooMany else { return }
        let editor = view.textView
        let range: NSRange
        let newText: String
        if all {
            range = NSRange(location: 0, length: editor.textStorage.length)
            guard let result = TextTools.replacing(editor.text, matches: matches, with: replacement) else {
                message = "替换后的文件过大，无法完成操作。"
                return
            }
            newText = result
        } else {
            range = matches[current]
            newText = replacement
        }
        self.view?.mark(nil)
        view.replace(range, with: newText)
        search(start: all ? 0 : range.location + (newText as NSString).length)
    }
}
