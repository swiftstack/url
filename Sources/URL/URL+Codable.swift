import UniqueString

extension URL {
    /// A type that can write itself as `application/x-www-form-urlencoded`.
    public protocol Encodable: ~Copyable {
        func encode(to encoder: inout URL.Encoder) throws
    }

    /// A type that can read itself from `application/x-www-form-urlencoded`.
    public protocol Decodable: ~Copyable {
        static func decode(from decoder: inout URL.Decoder) throws -> Self
    }

    public protocol Codable: Decodable & Encodable {}

    public enum DecodeError: Swift.Error, Equatable {
        case keyNotFound
        case invalidValue
    }
}
