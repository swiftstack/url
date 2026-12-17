import ASCII
import UniqueString

extension URL {
    /// Percent-encodes `bytes`, keeping the allowed ones.
    static func encode(
        _ bytes: Span<UInt8>,
        allowedCharacters: Set<UInt8>
    ) -> UniqueArray<UInt8> {
        var result = UniqueArray<UInt8>(capacity: bytes.count)
        for index in 0..<bytes.count {
            let byte = bytes[index]
            if allowedCharacters.contains(byte) {
                result.append(byte)
            } else {
                result.append(.percent)
                result.append(hexchars[Int(byte >> 4)])
                result.append(hexchars[Int(byte & 0x0f)])
            }
        }
        return result
    }

    /// Percent-encodes the text, keeping the allowed bytes.
    static func encode(
        _ string: borrowing UniqueString,
        allowedCharacters: Set<UInt8>
    ) -> UniqueArray<UInt8> {
        // `withUTF8Span` cannot return a noncopyable value, so the buffer
        // is filled through a captured local.
        var result = UniqueArray<UInt8>()
        string.withUTF8Span { bytes in
            result = encode(bytes, allowedCharacters: allowedCharacters)
        }
        return result
    }

    /// Percent-encodes the string, keeping the allowed bytes.
    static func encode(
        _ string: String,
        allowedCharacters: Set<UInt8>
    ) -> UniqueArray<UInt8> {
        encode([UInt8](string.utf8).span, allowedCharacters: allowedCharacters)
    }

    /// Decodes `%xx` escapes.
    static func decode(_ bytes: Span<UInt8>) throws -> UniqueArray<UInt8> {
        var result = UniqueArray<UInt8>(capacity: bytes.count)

        var index = 0
        while index < bytes.count {
            guard bytes[index] == .percent else {
                result.append(bytes[index])
                index &+= 1
                continue
            }
            guard index &+ 3 <= bytes.count else {
                throw URL.Error.invalidPath
            }
            let hex1 = hexTable[Int(bytes[index &+ 1])]
            let hex2 = hexTable[Int(bytes[index &+ 2])]
            guard (hex1 | hex2) & 0x80 == 0 else {
                throw URL.Error.invalidPath
            }
            result.append((hex1 << 4) &+ hex2)
            index &+= 3
        }

        return result
    }

    /// Decodes `%xx` escapes in the text.
    static func decode<T: StringProtocol>(
        _ string: T
    ) throws -> UniqueString {
        let encoded = try decode([UInt8](string.utf8).span)
        return UniqueString(copying: encoded.span)
    }
}

let hexchars = InlineArray<16, UInt8> { index in
    index < 10
        ? .zero &+ UInt8(index)
        : .A &+ UInt8(index &- 10)
}

private let hexTable = InlineArray<256, UInt8> { index in
    let byte = UInt8(truncatingIfNeeded: index)
    switch byte {
    case .zero...(.nine): return byte &- .zero
    case .A...(.F): return byte &- .A &+ 10
    case .a...(.f): return byte &- .a &+ 10
    default: return 0x80
    }
}
