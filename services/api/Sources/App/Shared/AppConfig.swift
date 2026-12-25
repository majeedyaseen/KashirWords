import Vapor

/// Typed view of the environment variables the API reads. See `.env.example` (## Backend).
struct AppConfig: Sendable, Equatable {
    var host: String
    var port: Int
    var databaseURL: String?
    var readinessTimeoutSeconds: Double
    var serviceVersion: String
    /// HMAC-SHA-256 key for access tokens. nil only outside production: a random key is then
    /// generated at start-up, so access tokens stop working after a restart.
    var jwtSigningKey: String?
    var accessTokenTTL: Int = 900
    var refreshTokenTTL: Int = 1_209_600
    /// Long, because an installation cannot sign in again: a child may not open the app for months.
    var installationRefreshTokenTTL: Int = 34_560_000
    var bcryptCost: Int = 12
    /// Trust the last `X-Forwarded-For` address (only behind a proxy that sets it).
    var trustProxyHeaders = false
    var rateLimits = RateLimits()
    /// nil: uploads and publishing answer 503.
    var storage: StorageConfig?
    /// Browser origins that may call the API (Studio). Empty: none.
    var corsAllowedOrigins: [String] = []
    /// Bearer token for `GET /metrics`. nil: the route does not exist.
    var metricsToken: String?
    /// Receives a short JSON report of unexpected errors. nil: errors are only logged.
    var errorWebhookURL: String?
    /// The API opens at most this many per CPU core.
    var databaseConnectionsPerCore = 4

    static let defaultPort = 8080
    static let minimumSigningKeyBytes = 32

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

        func positiveInt(_ key: String, default fallback: Int, max: Int) throws -> Int {
            guard let raw = value(key) else { return fallback }
            guard let parsed = Int(raw), (1...max).contains(parsed) else {
                throw ConfigurationError.invalid(key: key, value: raw)
            }
            return parsed
        }

        let signingKey = value("JWT_SIGNING_KEY")
        if let signingKey, signingKey.utf8.count < minimumSigningKeyBytes {
            throw ConfigurationError.invalid(key: "JWT_SIGNING_KEY", value: "too short")
        }
        if signingKey == nil, environment == .production {
            throw ConfigurationError.missing(key: "JWT_SIGNING_KEY")
        }

        let metricsToken = value("METRICS_TOKEN")
        if let metricsToken, metricsToken.utf8.count < minimumSigningKeyBytes {
            throw ConfigurationError.invalid(key: "METRICS_TOKEN", value: "too short")
        }
        let webhook = value("ERROR_WEBHOOK_URL")
        if let webhook, !(URL(string: webhook).map { ["http", "https"].contains($0.scheme) && $0.host != nil } ?? false) {
            // Not repeated: a webhook address is a secret.
            throw ConfigurationError.invalid(key: "ERROR_WEBHOOK_URL", value: "not a URL")
        }

        return AppConfig(
            host: value("API_HOST") ?? "127.0.0.1",
            port: port,
            databaseURL: databaseURL,
            readinessTimeoutSeconds: timeout,
            serviceVersion: value("APP_VERSION") ?? "dev",
            jwtSigningKey: signingKey,
            accessTokenTTL: try positiveInt("ACCESS_TOKEN_TTL_SECONDS", default: 900, max: 86_400),
            refreshTokenTTL: try positiveInt("REFRESH_TOKEN_TTL_SECONDS", default: 1_209_600, max: 7_776_000),
            installationRefreshTokenTTL: try positiveInt("INSTALLATION_REFRESH_TOKEN_TTL_SECONDS", default: 34_560_000, max: 157_680_000),
            trustProxyHeaders: value("TRUST_PROXY_HEADERS")?.lowercased() == "true",
            storage: try StorageConfig.load(environment: environment, port: port, value: value),
            corsAllowedOrigins: try CORSOriginsMiddleware.parse(value("CORS_ALLOWED_ORIGINS") ?? "", requireHTTPS: environment == .production),
            metricsToken: metricsToken,
            errorWebhookURL: webhook,
            databaseConnectionsPerCore: try positiveInt("DATABASE_CONNECTIONS_PER_CORE", default: 4, max: 50)
        )
    }
}

enum StorageConfig: Equatable, Sendable {
    /// `publicBaseURL` is where learners download `assets/`, `packages/` and `manifests/` (a CDN or the bucket).
    case s3(S3ObjectStorage.Configuration, publicBaseURL: String)
    /// Development and tests only; see `LocalStorageMock`.
    case localMock(directory: String, baseURL: String)

    static func load(environment: Environment, port: Int, value: (String) -> String?) throws -> StorageConfig? {
        func url(_ key: String) throws -> String? {
            guard let raw = value(key) else { return nil }
            guard let parsed = URL(string: raw), ["http", "https"].contains(parsed.scheme), parsed.host != nil else {
                throw ConfigurationError.invalid(key: key, value: raw)
            }
            return raw.hasSuffix("/") ? String(raw.dropLast()) : raw
        }

        switch value("STORAGE_DRIVER") ?? "s3" {
        case "s3":
            guard let bucket = value("S3_BUCKET") else {
                if environment == .production { throw ConfigurationError.missing(key: "S3_BUCKET") }
                return nil
            }
            guard let publicBaseURL = try url("ASSET_PUBLIC_BASE_URL") else { throw ConfigurationError.missing(key: "ASSET_PUBLIC_BASE_URL") }
            let id = value("S3_ACCESS_KEY_ID"), secret = value("S3_SECRET_ACCESS_KEY")
            if id != nil, secret == nil { throw ConfigurationError.missing(key: "S3_SECRET_ACCESS_KEY") }
            if id == nil, secret != nil { throw ConfigurationError.missing(key: "S3_ACCESS_KEY_ID") }
            return .s3(.init(
                endpoint: try url("S3_ENDPOINT"), publicEndpoint: try url("S3_PUBLIC_ENDPOINT"), region: value("S3_REGION") ?? "us-east-1",
                bucket: bucket, accessKeyID: id, secretAccessKey: secret
            ), publicBaseURL: publicBaseURL)
        case "local-mock" where environment != .production:
            return .localMock(directory: value("LOCAL_STORAGE_MOCK_DIR") ?? ".local-storage-mock", baseURL: "http://localhost:\(port)")
        case let other:
            throw ConfigurationError.invalid(key: "STORAGE_DRIVER", value: other)
        }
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
