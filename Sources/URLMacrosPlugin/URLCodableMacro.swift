import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

struct URLCodableMacro: MemberMacro, ExtensionMacro {
    static let name = "URLCodable"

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
            try ExtensionDeclSyntax(
                "extension \(type): URL.Encodable, URL.Decodable {}")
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
        var members = URLEncodableMacro.memberDecls(for: structDecl)
        members += try URLDecodableMacro.memberDecls(for: structDecl)
        return members
    }
}
