import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

// MARK: - Plugin

@main
struct URLMacros: CompilerPlugin {
    let providingMacros: [Macro.Type] = [
        URLEncodableMacro.self,
        URLDecodableMacro.self,
        URLCodableMacro.self,
    ]
}

// MARK: - Errors

enum MacroError: CustomStringConvertible, Error {
    case notAStruct(String, String)
    case propertyWithoutType(String, String)
    case unsupportedType(String, String, String)
    case letWithInitializer(String)

    var description: String {
        switch self {
        case .notAStruct(let macro, let kind):
            "\(macro) applies to a struct, not to \(kind)"
        case .propertyWithoutType(let macro, let name):
            "\(macro): property \(name) needs an explicit type; the macro cannot infer one"
        case .unsupportedType(let macro, let name, let type):
            "\(macro): property \(name) has type \(type), which this macro cannot read"
        case .letWithInitializer(let name):
            "property \(name) is a let with an initial value; it cannot be assigned in decode(from:)"
        }
    }
}

// MARK: - Properties

struct RawProperty {
    let name: String
    let memberAccess: String
    let typeSyntax: TypeSyntax?
    let isLetWithInitializer: Bool
}

func rawProperties(of declaration: StructDeclSyntax) -> [RawProperty] {
    var properties: [RawProperty] = []
    for member in declaration.memberBlock.members {
        guard
            let variable = member.decl.as(VariableDeclSyntax.self),
            !variable.isStaticOrClass
        else { continue }
        let isLet = variable.bindingSpecifier.tokenKind == .keyword(.let)
        for binding in variable.bindings {
            guard
                binding.accessorBlock == nil,
                let pattern = binding.pattern.as(IdentifierPatternSyntax.self)
            else { continue }
            let identifier = pattern.identifier
            properties.append(RawProperty(
                name: identifier.text,
                memberAccess: identifier.trimmedDescription,
                typeSyntax: binding.typeAnnotation?.type,
                isLetWithInitializer: isLet && binding.initializer != nil))
        }
    }
    return properties
}

// MARK: - Types

indirect enum PropertyType {
    case bool
    case int
    case uint
    case uniqueString
    case optional(PropertyType)

    init?(_ syntax: TypeSyntax) {
        if let optional = syntax.as(OptionalTypeSyntax.self) {
            guard let wrapped = PropertyType(optional.wrappedType) else {
                return nil
            }
            self = .optional(wrapped)
            return
        }

        if let identifier = syntax.as(IdentifierTypeSyntax.self) {
            let name = identifier.name.text
            if name == "Optional",
                let argument = identifier.genericArgumentClause?.arguments.first?
                    .argument.as(TypeSyntax.self)
            {
                guard let wrapped = PropertyType(argument) else {
                    return nil
                }
                self = .optional(wrapped)
                return
            }
            switch name {
            case "Bool": self = .bool
            case "Int": self = .int
            case "UInt": self = .uint
            case "UniqueString": self = .uniqueString
            default: return nil
            }
            return
        }

        return nil
    }
}

// MARK: - Shared helpers

func indent(_ text: String, by spaces: Int) -> String {
    let prefix = String(repeating: " ", count: spaces)
    return text.split(separator: "\n", omittingEmptySubsequences: false)
        .map { $0.isEmpty ? "" : prefix + $0 }
        .joined(separator: "\n")
}

extension VariableDeclSyntax {
    var isStaticOrClass: Bool {
        modifiers.contains { modifier in
            modifier.name.tokenKind == .keyword(.static)
                || modifier.name.tokenKind == .keyword(.class)
        }
    }
}

extension StructDeclSyntax {
    var isPublic: Bool {
        modifiers.contains { $0.name.tokenKind == .keyword(.public) }
    }
}

extension URLDecodableMacro {
    static func memberDecls(
        for structDecl: StructDeclSyntax
    ) throws -> [DeclSyntax] {
        let visibility = structDecl.isPublic ? "public " : ""
        let properties = rawProperties(of: structDecl)
        let locals = try properties.map { try decodeLocal(for: $0) }

        var members: [DeclSyntax] = []
        if !properties.isEmpty {
            members.append(
                DeclSyntax(stringLiteral: try helperInitializer(properties: properties)))
        }

        var code =
            "\(visibility)static func decode(from decoder: inout URL.Decoder) throws -> Self {\n"
        for local in locals {
            code += indent(local, by: 4)
            code += "\n"
        }
        if properties.isEmpty {
            code += "    return Self()\n"
        } else {
            let arguments = properties.map { property in
                "url_\(property.name): \(localName(for: property))"
            }.joined(separator: ", ")
            code += "    return Self(\(arguments))\n"
        }
        code += "}"
        members.append(DeclSyntax(stringLiteral: code))
        return members
    }
}

private func localName(for property: RawProperty) -> String {
    "_urlValue_\(property.name)"
}

private func helperInitializer(properties: [RawProperty]) throws -> String {
    var parameters: [String] = []
    var assignments: [String] = []
    for property in properties {
        guard let typeSyntax = property.typeSyntax else {
            throw MacroError.propertyWithoutType(
                URLDecodableMacro.name,
                property.name)
        }
        let label = "url_\(property.name)"
        parameters.append(
            "\(label): consuming \(typeSyntax.trimmedDescription)")
        assignments.append(
            "    self.\(property.memberAccess) = \(label)")
    }
    let parameterList = parameters.joined(separator: ", ")
    let body = assignments.joined(separator: "\n")
    return """
    private init(\(parameterList)) {
    \(body)
    }
    """
}

private func decodeLocal(for property: RawProperty) throws -> String {
    guard let typeSyntax = property.typeSyntax else {
        throw MacroError.propertyWithoutType(
            URLDecodableMacro.name,
            property.name)
    }
    if property.isLetWithInitializer {
        throw MacroError.letWithInitializer(property.name)
    }
    guard let type = PropertyType(typeSyntax) else {
        throw MacroError.unsupportedType(
            URLDecodableMacro.name,
            property.name,
            typeSyntax.trimmedDescription)
    }

    let key = "\"\(property.name)\""
    let value = localName(for: property)
    switch type {
    case .bool:
        return "let \(value) = try decoder.requireBool(\(key))"
    case .int:
        return "let \(value) = try decoder.requireInt(\(key))"
    case .uint:
        return "let \(value) = try decoder.requireUInt(\(key))"
    case .uniqueString:
        return "let \(value) = try decoder.requireString(\(key))"
    case .optional(let wrapped):
        guard let expression = optionalExpression(wrapped, key: key) else {
            throw MacroError.unsupportedType(
                URLDecodableMacro.name,
                property.name,
                typeSyntax.trimmedDescription)
        }
        return "let \(value) = \(expression)"
    }
}

private func optionalExpression(
    _ type: PropertyType,
    key: String
) -> String? {
    switch type {
    case .bool:
        return "try decoder.optionalBool(\(key))"
    case .int:
        return "try decoder.optionalInt(\(key))"
    case .uint:
        return "try decoder.optionalUInt(\(key))"
    case .uniqueString:
        return "try decoder.optionalString(\(key))"
    case .optional:
        return nil
    }
}
