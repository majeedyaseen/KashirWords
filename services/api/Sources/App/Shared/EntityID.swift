import Foundation

/// A UUID that is always written in lowercase, as in `contracts/examples` and the seed package.
/// (Foundation encodes `UUID` in uppercase, which would break clients that compare strings.)
struct EntityID: Hashable, Sendable, Codable, CustomStringConvertible {
    let uuid: UUID

    init(_ uuid: UUID) { self.uuid = uuid }

    init?(_ string: String) {
        guard let uuid = UUID(uuidString: string) else { return nil }
        self.uuid = uuid
    }

    static func random() -> EntityID { EntityID(UUID()) }

    var description: String { uuid.uuidString.lowercased() }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let id = EntityID(raw) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected a UUID")
        }
        self = id
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

/// Encodes a nil value as an explicit JSON `null` instead of omitting the key. Missing keys decode as nil.
@propertyWrapper
struct ExplicitNull<Value: Codable & Sendable>: Codable, Sendable {
    var wrappedValue: Value?

    init(wrappedValue: Value?) { self.wrappedValue = wrappedValue }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        wrappedValue = container.decodeNil() ? nil : try container.decode(Value.self)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        if let wrappedValue {
            try container.encode(wrappedValue)
        } else {
            try container.encodeNil()
        }
    }
}

extension ExplicitNull: Equatable where Value: Equatable {}

extension KeyedDecodingContainer {
    func decode<Value>(_ type: ExplicitNull<Value>.Type, forKey key: Key) throws -> ExplicitNull<Value> {
        try decodeIfPresent(type, forKey: key) ?? ExplicitNull(wrappedValue: nil)
    }
}
