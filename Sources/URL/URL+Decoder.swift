import ASCII
import Number
import UniqueString

extension URL {
    /// Reads flat `key=value` fields from a URL query.
    public struct Decoder: ~Copyable {
        private let query: URL.Query

        public init(_ bytes: Span<UInt8>) throws {
            self.query = try URL.Query(bytes)
        }

        public init(query: consuming URL.Query) {
            self.query = query
        }

        public borrowing func contains(_ key: StaticString) -> Bool {
            index(of: key) != nil
        }

        public borrowing func requireString(
            _ key: StaticString
        ) throws -> UniqueString {
            guard let index = index(of: key) else {
                throw URL.DecodeError.keyNotFound
            }
            return query.value(at: index)
        }

        public borrowing func optionalString(
            _ key: StaticString
        ) throws -> UniqueString? {
            guard let index = index(of: key) else {
                return nil
            }
            return query.value(at: index)
        }

        public borrowing func requireBool(
            _ key: StaticString
        ) throws -> Bool {
            let value = try requireString(key)
            return try value.withUTF8Span { bytes in
                if staticStringEquals(bytes, "true") {
                    return true
                }
                if staticStringEquals(bytes, "false") {
                    return false
                }
                throw URL.DecodeError.invalidValue
            }
        }

        public borrowing func optionalBool(
            _ key: StaticString
        ) throws -> Bool? {
            guard contains(key) else {
                return nil
            }
            return try requireBool(key)
        }

        public borrowing func requireInt(
            _ key: StaticString
        ) throws -> Int {
            let value = try requireString(key)
            guard let result = value.withUTF8Span({
                Number.parse($0, as: Int.self)
            }) else {
                throw URL.DecodeError.invalidValue
            }
            return result
        }

        public borrowing func optionalInt(
            _ key: StaticString
        ) throws -> Int? {
            guard contains(key) else {
                return nil
            }
            return try requireInt(key)
        }

        public borrowing func requireUInt(
            _ key: StaticString
        ) throws -> UInt {
            let value = try requireString(key)
            guard let result = value.withUTF8Span({
                Number.parse($0, as: UInt.self)
            }) else {
                throw URL.DecodeError.invalidValue
            }
            return result
        }

        public borrowing func optionalUInt(
            _ key: StaticString
        ) throws -> UInt? {
            guard contains(key) else {
                return nil
            }
            return try requireUInt(key)
        }

        private borrowing func index(of key: StaticString) -> Int? {
            key.withUTF8Buffer { buffer in
                query.index(of: buffer.span)
            }
        }
    }
}

// MARK: - Parsing helpers

private func staticStringEquals(
    _ bytes: Span<UInt8>,
    _ text: StaticString
) -> Bool {
    text.withUTF8Buffer { expected in
        guard bytes.count == expected.count else {
            return false
        }
        for index in 0..<bytes.count where bytes[index] != expected[index] {
            return false
        }
        return true
    }
}

// MARK: - Convenience

extension URL {
    public static func decode<T: URL.Decodable & ~Copyable>(
        _ type: T.Type = T.self,
        from bytes: Span<UInt8>
    ) throws -> T {
        var decoder = try Decoder(bytes)
        return try T.decode(from: &decoder)
    }
}
