import UniqueString
import ASCII

/// A parsed URL.
///
/// `~Copyable`: the text fields own their bytes in `UniqueString`, and the
/// query is a `UniqueArray` of pairs rather than a dictionary, so nothing is
/// copied on the way in or out.
///
/// Absence is an empty value, not an `Optional`: an empty host, query or
/// fragment cannot be told apart from a missing one by pattern-matching a
/// `~Copyable` optional out of a borrowed URL, and an empty one is not a
/// valid URL component anyway.
public struct URL: ~Copyable {
    public enum Scheme: String, Sendable {
        case http, https
    }

    public struct Query: ~Copyable {
        /// A name/value field.
        ///
        /// A class, not a `~Copyable` struct: the Embedded compiler's SIL
        /// verifier rejects the specialized deinit of a `UniqueArray` whose
        /// element itself owns noncopyable storage (the nested specialization
        /// is private), and a class element only needs a release.
        public final class Pair {
            public let name: UniqueString
            public let value: UniqueString

            public init(
                name: consuming UniqueString,
                value: consuming UniqueString
            ) {
                self.name = name
                self.value = value
            }
        }

        /// Field order is document order; lookups walk it.
        var _pairs: UniqueArray<Pair>

        public init() {
            self._pairs = UniqueArray()
        }

        /// The pairs of a dictionary, in its order.
        public init(values: [String: String]) {
            self.init()
            for (name, value) in values {
                _pairs.append(Pair(
                    name: UniqueString(decoding: name.utf8),
                    value: UniqueString(decoding: value.utf8)))
            }
        }

        public var count: Int { _pairs.count }

        public var isEmpty: Bool { _pairs.isEmpty }

        /// Position of `name`, or nil.
        public func index(of name: Span<UInt8>) -> Int? {
            for index in 0..<_pairs.count {
                let matched = _pairs[index].name.withUTF8Span { bytes in
                    bytesEqual(bytes, name)
                }
                if matched { return index }
            }
            return nil
        }

        /// A copy of the name at `index`.
        public func name(at index: Int) -> UniqueString {
            _pairs[index].name.clone()
        }

        /// A copy of the value at `index`.
        public func value(at index: Int) -> UniqueString {
            _pairs[index].value.clone()
        }

        /// A copy of the value for `name`, or nil.
        public func value(for name: Span<UInt8>) -> UniqueString? {
            guard let index = index(of: name) else { return nil }
            return _pairs[index].value.clone()
        }

        /// Replaces `name` in place, or appends it.
        public mutating func set(_ name: Span<UInt8>, to value: Span<UInt8>) {
            if let index = index(of: name) {
                _pairs[index] = Pair(
                    name: _pairs[index].name.clone(),
                    value: UniqueString(copying: value))
            } else {
                _pairs.append(Pair(
                    name: UniqueString(copying: name),
                    value: UniqueString(copying: value)))
            }
        }

        @discardableResult
        public mutating func remove(_ name: Span<UInt8>) -> Bool {
            guard let index = index(of: name) else { return false }
            _pairs.remove(at: index)
            return true
        }

        public func isEqual(to other: borrowing Query) -> Bool {
            guard _pairs.count == other._pairs.count else { return false }
            for index in 0..<_pairs.count {
                guard _pairs[index].name == other._pairs[index].name,
                      _pairs[index].value == other._pairs[index].value
                else {
                    return false
                }
            }
            return true
        }
    }

    public var scheme: Scheme?
    /// Empty when there is no host.
    var _host: UniqueString
    public var port: Int?
    var _path: UniqueString
    /// Empty when there is no query.
    var _query: Query
    /// Empty when there is no fragment.
    var _fragment: UniqueString

    /// Empty when there is no host.
    public var host: UniqueString {
        _read { yield _host }
        _modify { yield &_host }
    }

    public var path: UniqueString {
        _read { yield _path }
        _modify { yield &_path }
    }

    /// Empty when there is no query.
    public var query: Query {
        _read { yield _query }
        _modify { yield &_query }
    }

