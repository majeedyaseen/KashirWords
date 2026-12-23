@testable import App
import Crypto
import Foundation
import JSONSchema
import Testing

@Suite("Contract: openapi.yaml, schemas and examples")
struct ContractTests {
    @Test("openapi.yaml is OpenAPI 3.1 at 1.0.0-rc.1 and every $ref resolves")
    func openAPIRefsResolve() throws {
        #expect(Contract.openAPI["openapi"] as? String == "3.1.0")
        let info = try #require(Contract.openAPI["info"] as? [String: Any])
        #expect(info["version"] as? String == "1.0.0-rc.1")
        for ref in Set(Contract.refs(in: Contract.openAPI)) {
            #expect(ref.hasPrefix("#/"), "External ref \(ref)")
            var node: Any = Contract.openAPI
            for part in ref.dropFirst(2).split(separator: "/") {
                let next = (node as? [String: Any])?[String(part)]
                try #require(next != nil, "Unresolvable $ref \(ref)")
                node = next!
            }
        }
    }

    @Test("Every request and response body schema has at least one example")
    func everyBodySchemaHasExample() throws {
        let paths = try #require(Contract.openAPI["paths"] as? [String: Any])
        let referenced = Set(Contract.refs(in: paths).filter { $0.hasPrefix("#/components/schemas/") }.map { String($0.split(separator: "/").last!) })
        let responses = Contract.refs(in: Contract.components["responses"] as Any).filter { $0.hasPrefix("#/components/schemas/") }.compactMap { $0.split(separator: "/").last.map(String.init) }
        let enumsAndScalars: Set<String> = ["ContentStatus", "Script", "AssetKind", "AssetStatus", "AuditEntityType"]
        let exampled = Set(Contract.examples.map(\.schemaName))
        let missing = referenced.union(responses).subtracting(enumsAndScalars).subtracting(exampled)
        #expect(missing.isEmpty, "Body schemas without examples: \(missing.sorted())")
        #expect(Contract.examples.count >= 50)
    }

    @Test("Each example validates against its schema", arguments: Contract.examples)
    func exampleValidates(_ example: Contract.Example) throws {
        try #require(Contract.componentSchemas[example.schemaName] != nil, "No schema \(example.schemaName)")
        let result = try Contract.validate(try example.text(), against: try Contract.componentSchema(example.schemaName))
        #expect(result.isValid, "\(example.fileName):\n\(Contract.describe(result))")
    }

    @Test("The validator rejects broken documents (guards against vacuous passes)")
    func validatorRejectsInvalid() throws {
        let word = try Contract.componentSchema("Word")
        let good = try Contract.Example(fileName: "Word--brinjal.json").object() as! [String: Any]
        var missingField = good; missingField.removeValue(forKey: "translations")
        var badUUID = good; badUUID["id"] = "not-a-uuid"
        var badScript = good; badScript["writtenForms"] = [["script": "Cyrl", "value": "x", "verificationStatus": "legacy"]]
        var badDate = good; badDate["updatedAt"] = "yesterday"
        for (label, instance) in [("missing translations", missingField), ("bad uuid", badUUID), ("bad script", badScript), ("bad date-time", badDate)] {
            let result = try Contract.validate(try Contract.jsonString(instance), against: word)
            #expect(!result.isValid, "Validator accepted \(label)")
        }
        #expect(try Contract.validate(try Contract.jsonString(good), against: word).isValid)
    }

    @Test("Every JSON Schema file is a valid Draft 2020-12 schema", arguments: Contract.schemaFiles)
    func schemaFileIsValid(_ fileName: String) throws {
        let schema = try Contract.fileSchema(fileName)
        let result = try schema.validateAgainstMetaSchema()
        #expect(result.isValid, "\(fileName):\n\(Contract.describe(result))")
    }

    @Test("There is one exercise config schema per ExerciseType")
    func exerciseSchemaPerType() throws {
        let exerciseType = try #require(Contract.componentSchemas["ExerciseType"] as? [String: Any])
        let types = try #require(exerciseType["enum"] as? [String])
        #expect(Set(types.map { "exercise-\($0).schema.json" }).isSubset(of: Set(Contract.schemaFiles)))
        let eventType = try #require(Contract.componentSchemas["ProgressEventType"] as? [String: Any])
        let events = try #require(eventType["enum"] as? [String])
        #expect(Set(events.map { "progress-\($0).v1.schema.json" }).isSubset(of: Set(Contract.schemaFiles)))
    }

    @Test("Embedded exercise configs validate against their schemas")
    func exerciseConfigsValidate() throws {
        var checked = 0
        for example in Contract.examples {
            for step in Contract.exerciseSteps(in: try example.object()) {
                let type = try #require(step["type"] as? String)
                let result = try Contract.validate(try Contract.jsonString(step["config"] ?? [String: Any]()), against: try Contract.fileSchema("exercise-\(type).schema.json"))
                #expect(result.isValid, "\(example.fileName) \(type):\n\(Contract.describe(result))")
                checked += 1
            }
        }
        #expect(checked > 0)
    }

