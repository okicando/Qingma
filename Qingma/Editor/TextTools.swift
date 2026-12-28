import Foundation

/// UITextView and NSLayoutManager both use UTF-16 offsets.
struct LineIndex {
    private(set) var starts: [Int] = [0]

    init(_ text: String = "") {
        // Count one UTF-16 unit per scalar, two for a four-byte UTF-8 scalar.
        var source = text
        source.withUTF8 { bytes in
            guard let p = bytes.baseAddress else { return }
            var i = 0, location = 0
            while i < bytes.count {
                let byte = p[i]
                if byte < 0x80 || byte >= 0xC0 { location += byte >= 0xF0 ? 2 : 1 }
                if byte == 10 { starts.append(location) }
                i += 1
            }
        }
    }

    func line(at position: Int) -> Int {
        var low = 0, high = starts.count
        while low < high {
            let middle = (low + high) / 2
            if starts[middle] <= position { low = middle + 1 } else { high = middle }
        }
        return max(0, low - 1)
    }
}

enum TextTools {
    /// Byte equality matters for source code even if two forms look identical.
    static func identical(_ lhs: String, _ rhs: String) -> Bool {
        guard lhs.utf8.count == rhs.utf8.count else { return false }
        var a = lhs, b = rhs
        return a.withUTF8 { left in
            b.withUTF8 { right in
                guard let x = left.baseAddress, let y = right.baseAddress else { return left.isEmpty }
                return x == y || memcmp(x, y, left.count) == 0
            }
        }
    }

    static func matches(in text: String, query: String, caseSensitive: Bool) -> [NSRange] {
        guard !query.isEmpty else { return [] }
        let value = text as NSString
        let options: NSString.CompareOptions = caseSensitive ? [.literal] : [.caseInsensitive]
        var results: [NSRange] = []
        var start = 0
        while start < value.length {
            let match = value.range(of: query, options: options, range: NSRange(location: start, length: value.length - start))
            guard match.location != NSNotFound, match.length > 0 else { break }
            results.append(match)
            start = NSMaxRange(match)
            if results.count > 100_000 { break }
        }
        return results
    }

    static func replacing(_ text: String, matches: [NSRange], with replacement: String) -> String? {
        let source = text as NSString
        let size = matches.reduce(source.length) { $0 - $1.length } + matches.count * (replacement as NSString).length
        guard size <= DocumentIO.byteLimit else { return nil }
        var result = ""
        var offset = 0
        for match in matches {
            result += source.substring(with: NSRange(location: offset, length: match.location - offset))
            result += replacement
            offset = NSMaxRange(match)
        }
        result += source.substring(from: offset)
        return result
    }

    static func leadingSpace(in text: NSString, before location: Int) -> String {
        let start = text.lineRange(for: NSRange(location: location, length: 0)).location
        var end = start
        while end < location && (text.character(at: end) == 32 || text.character(at: end) == 9) { end += 1 }
        return text.substring(with: NSRange(location: start, length: end - start))
    }
}
