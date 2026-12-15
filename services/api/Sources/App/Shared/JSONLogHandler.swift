import Foundation
import Logging
import NIOConcurrencyHelpers
import Vapor

enum LogFormat: String, Sendable {
    case json, text

    /// `LOG_FORMAT=json|text` wins; otherwise JSON in production, text elsewhere.
    static func resolve(explicit: String?, environment: Environment) -> LogFormat {
        if let explicit, let format = LogFormat(rawValue: explicit.lowercased()) {
            return format
        }
        return environment == .production ? .json : .text
    }
}

/// A swift-log handler that writes one JSON object per line — the structured format used in
/// Docker and deployed environments. Keys: timestamp, level, label, message, source, metadata.
struct JSONLogHandler: LogHandler {
    typealias Sink = @Sendable (String) -> Void

    let label: String
    var logLevel: Logger.Level = .info
    var metadata: Logger.Metadata = [:]
    private let sink: Sink

    init(label: String, sink: @escaping Sink = JSONLogHandler.standardOutput) {
        self.label = label
        self.sink = sink
    }

    subscript(metadataKey key: String) -> Logger.Metadata.Value? {
        get { metadata[key] }
        set { metadata[key] = newValue }
    }

    func log(event: LogEvent) {
        var merged = metadata
        if let explicitMetadata = event.metadata {
            merged.merge(explicitMetadata) { _, new in new }
        }
        if let error = event.error {
            merged["error"] = .string(String(describing: error))
        }
        let entry = Self.render(
            timestamp: Date(),
            level: event.level,
            label: label,
            message: event.message.description,
            source: event.source,
            metadata: merged
        )
        sink(entry)
    }

    static func render(
        timestamp: Date,
        level: Logger.Level,
        label: String,
        message: String,
        source: String,
        metadata: Logger.Metadata
    ) -> String {
        var object: [String: JSONLogValue] = [
            "timestamp": .string(timestamp.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted))),
            "level": .string(level.rawValue),
            "label": .string(label),
            "message": .string(message),
            "source": .string(source),
        ]
        if !metadata.isEmpty {
            object["metadata"] = .object(metadata.mapValues(JSONLogValue.init))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(object), let line = String(data: data, encoding: .utf8) else {
            return #"{"level":"error","message":"failed to encode log entry"}"#
        }
        return line
    }

    private static let outputLock = NIOLock()

    static let standardOutput: Sink = { line in
        outputLock.withLock {
            FileHandle.standardOutput.write(Data((line + "\n").utf8))
        }
    }
}

/// JSON representation of swift-log metadata values.
indirect enum JSONLogValue: Encodable, Equatable {
    case string(String)
    case array([JSONLogValue])
    case object([String: JSONLogValue])

    init(_ value: Logger.MetadataValue) {
        switch value {
        case .string(let string): self = .string(string)
        case .stringConvertible(let convertible): self = .string(convertible.description)
        case .array(let values): self = .array(values.map(JSONLogValue.init))
        case .dictionary(let dictionary): self = .object(dictionary.mapValues(JSONLogValue.init))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let string): try container.encode(string)
        case .array(let values): try container.encode(values)
        case .object(let object): try container.encode(object)
        }
    }
}
