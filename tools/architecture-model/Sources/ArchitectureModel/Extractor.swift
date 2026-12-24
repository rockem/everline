import Foundation
import SwiftParser
import SwiftSyntax

/// Reads Swift sources and builds the `ArchitectureModel`. Names are matched textually (no type checking), so two
/// unrelated types with the same simple name are not told apart; such references are left out.
public enum ArchitectureExtractor {
    public static func extract(_ files: [SourceFile]) -> ArchitectureModel {
        let parsed = files.map { ($0, Parser.parse(source: $0.text)) }
        let declared = Declarations()
        for (file, tree) in parsed {
            Walker(file: file, tree: tree, declarations: declared, known: nil).walk(tree)
        }
        let known = Dictionary(grouping: declared.types.keys) { $0.split(separator: ".").last.map(String.init) ?? $0 }
        for (file, tree) in parsed {
            Walker(file: file, tree: tree, declarations: declared, known: known).walk(tree)
        }
        return ArchitectureModel(types: declared.types.values.sorted { $0.name < $1.name },
                                 edges: declared.edges.sorted { ($0.from, $0.to, $0.kind) < ($1.from, $1.to, $1.kind) })
    }
}

private final class Declarations {
    var types: [String: TypeInfo] = [:]
    var edges: Set<Edge> = []
    /// Owner, then property name, to the simple names of the types in the property's declared type. A body that
    /// reaches a type only through a property (`model.select()`) still uses that type.
    var propertyTypes: [String: [String: [String]]] = [:]
}

/// The simple names of the types written in a type annotation (`Model?`, `[Day: Notes]`, `() -> Day`).
private final class TypeNameCollector: SyntaxVisitor {
    private(set) var names: [String] = []

    init() {
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
        names.append(node.name.text)
        return .visitChildren
    }

    override func visit(_ node: MemberTypeSyntax) -> SyntaxVisitorContinueKind {
        names.append(node.name.text)
        return .visitChildren
    }
}

/// The names a function, closure or accessor binds for itself (parameters, local constants and variables, pattern
/// bindings), which hide a property of the same name inside it. Nested closures, functions and accessors bind in
/// frames of their own, so the collector does not look inside them.
private final class BoundNameCollector: SyntaxVisitor {
    private(set) var names: Set<String> = []
    private let root: SyntaxIdentifier

    init(root: some SyntaxProtocol) {
        self.root = root.id
        super.init(viewMode: .sourceAccurate)
    }

    private func enter(_ node: some SyntaxProtocol) -> SyntaxVisitorContinueKind {
        node.id == root ? .visitChildren : .skipChildren
    }

    override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind { enter(node) }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind { enter(node) }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind { enter(node) }

    override func visit(_ node: AccessorBlockSyntax) -> SyntaxVisitorContinueKind { enter(node) }

    override func visit(_ node: FunctionParameterSyntax) -> SyntaxVisitorContinueKind {
        names.insert((node.secondName ?? node.firstName).text)
        return .visitChildren
    }

    override func visit(_ node: ClosureParameterSyntax) -> SyntaxVisitorContinueKind {
        names.insert((node.secondName ?? node.firstName).text)
        return .visitChildren
    }

    override func visit(_ node: ClosureShorthandParameterSyntax) -> SyntaxVisitorContinueKind {
        names.insert(node.name.text)
        return .visitChildren
    }

    override func visit(_ node: IdentifierPatternSyntax) -> SyntaxVisitorContinueKind {
        names.insert(node.identifier.text)
        return .visitChildren
    }
}

private final class Walker: SyntaxVisitor {
    private let file: SourceFile
    private let converter: SourceLocationConverter
    private let declarations: Declarations
    /// Simple type name to the full names declared with it; nil in the first pass, which only collects declarations.
    private let known: [String: [String]]?
    /// The enclosing declarations, nil for ones that are not recorded (declared inside a body).
    private var stack: [String?] = []
    private var bodyDepth = 0
    /// The names bound by the enclosing functions, closures and accessors, innermost last.
    private var shadowed: [Set<String>] = []
    private var inheritanceDepth = 0

    init(file: SourceFile, tree: SourceFileSyntax, declarations: Declarations, known: [String: [String]]?) {
        self.file = file
        converter = SourceLocationConverter(fileName: file.path, tree: tree)
        self.declarations = declarations
        self.known = known
        super.init(viewMode: .sourceAccurate)
    }

    private var owner: String? { stack.last ?? nil }

