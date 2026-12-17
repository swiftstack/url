import Testing

import UniqueString
import URL

private func text(_ value: borrowing UniqueString) -> String {
    value.withUTF8Span { span in
        span.withUnsafeBufferPointer { String(decoding: $0, as: UTF8.self) }
    }
}

@Test("Encode")
func encode() async throws {
    let encoded = Punycode.encode(domain: "привет.рф")
    #expect(text(encoded) == "xn--b1agh1afp.xn--p1ai")
}

@Test("Decode")
func decode() async throws {
    let decoded = Punycode.decode(domain: "xn--b1agh1afp.xn--p1ai")
    #expect(text(decoded) == "привет.рф")
}

@Test("EncodeMixedCase")
func encodeMixedCase() async throws {
    let encoded = Punycode.encode(domain: "Привет.рф")
    #expect(text(encoded) == "xn--r0a2bjk3bp.xn--p1ai")
}

@Test("DecodeMixedCase")
func decodeMixedCase() async throws {
    let decoded = Punycode.decode(domain: "xn--r0a2bjk3bp.xn--p1ai")
    #expect(text(decoded) == "Привет.рф")
}

@Test("EncodeMixedASCII")
func encodeMixedASCII() async throws {
    let encoded = Punycode.encode(domain: "hello-мир.рф")
    #expect(text(encoded) == "xn--hello--upf5a1b.xn--p1ai")
}

@Test("DecodeMixedASCII")
func decodeMixedASCII() async throws {
    let decoded = Punycode.decode(domain: "xn--hello--upf5a1b.xn--p1ai")
    #expect(text(decoded) == "hello-мир.рф")
}
