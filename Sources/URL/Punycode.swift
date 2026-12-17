import ASCII
import UniqueString

public struct Punycode {
    public static let prefix = "xn--"

    private static let base = 36
    private static let tmin = 1
    private static let tmax = 26
    private static let skew = 38
    private static let damp = 700
    private static let initialBias = 72
    private static let initialN = 0x80
    private static let characters = InlineArray<36, UInt8> { index in
        index < 26
            ? .a &+ UInt8(index)
            : .zero &+ UInt8(index &- 26)
    }
    private static let asciiPrefix = InlineArray<4, UInt8>(utf8: "xn--")
}

// MARK: - Public

extension Punycode {
    /// The punycoded form of `domain`.
    public static func encode(domain: String) -> UniqueString {
        UniqueString(taking: encode(domain: domain.utf8Span.span))
    }

    /// The punycoded form of the UTF-8 `domain`.
    public static func encode(domain: Span<UInt8>) -> UniqueArray<UInt8> {
        if isASCII(domain) || isPunycode(domain) {
            return UniqueArray(copying: domain)
        }
        var result = UniqueArray<UInt8>()
        eachPart(of: domain) { part in
            if !result.isEmpty {
                result.append(.period)
            }
            if isASCII(part) {
                result.append(copying: part)
            } else {
                result.append(copying: encode(part).span)
            }
        }
        return result
    }

    /// The decoded text of `domain`.
    public static func decode(domain: String) -> UniqueString {
        decode(domain: domain.utf8Span.span)
    }

    /// The decoded text of the UTF-8 `domain`.
    public static func decode(domain: Span<UInt8>) -> UniqueString {
        var result = UniqueArray<UInt32>()
        eachPart(of: domain) { part in
            if result.count > 0 {
                result.append(UInt32(UInt8.period))
            }
            guard isPunycode(part) else {
                for index in 0..<part.count {
                    result.append(UInt32(part[index]))
                }
                return
            }
            for element in decode(part) {
                result.append(element)
            }
        }
        return utf8(result)
    }

    /// True when any label of `domain` is punycoded.
    public static func isEncoded(domain: String) -> Bool {
        isEncoded(domain: domain.utf8Span.span)
    }

    /// True when any label of the UTF-8 `domain` is punycoded.
    public static func isEncoded(domain: Span<UInt8>) -> Bool {
        var encoded = false
        eachPart(of: domain) { part in
            if isPunycode(part) {
                encoded = true
            }
        }
        return encoded
    }
}

// MARK: - Bytes

extension Punycode {
    /// Calls `body` for every dot-separated label.
    @inline(always)
    static func eachPart(
        of domain: Span<UInt8>,
        _ body: (Span<UInt8>) -> Void
    ) {
        var start = 0
        for index in 0...domain.count {
            guard index == domain.count || domain[index] == .period else {
                continue
            }
            body(domain.extracting(start..<index))
            start = index &+ 1
        }
    }

    static func isASCII(_ bytes: Span<UInt8>) -> Bool {
        for index in 0..<bytes.count where bytes[index] & 0x80 != 0 {
            return false
        }
        return true
    }

    static func isPunycode(_ bytes: Span<UInt8>) -> Bool {
        guard bytes.count >= asciiPrefix.count else { return false }
        for index in 0..<asciiPrefix.count
        where bytes[index] != asciiPrefix[index] {
            return false
        }
        return true
    }

    /// The code points of UTF-8 `bytes`, U+FFFD where a sequence is invalid.
    ///
    /// A tiny decoder instead of a `String` round trip: the standard library
    /// has no UTF-8 view over a `Span`, and the algorithm needs code points.
    static func codePoints(_ bytes: Span<UInt8>) -> UniqueArray<UInt32> {
        var result = UniqueArray<UInt32>(capacity: bytes.count)
        var index = 0
        while index < bytes.count {
            let first = bytes[index]
            let (width, initial): (Int, UInt32) = switch first {
            case 0x00...0x7f: (1, UInt32(first))
            case 0xc0...0xdf: (2, UInt32(first & 0x1f))
            case 0xe0...0xef: (3, UInt32(first & 0x0f))
            case 0xf0...0xf7: (4, UInt32(first & 0x07))
            default: (0, 0)
            }
            guard width != 0, index &+ width <= bytes.count else {
                result.append(0xFFFD)
                index &+= 1
                continue
            }
            var value = initial
            var valid = true
            for offset in 1..<width {
                let byte = bytes[index &+ offset]
                guard byte & 0xc0 == 0x80 else {
                    valid = false
                    break
                }
                value = value << 6 | UInt32(byte & 0x3f)
            }
            result.append(valid ? value : 0xFFFD)
            index &+= valid ? width : 1
        }
        return result
    }

