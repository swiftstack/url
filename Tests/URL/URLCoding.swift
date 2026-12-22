import Testing
import UniqueString
import URL


@URLCodable
private struct Profile: ~Copyable {
    var name: UniqueString
    var age: Int
    var active: Bool

    init(name: consuming UniqueString, age: Int, active: Bool) {
        self.name = name
        self.age = age
        self.active = active
    }
}

@URLCodable
private struct Note: ~Copyable {
    var text: UniqueString
    var tag: UniqueString?

    init(text: consuming UniqueString, tag: consuming UniqueString? = nil) {
        self.text = text
        self.tag = tag
    }
}

@Test("URLFormEncodeDecode")
private func urlFormEncodeDecode() throws {
    let profile = Profile(
        name: UniqueString("Alice Smith"),
        age: 42,
        active: true)
    let bytes = try URL.encode(profile)
    let encoded = UniqueString(copying: bytes.span)
    let expected = UniqueString("name=Alice%20Smith&age=42&active=true")
    let matches = encoded.equals(expected)
    #expect(matches)

    var input = UniqueArray<UInt8>()
    expected.withUTF8Span { input.append(copying: $0) }
    let decoded = try URL.decode(Profile.self, from: input.span)
    let nameMatches = decoded.name.equals(UniqueString("Alice Smith"))
    #expect(nameMatches)
    let age = decoded.age
    let active = decoded.active
    #expect(age == 42)
    #expect(active)
}

@Test("URLFormOptional")
private func urlFormOptional() throws {
    let note = Note(text: UniqueString("hello"))
    let bytes = try URL.encode(note)
    let encoded = UniqueString(copying: bytes.span)
    let expected = UniqueString("text=hello")
    let matches = encoded.equals(expected)
    #expect(matches)

    let withTag = Note(
        text: UniqueString("hello"),
        tag: UniqueString("news"))
    let tagBytes = try URL.encode(withTag)
    let tagEncoded = UniqueString(copying: tagBytes.span)
    let tagExpected = UniqueString("text=hello&tag=news")
    let tagMatches = tagEncoded.equals(tagExpected)
    #expect(tagMatches)

    var input = UniqueArray<UInt8>()
    tagExpected.withUTF8Span { input.append(copying: $0) }
    let decoded = try URL.decode(Note.self, from: input.span)
    let textMatches = decoded.text.equals(UniqueString("hello"))
    #expect(textMatches)
    let tag = decoded.tag
    let tagValueMatches = tag?.equals(UniqueString("news")) ?? false
    #expect(tagValueMatches)
}

@Test("URLFormMissingKey")
private func urlFormMissingKey() throws {
    let input = UniqueString("name=Alice")
    var bytes = UniqueArray<UInt8>()
    input.withUTF8Span { bytes.append(copying: $0) }
    #expect(throws: URL.DecodeError.keyNotFound) {
        _ = try URL.decode(Profile.self, from: bytes.span)
    }
}

@Test("URLFormInvalidNumber")
private func urlFormInvalidNumber() throws {
    let input = UniqueString("name=Alice&age=old&active=true")
    var bytes = UniqueArray<UInt8>()
    input.withUTF8Span { bytes.append(copying: $0) }
    #expect(throws: URL.DecodeError.invalidValue) {
        _ = try URL.decode(Profile.self, from: bytes.span)
    }
}