    @Test("Progress event payloads validate against progress-<type>.v<n> schemas")
    func progressPayloadsValidate() throws {
        let request = try Contract.Example(fileName: "ProgressSyncRequest--all-event-types.json").object() as! [String: Any]
        let events = try #require(request["events"] as? [[String: Any]])
        let types = Set(events.compactMap { $0["type"] as? String })
        #expect(types.count == 6, "The fixture should cover every event type")
        for event in events {
            let file = "progress-\(event["type"]!).v\(event["payloadVersion"]!).schema.json"
            let result = try Contract.validate(try Contract.jsonString(event["payload"]!), against: try Contract.fileSchema(file))
            #expect(result.isValid, "\(file):\n\(Contract.describe(result))")
        }
        // Personal data is never accepted: the legacy import schema rejects a nickname.
        let legacy = try #require(events.first { $0["type"] as? String == "legacyProgressImported" })
        var payload = try #require(legacy["payload"] as? [String: Any])
        payload["nickname"] = "Tester"
        let rejected = try Contract.validate(try Contract.jsonString(payload), against: try Contract.fileSchema("progress-legacyProgressImported.v1.schema.json"))
        #expect(!rejected.isValid)
    }
}

@Suite("Contract: examples match the legacy content (no invented content)")
struct ContractSeedTests {
    static func objects(withLegacyKeyIn node: Any) -> [[String: Any]] {
        if let dict = node as? [String: Any] {
            let own = dict["legacyKey"] is String ? [dict] : []
            return own + dict.values.flatMap(objects(withLegacyKeyIn:))
        }
        if let array = node as? [Any] { return array.flatMap(objects(withLegacyKeyIn:)) }
        return []
    }

    @Test("Seed IDs are the ADR-0003/ADR-0009 UUIDv5 of their legacy keys")
    func seedIDs() throws {
        var checked = 0
        for example in Contract.examples {
            for object in Self.objects(withLegacyKeyIn: try example.object()) {
                let key = object["legacyKey"] as! String
                let id = try #require(object["id"] as? String)
                let kind: UUIDv5.Kind
                if LegacyContent.lexicon[key] != nil { kind = .word }
                else if object["units"] != nil { kind = .course }
                else if object["lessonIds"] != nil { kind = .unit }
                else if object["wordIds"] != nil { kind = .lesson }
                else { kind = .category }
                #expect(id == UUIDv5.seedID(kind, key).uuidString.lowercased(), "\(example.fileName): \(kind) \(key)")
                checked += 1
            }
        }
        #expect(checked > 20)
    }

    @Test("Words carry the legacy romanised form and English translation verbatim")
    func wordsMatchLexicon() throws {
        var checked = 0
        for example in Contract.examples {
            for object in Self.objects(withLegacyKeyIn: try example.object()) {
                guard let entry = LegacyContent.lexicon[object["legacyKey"] as! String] else { continue }
                let forms = try #require(object["writtenForms"] as? [[String: Any]])
                #expect(forms.count == 1)
                #expect(forms.first?["script"] as? String == "Latn")
                #expect(forms.first?["value"] as? String == entry.kashmiriRoman)
                #expect(forms.first?["verificationStatus"] as? String == "legacy")
                let translations = try #require(object["translations"] as? [[String: Any]])
                #expect(translations.map { $0["value"] as? String } == [entry.english])
                #expect(object["audioAssetId"] as? String == UUIDv5.seedID(.asset, entry.audio).uuidString.lowercased())
                #expect(object["categoryIds"] as? [String] == [UUIDv5.seedID(.category, entry.category).uuidString.lowercased()])
                checked += 1
            }
        }
        #expect(checked >= 5)
    }

    @Test("Audio assets have the byte size and SHA-256 of the real MP3 files")
    func assetChecksums() throws {
        let byAssetID = Dictionary(uniqueKeysWithValues: LegacyContent.lexicon.values.map { (UUIDv5.seedID(.asset, $0.audio).uuidString.lowercased(), $0) })
        var checked = 0
        for example in Contract.examples where example.schemaName == "Asset" || example.schemaName == "ContentPackage" || example.schemaName == "ContentManifest" {
            let object = try example.object() as! [String: Any]
            let assets = (object["assets"] as? [[String: Any]]) ?? [object]
            for asset in assets {
                guard let id = asset["id"] as? String, let entry = byAssetID[id] else { continue }
                let data = try Data(contentsOf: LegacyContent.appRoot.appending(path: entry.audio))
                #expect(asset["byteSize"] as? Int == data.count, "\(example.fileName) \(entry.audio)")
                #expect(asset["sha256"] as? String == SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())
                checked += 1
            }
        }
        #expect(checked >= 11)
    }
}
