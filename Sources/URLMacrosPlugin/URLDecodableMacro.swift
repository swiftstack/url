import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

struct URLDecodableMacro: MemberMacro, ExtensionMacro {
    static let name = "URLDecodable"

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
            try ExtensionDeclSyntax("extension \(type): URL.Decodable {}")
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
        return try memberDecls(for: structDecl)
    }
}
