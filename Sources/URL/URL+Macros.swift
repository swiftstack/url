
// MARK: - Macros

/// Generates `encode(to:)` for a flat struct in URL form encoding.
@attached(member, names: named(encode))
@attached(extension, conformances: URL.Encodable)
public macro URLEncodable() = #externalMacro(
    module: "URLMacrosPlugin",
    type: "URLEncodableMacro")

/// Generates `decode(from:)` for a flat struct in URL form encoding.
@attached(member, names: named(init), named(decode))
@attached(extension, conformances: URL.Decodable)
public macro URLDecodable() = #externalMacro(
    module: "URLMacrosPlugin",
    type: "URLDecodableMacro")

/// Generates both directions for a flat struct in URL form encoding.
@attached(member, names: named(encode), named(init), named(decode))
@attached(extension, conformances: URL.Encodable, URL.Decodable)
public macro URLCodable() = #externalMacro(
    module: "URLMacrosPlugin",
    type: "URLCodableMacro")
