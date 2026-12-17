import ASCII


struct Constants {
    static let lineEnd: [UInt8] = [.cr, .lf]
    static let minimumHeaderLength = ASCII("a:a\r\n").count
    static let minimumChunkLength = ASCII("0\r\n").count
}

extension Set where Element == UInt8 {
    init(_ string: String) {
        self.init()
        for byte in ASCII(string).span {
            insert(byte)
        }
    }

    static let letters = Set<UInt8>(
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")

    static let digits = Set<UInt8>(
        "0123456789")

    static let idnAllowed = letters.union(digits).union(Set<UInt8>(
        "-."))

    static let cookieAllowed =
        letters.union(digits).union(Set<UInt8>(
        "!#$%&'()*+,-./:<>?@[]^_`{|}~- "))

    static let pathAllowed =
        letters.union(digits).union(Set<UInt8>(
        "%!$&'()*+,-./:=@_~"))

    static let queryAllowed = pathAllowed.union(Set<UInt8>(";?"))
    static let queryPartAllowed = queryAllowed.subtracting(Set<UInt8>("=&"))
    static let fragmentAllowed = queryAllowed
}
