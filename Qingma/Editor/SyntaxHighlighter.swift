import UIKit

@MainActor
enum SyntaxHighlighter {
    private static let light = Palette(dark: false)
    private static let night = Palette(dark: true)

    static func foregroundColor(dark: Bool) -> UIColor {
        (dark ? night : light).body
    }

    static func apply(to storage: NSTextStorage, format: TextFormat, dark: Bool) {
        guard storage.length > 0 else { return }
        let palette = dark ? night : light
        storage.beginEditing()
        defer { storage.endEditing() }
        storage.addAttribute(.foregroundColor, value: palette.body, range: NSRange(location: 0, length: storage.length))

        // Bound both the scan and TextKit's work for dense or minified documents.
        guard format != .plain, storage.length <= 120_000 else { return }
        var scanner = Scanner(storage.string, format: format)
        guard let spans = scanner.scan() else { return }
        for (range, style) in spans {
            storage.addAttribute(.foregroundColor, value: palette.colors[style]!, range: range)
        }
    }

    private struct Palette {
        let body: UIColor
        let colors: [Style: UIColor]

        init(dark: Bool) {
            func color(_ day: Int, _ night: Int) -> UIColor {
                let rgb = dark ? night : day
                return UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                               blue: CGFloat(rgb & 255) / 255, alpha: 1)
            }
            body = color(0x24334B, 0xDAE4F3)
            colors = [
                .keyword: color(0x803BB7, 0xCDABFF),
                .name: color(0x155DC0, 0x84BDFF),
                .string: color(0x007568, 0x66DCCC),
                .number: color(0xAD470F, 0xFFAE76),
                .comment: color(0x637186, 0x96A5BB)
            ]
        }
    }
}

private enum Style { case keyword, name, string, number, comment }

/// A single pass over UTF-16 keeps offsets in the same unit as NSTextStorage.
private struct Scanner {
    private let text: [UInt16]
    private let format: TextFormat
    private let keywords: Set<String>
    private var index = 0
    private var inTag = false

    init(_ string: String, format: TextFormat) {
        text = Array(string.utf16)
        self.format = format
        keywords = Self.keywords(for: format)
    }

    mutating func scan() -> [(NSRange, Style)]? {
        var spans: [(NSRange, Style)] = []
        while index < text.count {
            let start = index
            if let style = nextToken() {
                guard spans.count < 8_000 else { return nil }
                spans.append((NSRange(location: start, length: index - start), style))
            }
        }
        return spans
    }

    private subscript(_ i: Int) -> Unicode.Scalar {
        guard text.indices.contains(i) else { return "\0" }
        return Unicode.Scalar(text[i]) ?? "\u{FFFD}"
    }

    private func isLetter(_ c: Unicode.Scalar) -> Bool {
        c == "_" || ("a"..."z").contains(c) || ("A"..."Z").contains(c) || c.value >= 128
    }

    private func isDigit(_ c: Unicode.Scalar) -> Bool {
        ("0"..."9").contains(c)
    }

    private func nextVisible() -> Unicode.Scalar {
        var i = index
        while self[i] == " " || self[i] == "\t" { i += 1 }
        return self[i]
    }

    private mutating func toEndOfLine() {
        while index < text.count && self[index] != "\n" && self[index] != "\r" { index += 1 }
    }

    private mutating func through(_ end: String) {
        let units = Array(end.utf16)
        while index < text.count {
            if text[index] == units[0] && text[index...].starts(with: units) {
                index += units.count
                return
            }
            index += 1
        }
    }

    private mutating func quoted() -> Style {
        let quote = self[index]
        let triple = (format == .python || format == .swift || format == .java || format == .csharp)
            && self[index + 1] == quote && self[index + 2] == quote
        index += triple ? 3 : 1
        while index < text.count {
            let c = self[index]
            if c == "\\" && index + 1 < text.count {
                index += 2
            } else if c == quote && (!triple || (self[index + 1] == quote && self[index + 2] == quote)) {
                index += triple ? 3 : 1
                break
            } else if !triple && quote != "`" && (c == "\n" || c == "\r") {
                break
            } else {
                index += 1
            }
        }
        return (format == .json || format == .yaml) && nextVisible() == ":" ? .name : .string
    }

    private mutating func markup() -> Style? {
        let c = self[index]
        if c == "<" {
            if text[index...].starts(with: "<!--".utf16) {
                index += 4
                through("-->")
                return .comment
            }
            if text[index...].starts(with: "<![CDATA[".utf16) {
                index += 9
                through("]]>")
                return .string
            }
            inTag = true
            index += 1
            if self[index] == "/" || self[index] == "!" || self[index] == "?" { index += 1 }
            while isLetter(self[index]) || isDigit(self[index]) || self[index] == "-" || self[index] == ":" { index += 1 }
            return .keyword
        }
        if inTag {
            if c == ">" {
                inTag = false
                index += 1
                return .keyword
            }
            if c == "\"" || c == "'" { return quoted() }
            if isLetter(c) {
                repeat { index += 1 } while isLetter(self[index]) || isDigit(self[index]) || self[index] == "-" || self[index] == ":"
                return .name
            }
        }
        index += 1
        return nil
    }

