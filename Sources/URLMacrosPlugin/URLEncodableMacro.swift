import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

struct URLEncodableMacro: MemberMacro, ExtensionMacro {
    static let name = "URLEncodable"

    static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard declaration.as(StructDeclSyntax.self) != nil else {
            throw MacroError.notAStruct(name, declaration.introducer.text)
        }
        return [
            try ExtensionDeclSyntax("extension \(type): URL.Encodable {}")
        ]
    }

    static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let structDecl = declaration.as(StructDeclSyntax.self) else {
            throw MacroError.notAStruct(name, declaration.introducer.text)
        }
        return memberDecls(for: structDecl)
    }

    static func memberDecls(for structDecl: StructDeclSyntax) -> [DeclSyntax] {
        let visibility = structDecl.isPublic ? "public " : ""
        let properties = rawProperties(of: structDecl)
        var lines = [
            "\(visibility)func encode(to encoder: inout URL.Encoder) throws {",
        ]
        for property in properties {
            lines.append("    encoder.encode(key: \"\(property.name)\")")
            lines.append("    try encoder.encode(self.\(property.memberAccess))")
        }
        lines.append("}")
        return [DeclSyntax(stringLiteral: lines.joined(separator: "\n"))]
    }
}
