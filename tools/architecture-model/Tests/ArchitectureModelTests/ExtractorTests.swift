@testable import ArchitectureModel
import XCTest

final class ExtractorTests: XCTestCase {
    private func extract(_ source: String) -> ArchitectureModel {
        ArchitectureExtractor.extract([SourceFile(path: "A.swift", text: source)])
    }

    private func type(_ name: String, in model: ArchitectureModel) throws -> TypeInfo {
        try XCTUnwrap(model.types.first { $0.name == name }, "no type \(name)")
    }

    func testListsTypesWithKindFileLineDocAndAttributes() throws {
        let model = extract("""
        import Foundation

        /// Holds the notes.
        /// Passive.
        @Observable
        final class Model {}

        protocol Store {}
        enum Mode {}
        """)

        let modelType = try type("Model", in: model)
        XCTAssertEqual(modelType.kind, "class")
        XCTAssertEqual(modelType.file, "A.swift")
        XCTAssertEqual(modelType.line, 5)
        XCTAssertEqual(modelType.doc, "Holds the notes. Passive.")
        XCTAssertEqual(modelType.attributes, ["Observable"])
        XCTAssertEqual(try type("Store", in: model).kind, "protocol")
        XCTAssertEqual(try type("Mode", in: model).kind, "enum")
        XCTAssertEqual(model.types.map(\.name), ["Mode", "Model", "Store"])
    }

    func testListsMembersWithSignatureAccessAndStatic() throws {
        let model = extract("""
        struct Day {
            let year: Int
            private var cache: [String: Int] = [:]
            static let zero = Day(year: 0)
            init(year: Int) { self.year = year }
            func adding(days: Int, to other: Day) -> Day { other }
            private func hidden() {}
        }
        enum Mode { case on, off(Int) }
        """)

        let members = try type("Day", in: model).members
        XCTAssertEqual(members.map(\.signature), [
            "let year: Int", "var cache: [String: Int]", "let zero", "init(year: Int)",
            "func adding(days: Int, to other: Day) -> Day", "func hidden()"
        ])
        XCTAssertEqual(members.map(\.access), ["internal", "private", "internal", "internal", "internal", "private"])
        XCTAssertEqual(members.map(\.isStatic), [false, false, true, false, false, false])
        XCTAssertEqual(try type("Mode", in: model).members.map(\.signature), ["case on", "case off(Int)"])
    }

    func testConformancesIncludeExternalTypes() throws {
        let model = extract("struct A: Equatable, Store {}\nprotocol Store {}")

        XCTAssertEqual(try type("A", in: model).conformsTo, ["Equatable", "Store"])
    }

    func testExtensionsMergeIntoTheirType() throws {
        let model = extract("""
        struct A { func one() {} }
        extension A: Sendable { func two() {} }
        extension Unknown { func three() {} }
        """)

        let merged = try type("A", in: model)
        XCTAssertEqual(merged.kind, "struct")
        XCTAssertEqual(merged.members.map(\.name), ["one", "two"])
        XCTAssertEqual(merged.conformsTo, ["Sendable"])
        XCTAssertEqual(try type("Unknown", in: model).kind, "extension")
    }

    func testTheDeclarationWinsOverAnExtensionSeenFirst() throws {
        let model = ArchitectureExtractor.extract([
            SourceFile(path: "A+Extras.swift", text: "extension A { func two() {} }"),
            SourceFile(path: "A.swift", text: "/// The A.\npublic struct A { func one() {} }")
        ])

        let merged = try type("A", in: model)
        XCTAssertEqual([merged.kind, merged.file, merged.access, merged.doc], ["struct", "A.swift", "public", "The A."])
        XCTAssertEqual(merged.line, 2)
        XCTAssertEqual(merged.members.map(\.name), ["two", "one"])
    }

    func testMembersTakeTheAccessOfTheirExtension() throws {
        let model = extract("""
        struct A {}
        private extension A {
            init(x: Int) {}
            public func shown() {}
        }
        """)

        XCTAssertEqual(try type("A", in: model).members.map(\.access), ["private", "public"])
    }

    func testMembersTakeTheAccessOfTheirType() throws {
        let model = extract("""
        private struct Hidden { let a: Int; init(a: Int) { self.a = a } }
        public struct Shown { let b: Int }
        public enum Mode { case one }
        """)

        XCTAssertEqual(try type("Hidden", in: model).members.map(\.access), ["private", "private"])
        XCTAssertEqual(try type("Shown", in: model).members.map(\.access), ["internal"])
        XCTAssertEqual(try type("Mode", in: model).members.map(\.access), ["public"])
    }

    func testCallingThroughAPropertyIsAUse() {
        let model = extract("""
        final class Model { func go() {} }
        final class Owner {
            private let model: Model
            private let spare: Model?
            func run() { model.go() }
        }
        final class Idle {
            private let model: Model
        }
        """)

        XCTAssertTrue(model.edges.contains { $0.from == "Owner" && $0.to == "Model" && $0.kind == "uses" })
        XCTAssertFalse(model.edges.contains { $0.from == "Idle" && $0.to == "Model" && $0.kind == "uses" })
    }

