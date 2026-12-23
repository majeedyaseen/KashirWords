import Fluent
import FluentPostgresDriver
import JWT
import Vapor

/// Configures the application from environment variables (loaded by Vapor from `.env` /
/// `.env.<environment>` in the working directory, then from the process environment).
public func configure(_ app: Application) async throws {
    let config = try AppConfig.load(environment: app.environment)
    try await configure(app, config: config)
}

/// Configuration entry point used by tests, which pass an explicit `AppConfig`.
func configure(_ app: Application, config: AppConfig) async throws {
    app.appConfig = config

    // HTTP server
    app.http.server.configuration.hostname = config.host
    app.http.server.configuration.port = config.port

    // Middleware: request IDs first so every log line and error response carries one.
    app.middleware = Middlewares()
    app.middleware.use(RequestIDMiddleware())
    app.middleware.use(RouteLoggingMiddleware(logLevel: .info))
    app.middleware.use(APIErrorMiddleware(environment: app.environment))

    // Database (PostgreSQL via Fluent). Migrations are registered per module from B1 onwards.
    var checks: [any ReadinessCheck] = []
    if let databaseURL = config.databaseURL {
        try app.databases.use(.postgres(url: databaseURL), as: .psql)
        checks.append(DatabaseReadinessCheck())
    } else {
        app.logger.warning("DATABASE_URL is not set; /v1/health/ready will report the database as not configured")
        checks.append(NotConfiguredReadinessCheck(name: "database", variable: "DATABASE_URL"))
    }
    registerMigrations(app)

    // Object storage reachability. Until B3 adds the S3 client, readiness probes the storage
    // service's own health URL (local RustFS: /health, ADR-0008). Not a substitute for a signed
    // bucket check; see services/api/README.md.
    if let storageURL = config.storageHealthcheckURL {
        checks.append(HTTPReadinessCheck(name: "objectStorage", url: storageURL))
    }
    app.readinessChecks = checks

    // Admin authentication: access tokens are signed with HMAC-SHA-256.
    let signingKey: HMACKey
    if let configured = config.jwtSigningKey {
        signingKey = HMACKey(from: configured)
    } else {
        app.logger.warning("JWT_SIGNING_KEY is not set; using a random key, so access tokens stop working when the API restarts")
        signingKey = HMACKey(from: OpaqueToken.generate())
    }
    await app.jwt.keys.add(hmac: signingKey, digestAlgorithm: .sha256)
    app.useRateLimiter()
    try await app.prepareDecoyPasswordHash()

    // Learning paths can exceed Vapor's 16 KB default.
    app.routes.defaultMaxBodySize = "1mb"

    app.asyncCommands.use(CreateAdminCommand(), as: "create-admin")
    app.asyncCommands.use(SeedCommand(), as: "seed")

    try routes(app)
}

/// Registers Fluent migrations in dependency order. Schema: docs/DATA_MODEL.md.
func registerMigrations(_ app: Application) {
    for migration in AppMigrations.all {
        app.migrations.add(migration)
    }
}

enum AppMigrations {
    /// Every migration, in order. Never reorder or edit a released migration; add a new one.
    static let all: [any AsyncMigration] = [
        M001_Foundation(),
        M002_Identity(),
        M003_Assets(),
        M004_Lexicon(),
        M005_RewardConfiguration(),
        M006_LearningContent(),
        M007_Configuration(),
        M008_ContentPublishing(),
        M009_Achievements(),
        M010_Progress(),
        M011_AuditLog(),
    ]
}