    private mutating func markdown() -> Style? {
        let c = self[index]
        if (index == 0 || self[index - 1] == "\n") && (c == "#" || c == ">") {
            toEndOfLine()
            return c == "#" ? .name : .comment
        }
        index += 1
        if c == "`" {
            if self[index] == "`" && self[index + 1] == "`" {
                index += 2
                through("```")
            } else {
                while index < text.count && self[index] != "`" && self[index] != "\n" { index += 1 }
                if self[index] == "`" { index += 1 }
            }
            return .string
        }
        return nil
    }

    private mutating func nextToken() -> Style? {
        if format == .html || format == .xml { return markup() }
        if format == .markdown { return markdown() }
        let c = self[index]
        let following = self[index + 1]
        let hashComment = format == .python || format == .shell || format == .yaml
        if (hashComment && c == "#") || (format == .sql && c == "-" && following == "-")
            || (!hashComment && format != .css && format != .sql && c == "/" && following == "/") {
            toEndOfLine()
            return .comment
        }
        if !hashComment && c == "/" && following == "*" {
            index += 2
            through("*/")
            return .comment
        }
        if format == .rust && c == "'" && isLetter(following) && self[index + 2] != "'" {
            index += 1
            while isLetter(self[index]) || isDigit(self[index]) { index += 1 }
            return .keyword
        }
        if c == "\"" || c == "'" || c == "`" { return quoted() }
        if isDigit(c) || (c == "-" && isDigit(following)) {
            if c == "-" { index += 1 }
            if self[index] == "0" && (self[index + 1] == "x" || self[index + 1] == "X") {
                index += 2
                while isDigit(self[index]) || ("a"..."f").contains(self[index]) || ("A"..."F").contains(self[index]) { index += 1 }
            } else {
                while isDigit(self[index]) || self[index] == "_" { index += 1 }
                if self[index] == "." && isDigit(self[index + 1]) {
                    index += 1
                    while isDigit(self[index]) { index += 1 }
                }
                if self[index] == "e" || self[index] == "E" {
                    index += 1
                    if self[index] == "+" || self[index] == "-" { index += 1 }
                    while isDigit(self[index]) { index += 1 }
                }
            }
            return .number
        }
        if isLetter(c) || c == "$" || c == "@" || c == "#" {
            let start = index
            repeat { index += 1 } while isLetter(self[index]) || isDigit(self[index])
                || ((format == .css || format == .yaml) && self[index] == "-")
            let word = String(decoding: text[start..<index], as: UTF16.self)
            if keywords.contains(format == .sql ? word.lowercased() : word) || c == "@" || c == "#" {
                return .keyword
            }
            let next = nextVisible()
            if next == "(" || next == "!" || c == "$" || ("A"..."Z").contains(c) { return .name }
            if next == ":" && (format == .yaml || format == .javascript || format == .typescript || format == .css) {
                return .name
            }
        } else {
            index += 1
        }
        return nil
    }

    private static func keywords(for format: TextFormat) -> Set<String> {
        let words: String
        switch format {
        case .json, .yaml: words = "true false null yes no"
        case .python:
            words = "False None True and as assert async await break case class continue def del elif else except finally for from global if import in is lambda match nonlocal not or pass raise return try while with yield"
        case .rust:
            words = "as async await break const continue crate dyn else enum extern false fn for if impl in let loop match mod move mut pub ref return self static struct super trait true type unsafe use where while bool char f32 f64 i8 i16 i32 i64 i128 isize u8 u16 u32 u64 u128 usize str"
        case .swift:
            words = "actor any as async await break case catch class continue default defer do else enum extension false fileprivate final for func guard if import in init inout internal is let nil open override private protocol public return self some static struct super switch throw throws true try typealias var weak where while"
        case .javascript, .typescript:
            words = "abstract as async await boolean break case catch class const continue default delete do else enum export extends false finally for from function if implements import in instanceof interface let new null number of private protected public return static string super switch this throw true try type typeof undefined var void while yield"
        case .go:
            words = "break case chan const continue default defer else fallthrough false for func go goto if import int interface map nil package range return select string struct switch true type var"
        case .c, .cpp, .csharp, .java:
            words = "abstract async auto await bool boolean break byte case catch char class const constexpr continue default delegate do double else enum event extends extern false final finally float for foreach get goto if implements import in int interface internal is long namespace new null nullptr operator override package private protected public ref return sealed set short signed sizeof static string struct switch template this throw throws true try typedef typename union unsigned using var virtual void volatile while yield"
        case .shell:
            words = "case do done elif else esac export false fi for function if in local return set then true unset while"
        case .sql:
            words = "add all alter and as asc between by case check column create database default delete desc distinct drop else end exists false foreign from group having in index inner insert into is join key left like limit not null offset on or order outer primary references right select set table then true union unique update values view when where with"
        case .css: words = "important inherit initial none unset auto"
        default: words = ""
        }
        return Set(words.split(separator: " ").map(String.init))
    }
}
