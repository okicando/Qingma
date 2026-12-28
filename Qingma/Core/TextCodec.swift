import CoreFoundation
import Foundation

enum TextEncoding: String, CaseIterable, Identifiable, Sendable {
    case utf8, utf8BOM, utf16LE, utf16BE, gb18030

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .utf8: "UTF-8"
        case .utf8BOM: "UTF-8 BOM"
        case .utf16LE: "UTF-16 LE"
        case .utf16BE: "UTF-16 BE"
        case .gb18030: "GB18030"
        }
    }

    fileprivate var bom: [UInt8] {
        switch self {
        case .utf8, .gb18030: []
        case .utf8BOM: [0xEF, 0xBB, 0xBF]
        case .utf16LE: [0xFF, 0xFE]
        case .utf16BE: [0xFE, 0xFF]
        }
    }

    fileprivate var encoding: String.Encoding {
        switch self {
        case .utf8, .utf8BOM: .utf8
        case .utf16LE: .utf16LittleEndian
        case .utf16BE: .utf16BigEndian
        case .gb18030:
            String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
            ))
        }
    }
}

enum LineEnding: String, CaseIterable, Identifiable, Sendable {
    case lf = "\n"
    case crlf = "\r\n"
    case cr = "\r"

    var id: String { displayName }

    var displayName: String {
        switch self {
        case .lf: "LF"
        case .crlf: "CRLF"
        case .cr: "CR"
        }
    }
}

struct DecodedText: Sendable {
    let text: String
    let encoding: TextEncoding
    let lineEnding: LineEnding
    var hasMixedLineEndings = false
}

enum TextCodecError: LocalizedError {
    case binary
    case unknownEncoding
    case unrepresentable(TextEncoding)

    var errorDescription: String? {
        switch self {
        case .binary: "文件包含二进制数据，无法作为纯文本编辑。"
        case .unknownEncoding: "无法识别文件编码。请先将文件转换为 UTF-8。"
        case .unrepresentable(let encoding): "部分字符无法用 \(encoding.displayName) 无损保存，请改用 UTF-8。"
        }
    }
}

enum TextCodec {
    static func decode(_ data: Data) throws -> DecodedText {
        // UTF-32 LE and UTF-16 LE share the first two bytes of their BOM.
        guard !data.starts(with: [0xFF, 0xFE, 0, 0]), !data.starts(with: [0, 0, 0xFE, 0xFF]) else {
            throw TextCodecError.unknownEncoding
        }
        let encoding: TextEncoding
        let text: String
        if let marked = TextEncoding.allCases.first(where: { !$0.bom.isEmpty && data.starts(with: $0.bom) }) {
            encoding = marked
            text = try decodePayload(data.dropFirst(marked.bom.count), as: marked)
        } else if let utf8 = String(data: data, encoding: .utf8) {
            encoding = .utf8
            text = utf8
        } else {
            encoding = .gb18030
            text = try decodePayload(data, as: .gb18030)
        }
        let (normalized, ending, mixed) = try normalize(text)
        return DecodedText(text: normalized, encoding: encoding, lineEnding: ending, hasMixedLineEndings: mixed)
    }

    static func encode(_ text: String, encoding: TextEncoding, lineEnding: LineEnding) throws -> Data {
        let normalized = try normalize(text).text
        let content = lineEnding == .lf ? normalized :
            normalized.replacingOccurrences(of: "\n", with: lineEnding.rawValue, options: .literal)
        guard let payload = content.data(using: encoding.encoding, allowLossyConversion: false) else {
            throw TextCodecError.unrepresentable(encoding)
        }
        // Some legacy encodings silently substitute a different Unicode character.
        if encoding == .gb18030 {
            guard let roundTrip = String(data: payload, encoding: encoding.encoding),
                  roundTrip.utf8.elementsEqual(content.utf8) else {
                throw TextCodecError.unrepresentable(encoding)
            }
        }
        return encoding.bom.isEmpty ? payload : Data(encoding.bom) + payload
    }

    private static func decodePayload(_ payload: Data, as encoding: TextEncoding) throws -> String {
        if encoding == .utf8BOM {
            // String(data:encoding:) may consume a second U+FEFF that belongs to the text.
            let text = String(decoding: payload, as: UTF8.self)
            guard text.utf8.elementsEqual(payload) else {
                throw TextCodecError.unknownEncoding
            }
            return text
        }
        // Foundation can ignore a trailing odd byte in UTF-16. Require an exact round trip.
        guard let text = String(data: payload, encoding: encoding.encoding),
              text.data(using: encoding.encoding, allowLossyConversion: false) == payload else {
            throw TextCodecError.unknownEncoding
        }
        return text
    }

    // Editing always uses LF. Mixed files adopt their most frequent ending on save.
    private static func normalize(_ text: String) throws -> (text: String, ending: LineEnding, mixed: Bool) {
        var lf = 0, crlf = 0, cr = 0
        var previousCR = false
        for byte in text.utf8 {
            switch byte {
            case 13:
                cr += 1
            case 10:
                if previousCR {
                    crlf += 1
                    cr -= 1
                } else {
                    lf += 1
                }
            case 0...8, 14...26, 28...31:
                // Reject C0 controls except whitespace and ANSI escape sequences.
                throw TextCodecError.binary
            default:
                break
            }
            previousCR = byte == 13
        }
        guard cr + crlf > 0 else { return (text, .lf, false) }
        let largest = max(lf, crlf, cr)
        let ending: LineEnding = lf == largest ? .lf : (crlf == largest ? .crlf : .cr)
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n", options: .literal)
            .replacingOccurrences(of: "\r", with: "\n", options: .literal)
        return (normalized, ending, largest < lf + crlf + cr)
    }
}
