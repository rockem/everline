/// The architecture of a code base as plain data: its types, what they offer and what depends on what.
public struct ArchitectureModel: Codable, Equatable {
    public var types: [TypeInfo]
    public var edges: [Edge]
}

public struct TypeInfo: Codable, Equatable {
    /// Nested types are qualified: `NoteEditor.Coordinator`.
    public var name: String
    /// `struct`, `class`, `enum`, `protocol`, `actor`, or `extension` (an extension of a type declared elsewhere).
    public var kind: String
    public var file: String
    public var line: Int
    public var access: String
    public var attributes: [String]
    public var doc: String
    /// Every type in the inheritance clause, including ones the code base does not declare (`View`, `Equatable`).
    public var conformsTo: [String]
    public var members: [Member]
}

public struct Member: Codable, Equatable {
    /// `func`, `init`, `var`, `let`, `case` or `typealias`.
    public var kind: String
    public var name: String
    public var signature: String
    public var access: String
    public var isStatic: Bool
}

/// `from` depends on `to`, both declared in the code base. `kind` is `conforms` (inheritance clause), `signature`
/// (a type in a member declaration) or `uses` (a type referenced inside a body or an initial value).
public struct Edge: Codable, Hashable {
    public var from: String
    // swiftlint:disable:next identifier_name
    public var to: String
    public var kind: String
}

public struct SourceFile {
    public let path: String
    public let text: String

    public init(path: String, text: String) {
        self.path = path
        self.text = text
    }
}
