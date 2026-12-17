import Testing
import UniqueString

@testable import URL

// `#expect` cannot capture a ~Copyable value, so every check first reads the
// field into a plain value.

private func text(_ value: borrowing UniqueString) -> String {
    value.withUTF8Span { span in
        span.withUnsafeBufferPointer { String(decoding: $0, as: UTF8.self) }
    }
}

private func path(_ string: String) throws -> String {
    let url = try URL(string)
    return text(url.path)
}

private func query(_ string: String, _ name: String) throws -> String? {
    let url = try URL(string)
    let bytes = Array(name.utf8)
    guard let value = url.query.value(for: bytes.span) else { return nil }
    return text(value)
}

private func host(_ string: String) throws -> String {
    let url = try URL(string)
    return text(url.host)
}

private func port(_ string: String) throws -> Int? {
    let url = try URL(string)
    return url.port
}

private func scheme(_ string: String) throws -> URL.Scheme? {
    let url = try URL(string)
    return url.scheme
}

private func fragment(_ string: String) throws -> String {
    let url = try URL(string)
    return text(url.fragment)
}

private func string(_ string: String) throws -> String {
    let url = try URL(string)
    return text(url.string())
}

// MARK: - Tests

@Test("Path")
func pathTests() throws {
    #expect(try path("/test") == "/test")
    #expect(try path("domain.com") == "/")
    #expect(try path("domain.com/test") == "/test")
    #expect(try path("domain.com/test/") == "/test")
    #expect(try path("domain.com/test/#test") == "/test")
}

@Test("Query")
func queryTests() throws {
    #expect(try query("/test?query=true", "query") == "true")
    #expect(try query("/test?query=true", "missing") == nil)
}

@Test("Query mutation")
func queryMutation() throws {
    var url = try URL("/test?a=1&b=2")
    var name = Array("a".utf8)
    let initial = url.query.count
    #expect(initial == 2)

    url.query.set(name.span, to: Array("3".utf8).span)
    let afterSet = url.query.count
    #expect(afterSet == 2)
    guard let value = url.query.value(for: name.span) else {
        Issue.record("missing a")
        return
    }
    #expect(text(value) == "3")

    name = Array("b".utf8)
    let removed = url.query.remove(name.span)
    #expect(removed)
    let remaining = url.query.count
    #expect(remaining == 1)
    let removedAgain = url.query.remove(name.span)
    #expect(!removedAgain)
}

@Test("Host")
func hostTests() throws {
    #expect(try host("http://domain.com") == "domain.com")
    #expect(try host("domain.com") == "domain.com")
    #expect(try host("http://domain.com:8080") == "domain.com")
    #expect(try port("http://domain.com:8080") == 8080)
    #expect(try port("http://domain.com") == nil)
}

@Test("Scheme")
func schemeTests() throws {
    #expect(try scheme("http://domain.com/") == .http)
    #expect(try scheme("https://domain.com/") == .https)
    #expect(try scheme("domain.com/") == nil)
}

@Test("Fragment")
func fragmentTests() throws {
    #expect(try fragment("http://domain.com/#fragment") == "fragment")
    #expect(try fragment("http://domain.com/test/#fragment") == "fragment")
}

@Test("String")
func stringTests() throws {
    let urlString = "http://domain.com:8080/test?query=true#fragment"
    #expect(try string(urlString) == urlString)
}

@Test("URLEncoded")
func urlEncoded() throws {
    let urlString =
        "/%D0%BF%D1%80%D0%B8%D0%B2%D0%B5%D1%82-%D0%BC%D0%B8%D1%80?" +
        "%D0%BA%D0%BB%D1%8E%D1%87=" +
        "%D0%B7%D0%BD%D0%B0%D1%87%D0%B5%D0%BD%D0%B8%D0%B5&" +
        "%D0%BA%D0%BB%D1%8E%D1%872=" +
        "%D0%B7%D0%BD%D0%B0%D1%87%D0%B5%D0%BD%D0%B8%D0%B52"

    #expect(try path(urlString) == "/привет-мир")
    #expect(try query(urlString, "ключ") == "значение")
    #expect(try query(urlString, "ключ2") == "значение2")
}

@Test("Unicode")
func unicode() throws {
    let urlString = "http://domain.com:8080/тест?ключ=значение"
    #expect(try string(urlString) == urlString)
}

@Test("InvalidScheme")
func invalidScheme() throws {
    #expect(throws: URL.Error.invalidScheme) {
        try URL("htt://")
    }
}

@Test("Equality ignores the fragment")
func equality() throws {
    let first = try URL("http://domain.com/test?a=1#one")
    let second = try URL("http://domain.com/test?a=1#two")
    let third = try URL("http://domain.com/test?a=2")
    let same = first.isEqual(to: second)
    #expect(same)
    let different = first.isEqual(to: third)
    #expect(!different)
}
