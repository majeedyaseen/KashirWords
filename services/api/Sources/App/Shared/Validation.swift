import Foundation

/// Contract `ValidationIssue`.
struct ValidationIssue: Codable, Equatable, Sendable {
    enum Severity: String, Codable, Sendable { case error, warning }

    var severity: Severity = .error
    var code: String
    var message: String
    var entityType: String?
    var entityId: EntityID?
    /// Bracket notation path in the request body, e.g. `translations[0].value`.
    var field: String?
}

/// Collects every problem of a request body so an editor sees all of them at once (422 `details`).
struct Validator {
    private(set) var issues: [ValidationIssue] = []

    mutating func fail(_ field: String, _ code: String, _ message: String) {
        issues.append(ValidationIssue(code: code, message: message, field: field))
    }

    /// Trims, applies Unicode NFC and checks the length in Unicode scalars (as JSON Schema and
    /// PostgreSQL count). Returns the cleaned text.
    @discardableResult
    mutating func text(_ value: String, _ field: String, min: Int = 1, max: Int) -> String {
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        let length = cleaned.unicodeScalars.count
        if length < min {
            fail(field, "required", min == 1 ? "Must not be empty" : "Must be at least \(min) characters")
        } else if length > max {
            fail(field, "too_long", "Must be at most \(max) characters")
        }
        if cleaned.unicodeScalars.contains("\0") {
            fail(field, "invalid_value", "Contains a character that is not allowed")
        }
        return cleaned
    }

    /// Optional text: blank becomes nil.
    mutating func optionalText(_ value: String?, _ field: String, max: Int) -> String? {
        guard let value else { return nil }
        let cleaned = text(value, field, min: 0, max: max)
        return cleaned.isEmpty ? nil : cleaned
    }

    mutating func range(_ value: Int, _ field: String, _ allowed: ClosedRange<Int>) {
        if !allowed.contains(value) {
            fail(field, "invalid_value", "Must be between \(allowed.lowerBound) and \(allowed.upperBound)")
        }
    }

    mutating func unique<T: Hashable>(_ values: [T], _ field: String, _ message: String) {
        var seen = Set<T>()
        for (index, value) in values.enumerated() where !seen.insert(value).inserted {
            fail("\(field)[\(index)]", "invalid_value", message)
        }
    }

    func throwIfInvalid() throws {
        if !issues.isEmpty { throw APIError.validation(issues) }
    }
}

extension Array where Element == any CodingKey {
    /// `translations[0].value`
    var bracketPath: String {
        reduce(into: "") { path, key in
            if let index = key.intValue {
                path += "[\(index)]"
            } else {
                path += path.isEmpty ? key.stringValue : ".\(key.stringValue)"
            }
        }
    }
}