    static func lastIndex(of byte: UInt8, in bytes: Span<UInt8>) -> Int? {
        guard !bytes.isEmpty else { return nil }
        var index = bytes.count &- 1
        while index >= 0 {
            if bytes[index] == byte {
                return index
            }
            index &-= 1
        }
        return nil
    }

    /// The UTF-8 text of decoded code points, U+FFFD for invalid ones.
    static func utf8(_ scalars: borrowing UniqueArray<UInt32>) -> UniqueString {
        var output = UniqueString()
        for index in 0..<scalars.count {
            if let scalar = UnicodeScalar(scalars[index]) {
                output.append(scalar)
            } else {
                output.append(UnicodeScalar(0xFFFD)!)
            }
        }
        return output
    }
}

// MARK: - Algorithm

extension Punycode {
    private static func encode(digit index: Int) -> UInt8 {
        characters[index]
    }

    private static func decode(character: UInt8) -> Int {
        let character = Int(character)
        switch character {
        case 48...57: return character - 22
        case 65...90: return character - 65
        case 97...122: return character - 97
        default: return base
        }
    }

    private static func adapt(
        delta: Int, numPoints: Int, firstTime: Bool
    ) -> Int {
        var delta = firstTime ? delta / damp : delta >> 1
        delta += delta / numPoints
        var k = 0
        while delta > ((base - tmin) * tmax) / 2 {
            delta /= base - tmin
            k += base
        }
        return k + (base - tmin + 1) * delta / (delta + skew)
    }

    private static func encode(_ input: Span<UInt8>) -> UniqueArray<UInt8> {
        // The algorithm works on code points.
        let input = codePoints(input)

        var output = UniqueArray<UInt8>(capacity: input.count &+ 8)
        output.append(copying: asciiPrefix.span)

        var handled = 0
        for codePoint in input where codePoint < 0x80 {
            output.append(UInt8(codePoint))
            handled += 1
        }
        let basic = handled
        if handled > 0 {
            output.append(.delimeter)
        }

        var n = initialN
        var delta = 0
        var bias = initialBias

        while handled < input.count {
            var m = Int.max
            for codePoint in input {
                let value = Int(codePoint)
                if value >= n && value < m {
                    m = value
                }
            }

            delta += (m - n) * (handled + 1)
            n = m

            for codePoint in input {
                let value = Int(codePoint)
                if value < n {
                    delta += 1
                    continue
                }
                guard value == n else {
                    continue
                }

                var q = delta
                var k = base
                while true {
                    let t: Int
                    switch k {
                    case ...bias: t = tmin
                    case (bias + tmax)...: t = tmax
                    default: t = k - bias
                    }

                    if q < t {
                        break
                    }

                    let code = t + (q - t) % (base - t)
                    output.append(encode(digit: code))
                    q = (q - t) / (base - t)
                    k += base
                }
                output.append(encode(digit: q))
                bias = adapt(
                    delta: delta,
                    numPoints: handled + 1,
                    firstTime: handled == basic)
                delta = 0
                handled += 1
            }

            delta += 1
            n += 1
        }

        return output
    }

    private static func decode(_ input: Span<UInt8>) -> UniqueArray<UInt32> {
        var output = UniqueArray<UInt32>(capacity: input.count)

        var index = asciiPrefix.count

        if let delimeter = lastIndex(of: .delimeter, in: input),
           delimeter > index {
            for position in index..<delimeter {
                output.append(UInt32(input[position]))
            }
            index = delimeter &+ 1
        }

        var i = 0
        var n = initialN
        var bias = initialBias
        var outputCount = output.count

        while index < input.count {
            let oldi = i
            var w = 1
            var k = base

            while true {
                let digit = decode(character: input[index])
                index &+= 1

                i += digit * w

                let t: Int
                switch k {
                case ...bias: t = tmin
                case (bias + tmax)...: t = tmax
                default: t = k - bias
                }

                if digit < t {
                    break
                }
                w *= base - t
                k += base
            }

            outputCount += 1
            bias = adapt(
                delta: i - oldi,
                numPoints: outputCount,
                firstTime: oldi == 0)

            n += i / outputCount
            i %= outputCount

            output.insert(UInt32(n), at: i)
            i += 1
        }

        return output
    }
}

extension UInt8 {
    fileprivate static let delimeter = UInt8(ascii: "-")
}
