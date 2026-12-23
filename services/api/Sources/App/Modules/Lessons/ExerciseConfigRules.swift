/// Contract `ExerciseType`.
enum ExerciseType: String, Codable, CaseIterable, Sendable {
    case pictureRecognition, listenAndIdentify, wordRecognition, audioMatching, memoryMatching
    case dragDropMatching, wordDiscovery, quickChallenge, reviewChallenge
}

/// The rules of `contracts/schemas/exercise-<type>.schema.json` (v1), written in Swift so the server
/// needs neither the contract files nor a JSON Schema engine at run time. `ExerciseConfigRulesTests`
/// compares this table with the schema files, so the two cannot drift apart.
enum ExerciseConfigRule: Equatable, Sendable {
    case integer(ClosedRange<Int>, nullable: Bool = false)
    case text(length: ClosedRange<Int>)
    case choice(Set<String>)
    case boolean
    case uniqueUUIDs

    static func rules(for type: ExerciseType) -> [String: ExerciseConfigRule] {
        switch type {
        case .audioMatching, .dragDropMatching: ["pairCount": .integer(2...6)]
        case .memoryMatching: ["pairCount": .integer(2...8)]
        case .listenAndIdentify: ["maxReplays": .integer(0...10)]
        case .pictureRecognition: ["promptLanguage": .text(length: 2...35)]
        case .quickChallenge: ["timeLimitSeconds": .integer(5...60, nullable: true)]
        case .reviewChallenge: ["sourceLessonIds": .uniqueUUIDs, "weakWordsOnly": .boolean]
        case .wordDiscovery: [:]
        case .wordRecognition: [
            "promptScript": .choice(["Arab", "Deva", "Latn"]),
            "direction": .choice(["kashmiriToTranslation", "translationToKashmiri"]),
        ]
        }
    }

    static func validate(_ config: [String: JSONValue], for type: ExerciseType, field: String, _ validator: inout Validator) {
        let rules = rules(for: type)
        for (key, value) in config.sorted(by: { $0.key < $1.key }) {
            let path = "\(field).\(key)"
            guard let rule = rules[key] else {
                validator.fail(path, "invalid_value", "\(type.rawValue) has no such setting")
                continue
            }
            if let problem = rule.problem(with: value) { validator.fail(path, "invalid_value", problem) }
        }
    }

    private func problem(with value: JSONValue) -> String? {
        switch (self, value) {
        case (.integer(_, nullable: true), .null): nil
        case (.integer(let range, _), .integer(let number)) where range.contains(number): nil
        case (.integer(let range, _), _): "Must be a whole number between \(range.lowerBound) and \(range.upperBound)"
        case (.text(let length), .string(let text)) where length.contains(text.unicodeScalars.count) && !text.unicodeScalars.contains("\0"): nil
        case (.text(let length), _): "Must be text of \(length.lowerBound) to \(length.upperBound) characters"
        case (.choice(let options), .string(let text)) where options.contains(text): nil
        case (.choice(let options), _): "Must be one of \(options.sorted().joined(separator: ", "))"
        case (.boolean, .bool): nil
        case (.boolean, _): "Must be true or false"
        case (.uniqueUUIDs, .array(let values)): Self.areUniqueUUIDs(values) ? nil : "Must be a list of different IDs"
        case (.uniqueUUIDs, _): "Must be a list of different IDs"
        }
    }

    private static func areUniqueUUIDs(_ values: [JSONValue]) -> Bool {
        let ids = values.compactMap { value -> EntityID? in
            if case .string(let text) = value { return EntityID(text) }
            return nil
        }
        return ids.count == values.count && Set(ids).count == ids.count
    }
}
