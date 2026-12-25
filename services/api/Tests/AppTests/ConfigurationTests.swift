@testable import App
import Foundation
import Logging
import Testing
import Vapor

@Suite("Configuration and logging")
struct ConfigurationTests {
    @Test("Defaults when nothing is set")
    func defaults() throws {
        let config = try AppConfig.load(environment: .development) { _ in nil }
        #expect(config.host == "127.0.0.1")
        #expect(config.port == 8080)
        #expect(config.databaseURL == nil)
        #expect(config.storage == nil)
        #expect(config.readinessTimeoutSeconds == 2)
        #expect(config.serviceVersion == "dev")
    }

    @Test("Values are read from the environment")
    func readsValues() throws {
        let values = [
            "API_HOST": "0.0.0.0",
            "API_PORT": "9090",
            "DATABASE_URL": "postgres://u:p@db:5432/x",
            "S3_ENDPOINT": "http://storage:9000", "S3_PUBLIC_ENDPOINT": "http://localhost:9000/", "S3_REGION": "eu-west-1", "S3_BUCKET": "b",
            "S3_ACCESS_KEY_ID": "id", "S3_SECRET_ACCESS_KEY": "not-a-secret", "ASSET_PUBLIC_BASE_URL": "https://cdn.example/x/",
            "READINESS_TIMEOUT_SECONDS": "1.5",
            "APP_VERSION": "abc123",
        ]
        let config = try AppConfig.load(environment: .development) { values[$0] }
        #expect(config == AppConfig(
            host: "0.0.0.0", port: 9090, databaseURL: "postgres://u:p@db:5432/x",
            readinessTimeoutSeconds: 1.5, serviceVersion: "abc123",
            storage: .s3(.init(
                endpoint: "http://storage:9000", publicEndpoint: "http://localhost:9000", region: "eu-west-1", bucket: "b", accessKeyID: "id", secretAccessKey: "not-a-secret"
            ), publicBaseURL: "https://cdn.example/x")
        ))
    }

    @Test("Storage: production needs real storage; half a configuration is refused")
    func storage() throws {
        func load(_ environment: Environment, _ values: [String: String]) throws -> StorageConfig? { try StorageConfig.load(environment: environment, port: 8080) { values[$0] } }
        #expect(throws: ConfigurationError.missing(key: "S3_BUCKET")) { try load(.production, [:]) }
        #expect(throws: ConfigurationError.missing(key: "ASSET_PUBLIC_BASE_URL")) { try load(.development, ["S3_BUCKET": "b"]) }
        #expect(throws: ConfigurationError.invalid(key: "ASSET_PUBLIC_BASE_URL", value: "cdn")) { try load(.development, ["S3_BUCKET": "b", "ASSET_PUBLIC_BASE_URL": "cdn"]) }
        #expect(throws: ConfigurationError.missing(key: "S3_SECRET_ACCESS_KEY")) {
            try load(.development, ["S3_BUCKET": "b", "ASSET_PUBLIC_BASE_URL": "https://c", "S3_ACCESS_KEY_ID": "id"])
        }
        #expect(throws: ConfigurationError.invalid(key: "STORAGE_DRIVER", value: "local-mock")) { try load(.production, ["STORAGE_DRIVER": "local-mock"]) }
        #expect(try load(.development, ["STORAGE_DRIVER": "local-mock"]) == .localMock(directory: ".local-storage-mock", baseURL: "http://localhost:8080"))
    }

    @Test("Invalid port is rejected", arguments: ["0", "70000", "http"])
    func invalidPort(_ port: String) {
        #expect(throws: ConfigurationError.invalid(key: "API_PORT", value: port)) {
            try AppConfig.load(environment: .development) { $0 == "API_PORT" ? port : nil }
        }
    }

    @Test("Production requires DATABASE_URL")
    func productionRequiresDatabase() {
        #expect(throws: ConfigurationError.missing(key: "DATABASE_URL")) {
            try AppConfig.load(environment: .production) { _ in nil }
        }
    }

    @Test("APP_ENV selects the environment unless --env is passed")
    func appEnv() {
        let detected = Environment(name: "development", arguments: ["App", "serve"])
        #expect(EnvironmentResolver.resolve(detected, processEnvironment: ["APP_ENV": "production"]) == .production)
        #expect(EnvironmentResolver.resolve(detected, processEnvironment: [:]) == .development)
        let flagged = Environment(name: "testing", arguments: ["App", "serve", "--env", "testing"])
        #expect(EnvironmentResolver.resolve(flagged, processEnvironment: ["APP_ENV": "production"]) == .testing)
    }

    @Test("Log format: explicit LOG_FORMAT wins, else JSON only in production")
    func logFormat() {
        #expect(LogFormat.resolve(explicit: nil, environment: .production) == .json)
        #expect(LogFormat.resolve(explicit: nil, environment: .development) == .text)
        #expect(LogFormat.resolve(explicit: "JSON", environment: .development) == .json)
        #expect(LogFormat.resolve(explicit: "text", environment: .production) == .text)
    }

    @Test("JSON log lines are single-line JSON with metadata")
    func jsonLogLine() throws {
        let collected = LogCollector()
        var handler = JSONLogHandler(label: "test") { collected.append($0) }
        handler.logLevel = .debug
        handler[metadataKey: "request-id"] = "req-1"
        var logger = Logger(label: "test", factory: { _ in handler })
        logger.logLevel = .debug
        logger.info("hello \"world\"", metadata: ["count": .stringConvertible(3), "tags": ["a", "b"]])

        let lines = collected.lines
        #expect(lines.count == 1)
        let line = try #require(lines.first)
        #expect(!line.contains("\n"))
        let json = try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
        #expect(json["level"] as? String == "info")
        #expect(json["label"] as? String == "test")
        #expect(json["message"] as? String == "hello \"world\"")
        #expect(json["timestamp"] is String)
        let metadata = try #require(json["metadata"] as? [String: Any])
        #expect(metadata["request-id"] as? String == "req-1")
        #expect(metadata["count"] as? String == "3")
        #expect(metadata["tags"] as? [String] == ["a", "b"])
    }
}

final class LogCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    func append(_ line: String) { lock.withLock { storage.append(line) } }
    var lines: [String] { lock.withLock { storage } }
}