    // MARK: Types

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node, name: node.name.text, kind: "struct")
    }

    override func visitPost(_: StructDeclSyntax) { stack.removeLast() }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node, name: node.name.text, kind: "class")
    }

    override func visitPost(_: ClassDeclSyntax) { stack.removeLast() }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node, name: node.name.text, kind: "enum")
    }

    override func visitPost(_: EnumDeclSyntax) { stack.removeLast() }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node, name: node.name.text, kind: "actor")
    }

    override func visitPost(_: ActorDeclSyntax) { stack.removeLast() }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node, name: node.name.text, kind: "protocol")
    }

    override func visitPost(_: ProtocolDeclSyntax) { stack.removeLast() }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node, name: node.extendedType.trimmedDescription, kind: "extension")
    }

    override func visitPost(_: ExtensionDeclSyntax) { stack.removeLast() }

    private func enter(_ node: some DeclGroupSyntax, name: String, kind: String) -> SyntaxVisitorContinueKind {
        guard bodyDepth == 0 else {
            stack.append(nil)
            return .visitChildren
        }
        let isExtension = kind == "extension"
        let full = isExtension || owner == nil ? name : "\(owner ?? "").\(name)"
        stack.append(full)
        guard known == nil else { return .visitChildren }
        var info = declarations.types[full] ?? TypeInfo(
            name: full, kind: kind, file: file.path,
            line: converter.location(for: node.positionAfterSkippingLeadingTrivia).line,
            access: Self.access(of: node.modifiers), attributes: [], doc: Self.doc(of: node), conformsTo: [],
            members: []
        )
        if info.kind == "extension", !isExtension {
            info.kind = kind
            info.file = file.path
            info.line = converter.location(for: node.positionAfterSkippingLeadingTrivia).line
            info.access = Self.access(of: node.modifiers)
            info.doc = Self.doc(of: node)
        }
        for inherited in node.inheritanceClause?.inheritedTypes ?? [] {
            let text = inherited.type.trimmedDescription
            if !info.conformsTo.contains(text) { info.conformsTo.append(text) }
        }
        for attribute in node.attributes.compactMap({ $0.as(AttributeSyntax.self) }) {
            let text = attribute.attributeName.trimmedDescription
            if !info.attributes.contains(text) { info.attributes.append(text) }
        }
        declarations.types[full] = info
        return .visitChildren
    }

    // MARK: Members

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        let generics = node.genericParameterClause?.trimmedDescription ?? ""
        record("func", node.name.text, "func \(node.name.text)\(generics)\(node.signature.trimmedDescription)",
               node.modifiers, in: node)
        bind(node)
        return .visitChildren
    }

    override func visitPost(_: FunctionDeclSyntax) { shadowed.removeLast() }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        let optional = node.optionalMark?.text ?? ""
        record("init", "init", "init\(optional)\(node.signature.trimmedDescription)", node.modifiers, in: node)
        bind(node)
        return .visitChildren
    }

    override func visitPost(_: InitializerDeclSyntax) { shadowed.removeLast() }

    private func bind(_ node: some SyntaxProtocol) {
        let collector = BoundNameCollector(root: node)
        collector.walk(node)
        shadowed.append(collector.names)
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        let kind = node.bindingSpecifier.text
        for binding in node.bindings {
            let name = binding.pattern.trimmedDescription
            let type = binding.typeAnnotation.map { ": \($0.type.trimmedDescription)" } ?? ""
            record(kind, name, "\(kind) \(name)\(type)", node.modifiers, in: node)
            rememberType(of: binding, named: name)
        }
        return .visitChildren
    }

    override func visit(_ node: EnumCaseDeclSyntax) -> SyntaxVisitorContinueKind {
        for element in node.elements {
            let parameters = element.parameterClause?.trimmedDescription ?? ""
            record("case", element.name.text, "case \(element.name.text)\(parameters)", node.modifiers, in: node)
        }
        return .visitChildren
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        record("typealias", node.name.text, "typealias \(node.name.text)", node.modifiers, in: node)
        return .visitChildren
    }

    private func record(_ kind: String, _ name: String, _ signature: String, _ modifiers: DeclModifierListSyntax,
                        in node: some SyntaxProtocol) {
        guard known == nil, bodyDepth == 0, let owner, var info = declarations.types[owner] else { return }
        let member = Member(kind: kind, name: name, signature: signature,
                            access: Self.memberAccess(of: modifiers, in: node),
                            isStatic: modifiers.contains { $0.name.text == "static" || $0.name.text == "class" })
        if !info.members.contains(member) {
            info.members.append(member)
            declarations.types[owner] = info
        }
    }

    // MARK: Dependencies

    override func visit(_: CodeBlockSyntax) -> SyntaxVisitorContinueKind {
        bodyDepth += 1
        return .visitChildren
    }

    override func visitPost(_: CodeBlockSyntax) { bodyDepth -= 1 }

    override func visit(_ node: AccessorBlockSyntax) -> SyntaxVisitorContinueKind {
        bodyDepth += 1
        bind(node)
        return .visitChildren
    }

    override func visitPost(_: AccessorBlockSyntax) {
        bodyDepth -= 1
        shadowed.removeLast()
    }

    override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        bodyDepth += 1
        bind(node)
        return .visitChildren
    }

    override func visitPost(_: ClosureExprSyntax) {
        bodyDepth -= 1
        shadowed.removeLast()
    }

    override func visit(_: InitializerClauseSyntax) -> SyntaxVisitorContinueKind {
        bodyDepth += 1
        return .visitChildren
    }

    override func visitPost(_: InitializerClauseSyntax) { bodyDepth -= 1 }

    override func visit(_: InheritanceClauseSyntax) -> SyntaxVisitorContinueKind {
        inheritanceDepth += 1
        return .visitChildren
    }

    override func visitPost(_: InheritanceClauseSyntax) { inheritanceDepth -= 1 }

    override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
        reference(node.name.text)
        return .visitChildren
    }

    override func visit(_ node: MemberTypeSyntax) -> SyntaxVisitorContinueKind {
        reference(node.name.text)
        return .visitChildren
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        let name = node.baseName.text
        reference(name)
        if bodyDepth > 0, let owner, let types = declarations.propertyTypes[owner]?[name],
           refersToOwnProperty(node, named: name) {
            types.forEach(reference)
        }
        return .visitChildren
    }

    /// `self.name`, `Self.name` and `self?.name` are the property; `other.name` is not; a bare `name` is unless
    /// something in scope binds it.
    private func refersToOwnProperty(_ node: DeclReferenceExprSyntax, named name: String) -> Bool {
        if let access = node.parent?.as(MemberAccessExprSyntax.self), access.declName.id == node.id {
            return Self.receiverName(of: access.base).map { $0 == "self" || $0 == "Self" } ?? false
        }
        return !shadowed.contains { $0.contains(name) }
    }

    /// The name a receiver expression starts from, looking through `?` and `!` (`self?`, `self!`).
    private static func receiverName(of base: ExprSyntax?) -> String? {
        var current = base
        while let expression = current {
            if let chained = expression.as(OptionalChainingExprSyntax.self) {
                current = chained.expression
            } else if let forced = expression.as(ForceUnwrapExprSyntax.self) {
                current = forced.expression
            } else {
                return expression.as(DeclReferenceExprSyntax.self)?.baseName.text
            }
        }
        return nil
    }

    private func rememberType(of binding: PatternBindingSyntax, named name: String) {
        guard known == nil, bodyDepth == 0, let owner, let annotation = binding.typeAnnotation else { return }
        let collector = TypeNameCollector()
        collector.walk(annotation.type)
        declarations.propertyTypes[owner, default: [:]][name, default: []] += collector.names
    }

    private func reference(_ simpleName: String) {
        guard let known, let owner, let targets = known[simpleName], targets.count == 1, let target = targets.first,
              target != owner else { return }
        let kind = inheritanceDepth > 0 ? "conforms" : (bodyDepth > 0 ? "uses" : "signature")
        declarations.edges.insert(Edge(from: owner, to: target, kind: kind))
    }

    // MARK: Helpers

    private static func access(of modifiers: DeclModifierListSyntax) -> String {
        explicitAccess(of: modifiers) ?? "internal"
    }

    private static func explicitAccess(of modifiers: DeclModifierListSyntax) -> String? {
        let levels = ["open", "public", "package", "internal", "fileprivate", "private"]
        let names = modifiers.filter { $0.detail == nil }.map(\.name.text)
        return levels.first { names.contains($0) }
    }

    /// A member without its own access level takes the one its enclosing declaration gives it: all of an extension's or
    /// protocol's, an enum case's from its enum, and from any other type only `private` and `fileprivate` (members of
    /// a `public` type are `internal` by default).
    private static func memberAccess(of modifiers: DeclModifierListSyntax, in node: some SyntaxProtocol) -> String {
        if let explicit = explicitAccess(of: modifiers) { return explicit }
        var parent = node.parent
        while let current = parent {
            if let group = current.asProtocol(DeclGroupSyntax.self) {
                let level = explicitAccess(of: group.modifiers) ?? "internal"
                let inherits = current.is(ExtensionDeclSyntax.self) || current.is(ProtocolDeclSyntax.self)
                    || node.is(EnumCaseDeclSyntax.self)
                return inherits || level == "private" || level == "fileprivate" ? level : "internal"
            }
            parent = current.parent
        }
        return "internal"
    }

    private static func doc(of node: some SyntaxProtocol) -> String {
        node.leadingTrivia.compactMap { piece -> String? in
            guard case let .docLineComment(text) = piece else { return nil }
            return text.dropFirst(3).trimmingCharacters(in: .whitespaces)
        }.joined(separator: " ")
    }
}
