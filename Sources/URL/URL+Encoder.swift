import ASCII
import UniqueString

extension URL {
    /// Writes flat `key=value` fields into a URL query.
    public struct Encoder: ~Copyable {
        private var query = URL.Query()
        private var pendingKey = UniqueString()
        private var hasKey = false

        public init() {}

        public mutating func encode(key: StaticString) {
            pendingKey = UniqueString(key)
            hasKey = true
        }

        public mutating func encode(key: Span<UInt8>) {
            pendingKey = UniqueString(copying: key)
            hasKey = true
        }

        public mutating func encode(key: borrowing UniqueString) {
            pendingKey = key.clone()
            hasKey = true
        }

        public mutating func encode<T: URL.Encodable & ~Copyable>(
            _ value: borrowing T
        ) throws {
            try value.encode(to: &self)
        }

        public mutating func write(_ value: Bool) {
            if value {
                write(staticString: "true")
            } else {
                write(staticString: "false")
            }
        }

        public mutating func write<T: FixedWidthInteger>(_ value: T) {
            var digits = UniqueArray<UInt8>(repeating: 0, count: 20)
            var count = 0
            var magnitude = value.magnitude
            while magnitude > 0 {
                digits[count] = .zero &+ UInt8(truncatingIfNeeded: magnitude % 10)
                count += 1
                magnitude /= 10
            }
            if count == 0 {
                digits[0] = .zero
                count = 1
            }
            let negative = T.isSigned && value < 0
            var result = UniqueArray<UInt8>()
            result.reserveCapacity(count + (negative ? 1 : 0))
            if negative {
                result.append(.hyphenMinus)
            }
            while count > 0 {
                count -= 1
                result.append(digits[count])
            }
            write(value: result.span)
        }

        public mutating func write(string: borrowing UniqueString) {
            string.withUTF8Span { bytes in
                write(value: bytes)
            }
        }

        public mutating func write(staticString: StaticString) {
            staticString.withUTF8Buffer { bytes in
                write(value: bytes.span)
            }
        }

        public mutating func write(bytes: Span<UInt8>) {
            write(value: bytes)
        }

        /// Drops the key of an absent optional field.
        public mutating func skip() {
            hasKey = false
        }

        private mutating func write(value: Span<UInt8>) {
            precondition(hasKey, "a value needs a key")
            var key = UniqueArray<UInt8>()
            pendingKey.withUTF8Span { key.append(copying: $0) }
            key.span.withUnsafeBufferPointer { buffer in
                query.set(buffer.span, to: value)
            }
            pendingKey = UniqueString()
            hasKey = false
        }

        /// The formatted `name=value&name=value` bytes.
        public consuming func finish() -> UniqueArray<UInt8> {
            query.encode()
        }
    }
}

// MARK: - Scalar conformances

extension UniqueString: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(string: self)
    }
}

extension StaticString: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(staticString: self)
    }
}

extension Bool: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(self)
    }
}

extension Int: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(self)
    }
}

extension Int8: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(self)
    }
}

extension Int16: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(self)
    }
}

extension Int32: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(self)
    }
}

extension Int64: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(self)
    }
}

extension UInt: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(self)
    }
}

extension UInt8: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(self)
    }
}

extension UInt16: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(self)
    }
}

extension UInt32: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(self)
    }
}

extension UInt64: URL.Encodable {
    public func encode(to encoder: inout URL.Encoder) throws {
        encoder.write(self)
    }
}

extension Optional: URL.Encodable where Wrapped: URL.Encodable & ~Copyable {
    public func encode(to encoder: inout URL.Encoder) throws {
        switch self {
        case .some(let value):
            try encoder.encode(value)
        case .none:
            encoder.skip()
        }
    }
}

// MARK: - Convenience

extension URL {
    public static func encode<T: URL.Encodable & ~Copyable>(
        _ value: borrowing T
    ) throws -> UniqueArray<UInt8> {
        var encoder = Encoder()
        try value.encode(to: &encoder)
        return encoder.finish()
    }
}