    func testOnlyTheOwnPropertyCountsAsAUse() {
        let model = extract("""
        struct Model { func go() {} }
        struct Param { let model: Model? = nil; func run(model: Int) { _ = model } }
        struct Local { let model: Model? = nil; func run() { let model = 1; _ = model } }
        struct Closure { let model: Model? = nil; func run() { _ = [1].map { model in model } } }
        struct Other { let model: Model? = nil; func run(other: Other) { other.model?.go() } }
        struct SelfRef { let model: Model? = nil; func run(model: Int) { self.model?.go() } }
        struct Bare { let model: Model? = nil; func run() { model?.go() } }
        """)

        func uses(_ owner: String) -> Bool {
            model.edges.contains { $0.from == owner && $0.to == "Model" && $0.kind == "uses" }
        }
        XCTAssertFalse(uses("Param"))
        XCTAssertFalse(uses("Local"))
        XCTAssertFalse(uses("Closure"))
        XCTAssertFalse(uses("Other"))
        XCTAssertTrue(uses("SelfRef"))
        XCTAssertTrue(uses("Bare"))
    }

    func testAClosureParameterDoesNotHideThePropertyOutsideTheClosure() {
        let model = extract("""
        struct Model { func go() {} }
        struct After { let model: Model? = nil; func run() { _ = [1].map { model in model }; model?.go() } }
        struct Inside { let model: Model? = nil; func run() { _ = [1].map { model in model } } }
        """)

        func uses(_ owner: String) -> Bool {
            model.edges.contains { $0.from == owner && $0.to == "Model" && $0.kind == "uses" }
        }
        XCTAssertTrue(uses("After"))
        XCTAssertFalse(uses("Inside"))
    }

    func testSelfAndOptionalChainingReachTheOwnProperty() {
        let model = extract("""
        struct Model { func go() {} }
        struct Static { static let model: Model? = nil; static func run() { Self.model?.go() } }
        final class Weak { let model: Model? = nil; func run() { _ = { [weak self] in self?.model?.go() } } }
        final class Forced { let model: Model? = nil; func run() { _ = { [unowned self] in self.model?.go() } } }
        """)

        func uses(_ owner: String) -> Bool {
            model.edges.contains { $0.from == owner && $0.to == "Model" && $0.kind == "uses" }
        }
        XCTAssertTrue(uses("Static"))
        XCTAssertTrue(uses("Weak"))
        XCTAssertTrue(uses("Forced"))
    }

    func testQualifiedTypeReferencesMakeEdges() {
        let model = extract("""
        struct Outer { struct Inner {} }
        struct Consumer { let x: Outer.Inner }
        """)

        XCTAssertTrue(model.edges.contains { $0.from == "Consumer" && $0.to == "Outer.Inner" })
    }

    func testNestedTypesGetQualifiedNames() throws {
        let model = extract("struct Outer { final class Inner { func work() {} } }")

        XCTAssertEqual(model.types.map(\.name), ["Outer", "Outer.Inner"])
        XCTAssertEqual(try type("Outer.Inner", in: model).members.map(\.name), ["work"])
        XCTAssertEqual(try type("Outer", in: model).members, [])
    }

    func testEdgesSeparateConformanceSignatureAndUse() {
        let model = extract("""
        protocol Store {}
        struct Day {}
        struct Theme { static let color = 1 }
        final class Persistor: Store {
            let day: Day
            func load() { _ = Theme.color }
        }
        """)

        XCTAssertEqual(model.edges, [
            Edge(from: "Persistor", to: "Day", kind: "signature"),
            Edge(from: "Persistor", to: "Store", kind: "conforms"),
            Edge(from: "Persistor", to: "Theme", kind: "uses")
        ])
    }

    func testNoEdgesToExternalTypesOrToSelf() {
        let model = extract("struct A { let x: String; func again() -> A { A() } }")

        XCTAssertEqual(model.edges, [])
    }

    func testLocalDeclarationsInsideBodiesAreNotMembers() throws {
        let model = extract("""
        struct A {
            func work() {
                struct Local { let hidden = 1 }
                func helper() {}
                let value = 1
            }
        }
        """)

        XCTAssertEqual(model.types.map(\.name), ["A"])
        XCTAssertEqual(try type("A", in: model).members.map(\.name), ["work"])
    }

    func testBothBranchesOfAConditionalAreReadAndMerged() throws {
        let model = extract("""
        #if os(macOS)
        final class View { var shared = 1; func mac() {} }
        #else
        final class View { var shared = 1; func ios() {} }
        #endif
        """)

        XCTAssertEqual(model.types.map(\.name), ["View"])
        XCTAssertEqual(try type("View", in: model).members.map(\.name), ["shared", "mac", "ios"])
    }
}
