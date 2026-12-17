import ASCII
import UniqueString

// MARK: - Inline tables

extension InlineArray where Element == UInt8 {
    /// The UTF-8 bytes of `text`, which must fill the array exactly.
    init(utf8 text: StaticString) {
        precondition(text.utf8CodeUnitCount == count)
        self.init(initializingWith: { output in
            text.withUTF8Buffer { buffer in
                for byte in buffer {
                    output.append(byte)
                }
            }
        })
    }
}

// MARK: - Percent decoding

extension UniqueString {
    /// The text with `%xx` escapes decoded.
    public init(removingPercentEncoding bytes: Span<UInt8>) throws {
        var hasPercent = false
        for index in 0..<bytes.count where bytes[index] == .percent {
            hasPercent = true
            break
        }
        switch hasPercent {
        case false:
            self = UniqueString(copying: bytes)
        case true:
            let decoded = try URL.decode(bytes)
            self = UniqueString(copying: decoded.span)
        }
    }
}

/// The bytes with `%xx` escapes decoded, copied as-is when there are none.
func percentDecoded(_ bytes: Span<UInt8>) throws -> UniqueArray<UInt8> {
    for index in 0..<bytes.count where bytes[index] == .percent {
        return try URL.decode(bytes)
    }
    return UniqueArray(copying: bytes)
}

// MARK: ASCII

typealias ASCII = UniqueArray<UInt8>

extension UniqueArray where Element == UInt8 {
    init(_ value: String) {
        self = UniqueArray(capacity: value.utf8.count, copying: value.utf8)
    }
}
