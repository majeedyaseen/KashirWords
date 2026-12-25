import Foundation
import JSONSchema
import Yams

/// Loads `contracts/` from the repository and validates JSON against it (Draft 2020-12).
public enum Contract {
    public static let repoRoot: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // ContractTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // api
        .deletingLastPathComponent() // services
        .deletingLastPathComponent() // repo root
    public static let contractsDir = repoRoot.appending(path: "contracts")
    public static let examplesDir = contractsDir.appending(path: "examples")
    public static let schemasDir = contractsDir.appending(path: "schemas")

    public static let formatValidators: [any FormatValidator] = DefaultFormatValidators.all

    /// The OpenAPI document as Foundation JSON objects (read-only after load).
    public nonisolated(unsafe) static let openAPI: [String: Any] = {
        let url = contractsDir.appending(path: "openapi.yaml")
        let yaml = try! String(contentsOf: url, encoding: .utf8)
        return try! Yams.load(yaml: yaml) as! [String: Any]
    }()

    public static var components: [String: Any] { openAPI["components"] as! [String: Any] }
    public static var componentSchemas: [String: Any] { components["schemas"] as! [String: Any] }

    public static func jsonString(_ object: Any) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .fragmentsAllowed])
        return String(decoding: data, as: UTF8.self)
    }

    /// A schema that validates against `#/components/schemas/<name>` of openapi.yaml.
    public static func componentSchema(_ name: String) throws -> Schema {
        let root: [String: Any] = [
            "$schema": "https://json-schema.org/draft/2020-12/schema",
            "components": components,
            "$ref": "#/components/schemas/\(name)",
        ]
        return try Schema(instance: try jsonString(root), formatValidators: formatValidators)
    }

    public static func fileSchema(_ fileName: String) throws -> Schema {
        let text = try String(contentsOf: schemasDir.appending(path: fileName), encoding: .utf8)
        return try Schema(instance: text, formatValidators: formatValidators)
    }

    public static func validate(_ json: String, against schema: Schema) throws -> ValidationResult {
        schema.validate(try JSONValue.parse(json), at: .init())
    }

    public static func describe(_ result: ValidationResult) -> String {
        (try? result.renderedOutput(level: .basic)).flatMap { try? $0.serialized(options: .pretty) } ?? "\(result)"
    }

    public struct Example: Sendable {
        public let fileName: String
        public init(fileName: String) { self.fileName = fileName }
        public var schemaName: String { String(fileName.split(separator: "--").first!) }
        public var testDescription: String { fileName }
        public var url: URL { Contract.examplesDir.appending(path: fileName) }
        public func text() throws -> String { try String(contentsOf: url, encoding: .utf8) }
        public func object() throws -> Any { try JSONSerialization.jsonObject(with: Data(contentsOf: url)) }
    }

    public static let examples: [Example] = {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: examplesDir.path())) ?? []
        return names.filter { $0.hasSuffix(".json") }.sorted().map { Example(fileName: $0) }
    }()

    public static let schemaFiles: [String] = {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: schemasDir.path())) ?? []
        return names.filter { $0.hasSuffix(".schema.json") }.sorted()
    }()

    /// All `$ref` targets under a JSON node.
    public static func refs(in node: Any) -> [String] {
        if let dict = node as? [String: Any] {
            return dict.flatMap { key, value -> [String] in
                key == "$ref" ? [value as? String].compactMap { $0 } : refs(in: value)
            }
        }
        if let array = node as? [Any] { return array.flatMap(refs(in:)) }
        return []
    }

    /// Every `{"exerciseSequence": [...]}` step under a JSON node.
    public static func exerciseSteps(in node: Any) -> [[String: Any]] {
        if let dict = node as? [String: Any] {
            let own = (dict["exerciseSequence"] as? [[String: Any]]) ?? []
            return own + dict.values.flatMap(exerciseSteps(in:))
        }
        if let array = node as? [Any] { return array.flatMap(exerciseSteps(in:)) }
        return []
    }
}

/// The legacy content (read-only), wherever the iOS stream keeps it.
public enum LegacyContent {
    public static let appRoot: URL = {
        let candidates = ["apps/ios/KashirWords", "KashirWords"].map { Contract.repoRoot.appending(path: $0) }
        return candidates.first { FileManager.default.fileExists(atPath: $0.appending(path: "Learning/Content/lexicon.json").path()) } ?? candidates[1]
    }()

    public struct Entry: Decodable, Sendable {
        public let id: String
        public let category: String
        public let english: String
        public let kashmiriRoman: String
        public let audio: String
    }

    public static let lexicon: [String: Entry] = {
        struct File: Decodable { let words: [Entry] }
        let data = try! Data(contentsOf: appRoot.appending(path: "Learning/Content/lexicon.json"))
        let words = try! JSONDecoder().decode(File.self, from: data).words
        return Dictionary(uniqueKeysWithValues: words.map { ($0.id, $0) })
    }()
}
