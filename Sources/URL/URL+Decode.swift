import ASCII
import UniqueString

// MARK: - Scheme

extension URL.Scheme {
    static let httpBytes = InlineArray<4, UInt8>(utf8: "http")
    static let httpsBytes = InlineArray<5, UInt8>(utf8: "https")

    public init?(from bytes: Span<UInt8>) {
        switch bytes.count {
        case 4 where bytesEqual(bytes, URL.Scheme.httpBytes.span):
            self = .http
        case 5 where bytesEqual(bytes, URL.Scheme.httpsBytes.span):
            self = .https
        default:
            return nil
        }
    }
}

// MARK: - Parsing

/// Where each component of a URL is, found in one pass.
///
/// A separate value type on purpose: the fields of `URL` are `~Copyable`, and
/// assigning them from inside mutating methods made the Embedded compiler
/// specialize their setters into fragile functions that reference private
/// symbols (a SIL verifier failure). The parser only records ranges, and the
/// URL is built once, in its initializer.
private struct Parser: ~Escapable {
    let bytes: Span<UInt8>
    var index = 0
    var scheme: URL.Scheme?
    var port: Int?
    var host: Range<Int>?
    var path: Range<Int>?
    var query: Range<Int>?
    var fragment: Range<Int>?

    @_lifetime(copy bytes)
    init(bytes: Span<UInt8>) {
        self.bytes = bytes
    }

    mutating func parse() throws {
        try parseScheme()
        try parseDomain()
        try parsePath()
        try parseQuery()
        try parseFragment()
    }

    private mutating func parseScheme() throws {
        guard let slash = firstIndex(of: .slash, in: bytes) else { return }
        guard slash > 1,
              slash &+ 1 < bytes.count,
              bytes[slash &- 1] == .colon,
              bytes[slash &+ 1] == .slash
        else {
            return
        }
        guard let scheme = URL.Scheme(from: bytes.extracting(0..<(slash &- 1)))
        else {
            throw URL.Error.invalidScheme
        }
        self.scheme = scheme
        index = slash &+ 2
    }

    private mutating func parseDomain() throws {
        guard index < bytes.count, isValidDomainASCII(bytes[index]) else {
            return
        }
        let start = index
        while index < bytes.count, isValidDomainASCII(bytes[index]) {
            index &+= 1
        }
        host = start..<index

        guard index < bytes.count, bytes[index] == .colon else { return }
        index &+= 1
        var port = 0
        while index < bytes.count, isDigit(bytes[index]) {
            port = port &* 10 &+ Int(bytes[index] &- .zero)
            index &+= 1
        }
        guard port > 0 else {
            throw URL.Error.invalidPort
        }
        self.port = port
    }

    private mutating func parsePath() throws {
        guard index < bytes.count, bytes[index] == .slash else { return }
        let start = index
        while index < bytes.count,
              bytes[index] != .question,
              bytes[index] != .numberSign {
            index &+= 1
        }
        var end = index
        // A trailing slash is not part of the resource name.
        if end &- start > 1, bytes[end &- 1] == .slash {
            end &-= 1
        }
        path = start..<end
    }

    private mutating func parseQuery() throws {
        guard index < bytes.count, bytes[index] == .question else { return }
        index &+= 1
        let start = index
        while index < bytes.count, bytes[index] != .numberSign {
            index &+= 1
        }
        query = start..<index
    }

    private mutating func parseFragment() throws {
        guard index < bytes.count, bytes[index] == .numberSign else { return }
        index &+= 1
        fragment = index..<bytes.count
    }
}

extension URL {
    public init(_ string: borrowing String) throws {
        try self.init(string.utf8Span.span)
    }

    /// Parses a URL from its UTF-8 bytes.
    ///
    /// [scheme "://"] [host [":" port]] [path] ["?" query] ["#" fragment],
    /// each part optional and parsed in that order.
    ///
    /// Every field is assigned once from a helper: a `~Copyable` field cannot
    /// be initialized conditionally, and assigning it inside the parser made
    /// the Embedded compiler specialize its setter into a fragile function.
    public init(_ bytes: Span<UInt8>) throws {
        // All the work that can throw happens before `self` is touched: a
        // ~Copyable init may not leave `self` half-built, and every field is
        // then initialized exactly once, with no setter involved.
        var parser = Parser(bytes: bytes)
        try parser.parse()

        let decodedPath = try parser.path.map {
            try percentDecoded(bytes.extracting($0))
        }
        let decodedFragment = try parser.fragment.map {
            try percentDecoded(bytes.extracting($0))
        }
        let query = try parser.query.map {
            try Query(bytes.extracting($0))
        }

        self.scheme = parser.scheme
        self._host = Self.host(bytes, at: parser.host)
        self.port = parser.port
        self._path = switch consume decodedPath {
        case .some(let bytes): UniqueString(copying: bytes.span)
        case .none: UniqueString(decoding: "/".utf8)
        }
        self._query = switch consume query {
        case .some(let query): query
        case .none: Query()
        }
        self._fragment = switch consume decodedFragment {
        case .some(let bytes): UniqueString(copying: bytes.span)
        case .none: UniqueString()
        }
    }

    private static func host(_ bytes: Span<UInt8>, at range: Range<Int>?) -> UniqueString {
        guard let range else { return UniqueString() }
        return UniqueString(copying: bytes.extracting(range))
    }



}

// MARK: - Query

extension URL.Query {
    /// Parses `name=value&name=value`.
    public init(_ bytes: Span<UInt8>) throws {
        self.init()
        var start = 0
        var index = 0
        while index <= bytes.count {
            guard index == bytes.count || bytes[index] == .ampersand else {
                index &+= 1
                continue
            }
            try appendPair(bytes.extracting(start..<index))
            start = index &+ 1
            index &+= 1
        }
    }

    private mutating func appendPair(_ pair: Span<UInt8>) throws {
        var equals = -1
        for index in 0..<pair.count where pair[index] == .equals {
            equals = index
            break
        }
        // A pair without a value separator is not a field, as before.
        guard equals >= 0 else { return }
        guard equals &+ 1 < pair.count else {
            throw URL.Error.invalidQuery
        }
        let name = try UniqueString(
            removingPercentEncoding: pair.extracting(0..<equals))
        let value = try UniqueString(
            removingPercentEncoding: pair.extracting((equals &+ 1)..<pair.count))
        _pairs.append(Pair(name: name, value: value))
    }
}

// MARK: - Byte helpers

@inline(always)
func isValidDomainASCII(_ byte: UInt8) -> Bool {
    switch byte {
    case 45...46: return true
    case 48...57: return true
    case 65...90: return true
    case 97...122: return true
    default: return false
    }
}

@inline(always)
func isDigit(_ byte: UInt8) -> Bool {
    byte >= .zero && byte <= .nine
}

func firstIndex(of byte: UInt8, in bytes: Span<UInt8>) -> Int? {
    for index in 0..<bytes.count where bytes[index] == byte {
        return index
    }
    return nil
}
