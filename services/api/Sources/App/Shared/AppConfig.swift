import Vapor

/// Typed view of the environment variables the API reads. See `.env.example` (## Backend).
struct AppConfig: Sendable, Equatable {
    var host: String
    var port: Int
    var databaseURL: String?
    var storageHealthcheckURL: String?
    var readinessTimeoutSeconds: Double
    var serviceVersion: String

    static let defaultPort = 8080

    /// Loads configuration. `get` defaults to `Environment.get`, which sees values Vapor loaded
    /// from `.env` files as well as the process environment.
    static func load(
        environment: Environment,
        get: (String) -> String? = { Environment.get($0) }
    ) throws -> AppConfig {
        func value(_ key: String) -> String? {
            guard let raw = get(key)?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
                return nil
            }
            return raw
        }

        let port: Int
        if let rawPort = value("API_PORT") {
            guard let parsed = Int(rawPort), (1...65535).contains(parsed) else {
                throw ConfigurationError.invalid(key: "API_PORT", value: rawPort)
            }
            port = parsed
        } else {
            port = defaultPort
        }

        let timeout: Double
        if let rawTimeout = value("READINESS_TIMEOUT_SECONDS") {
            guard let parsed = Double(rawTimeout), parsed > 0, parsed <= 30 else {
                throw ConfigurationError.invalid(key: "READINESS_TIMEOUT_SECONDS", value: rawTimeout)
            }
            timeout = parsed
        } else {
            timeout = 2
        }

        let databaseURL = value("DATABASE_URL")
        if databaseURL == nil, environment == .production {
            throw ConfigurationError.missing(key: "DATABASE_URL")
        }

        return AppConfig(
            host: value("API_HOST") ?? "127.0.0.1",
            port: port,
            databaseURL: databaseURL,
            storageHealthcheckURL: value("S3_HEALTHCHECK_URL"),
            readinessTimeoutSeconds: timeout,
            serviceVersion: value("APP_VERSION") ?? "dev"
        )
    }
}

enum ConfigurationError: Error, CustomStringConvertible, Equatable {
    case missing(key: String)
    case invalid(key: String, value: String)

    var description: String {
        switch self {
        case .missing(let key): "Required environment variable \(key) is not set"
        case .invalid(let key, _): "Environment variable \(key) has an invalid value"
        }
    }
}

/// Maps `APP_ENV` (from `.env.example`) onto Vapor's environment when no `--env` flag is given.
enum EnvironmentResolver {
    static func resolve(_ detected: Environment, processEnvironment: [String: String]) -> Environment {
        let args = detected.arguments
        let hasFlag = args.contains { $0 == "--env" || $0 == "-e" || $0.hasPrefix("--env=") }
        guard !hasFlag, let name = processEnvironment["APP_ENV"], !name.isEmpty else {
            return detected
        }
        switch name.lowercased() {
        case "production", "prod": return Environment(name: "production", arguments: args)
        case "development", "dev": return Environment(name: "development", arguments: args)
        case "testing", "test": return Environment(name: "testing", arguments: args)
        default: return Environment(name: name, arguments: args)
        }
    }
}

extension Application {
    private struct AppConfigKey: StorageKey { typealias Value = AppConfig }

    var appConfig: AppConfig {
        get {
            guard let config = storage[AppConfigKey.self] else {
                fatalError("AppConfig accessed before configure(_:) ran")
            }
            return config
        }
        set { storage[AppConfigKey.self] = newValue }
    }
}