    /// Empty when there is no fragment.
    public var fragment: UniqueString {
        _read { yield _fragment }
    }

    public init(
        scheme: Scheme? = nil,
        host: consuming UniqueString = UniqueString(),
        port: Int? = nil,
        path: consuming UniqueString = UniqueString(),
        query: consuming Query = Query(),
        fragment: consuming UniqueString = UniqueString()
    ) {
        self.scheme = scheme
        self._host = host
        self.port = port
        self._path = path
        self._query = query
        self._fragment = fragment
    }
}

// MARK: - Comparison

extension URL {
    /// Same scheme, host, port, path and query; the fragment is ignored, as
    /// a request target does not carry it.
    public func isEqual(to other: borrowing URL) -> Bool {
        scheme == other.scheme
            && _host == other._host
            && port == other.port
            && _path == other._path
            && _query.isEqual(to: other._query)
    }
}

// MARK: - Writing

extension URL {
    /// Writes the URL as text, without percent-encoding.
    ///
    /// The components are stored decoded, so this is the inverse of parsing
    /// for every input whose escapes decode to the same text.
    public func write(to output: inout UniqueArray<UInt8>) {
        if let scheme = self.scheme {
            append(scheme.rawValue, to: &output)
            append("://", to: &output)
        }
        if !_host.isEmpty {
            _host.withUTF8Span { output.append(copying: $0) }
            if let port = self.port {
                output.append(.colon)
                append(String(describing: port), to: &output)
            }
        }
        _path.withUTF8Span { output.append(copying: $0) }
        if !_query.isEmpty {
            output.append(.question)
            // Raw, like the old `description`: the components are stored
            // decoded, so this is the inverse of parsing. `Query.write(to:)`
            // is the percent-encoded form.
            for index in 0..<_query._pairs.count {
                if index > 0 { output.append(.ampersand) }
                _query._pairs[index].name.withUTF8Span {
                    output.append(copying: $0)
                }
                output.append(.equals)
                _query._pairs[index].value.withUTF8Span {
                    output.append(copying: $0)
                }
            }
        }
        if !_fragment.isEmpty {
            output.append(.numberSign)
            _fragment.withUTF8Span { output.append(copying: $0) }
        }
    }

    /// Writes the path, percent-encoded.
    public func writePath(to output: inout UniqueArray<UInt8>) {
        output.append(copying: URL.encode(
            _path,
            allowedCharacters: .pathAllowed
        ).span)
    }

    /// Writes `?query`, percent-encoded, when there is a query.
    public func writeQuery(to output: inout UniqueArray<UInt8>) {
        guard !_query.isEmpty else { return }
        output.append(.question)
        _query.write(to: &output)
    }

    /// The URL as text.
    public func string() -> UniqueString {
        var output = UniqueArray<UInt8>()
        write(to: &output)
        return UniqueString(taking: output)
    }
}

extension URL.Query {
    /// The pairs as `name=value&name=value`, percent-encoded.
    public func encode() -> UniqueArray<UInt8> {
        var output = UniqueArray<UInt8>()
        write(to: &output)
        return output
    }

    /// Writes the pairs as `name=value&name=value`, percent-encoded.
    public func write(to output: inout UniqueArray<UInt8>) {
        for index in 0..<_pairs.count {
            if index > 0 {
                output.append(.ampersand)
            }
            output.append(copying: URL.encode(
                _pairs[index].name,
                allowedCharacters: .queryPartAllowed
            ).span)
            output.append(.equals)
            output.append(copying: URL.encode(
                _pairs[index].value,
                allowedCharacters: .queryPartAllowed
            ).span)
        }
    }
}

// MARK: - Helpers

@inline(always)
func append(_ text: String, to output: inout UniqueArray<UInt8>) {
    for byte in text.utf8 {
        output.append(byte)
    }
}

@inline(always)
func bytesEqual(_ lhs: Span<UInt8>, _ rhs: Span<UInt8>) -> Bool {
    guard lhs.count == rhs.count else { return false }
    for index in 0..<lhs.count where lhs[index] != rhs[index] {
        return false
    }
    return true
}
