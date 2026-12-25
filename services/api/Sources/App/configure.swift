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
    app.middleware.use(SecurityHeadersMiddleware(strictTransportSecurity: app.environment == .production))
    app.middleware.use(RouteLoggingMiddleware(logLevel: .info))
    // Outside the error middleware, so that Studio can also read error answers.
    app.middleware.use(CORSOriginsMiddleware(origins: Set(config.corsAllowedOrigins)))
    app.middleware.use(APIErrorMiddleware(environment: app.environment))

    // Database (PostgreSQL via Fluent). Migrations are registered per module from B1 onwards.
    var checks: [any ReadinessCheck] = []
    if let databaseURL = config.databaseURL {
        try app.databases.use(.postgres(url: databaseURL, maxConnectionsPerEventLoop: config.databaseConnectionsPerCore), as: .psql)
        checks.append(DatabaseReadinessCheck())
    } else {
        app.logger.warning("DATABASE_URL is not set; /v1/health/ready will report the database as not configured")
        checks.append(NotConfiguredReadinessCheck(name: "database", variable: "DATABASE_URL"))
    }
    registerMigrations(app)

    // Object storage: assets, packages and manifests.
    switch config.storage {
    case .s3(let s3, let publicBaseURL):
        app.useAssetStorage(AssetStorage(objects: S3ObjectStorage(s3), publicBaseURL: publicBaseURL))
        checks.append(StorageReadinessCheck())
    case .localMock(let directory, let baseURL):
        app.logger.warning("STORAGE_DRIVER=local-mock: files are kept in \(directory) by a MOCK of object storage. Development only.")
        let mock = LocalStorageMock(directory: directory, baseURL: baseURL)
        app.useAssetStorage(AssetStorage(objects: mock, publicBaseURL: "\(baseURL)/\(LocalStorageMock.routePrefix)"))
        mock.registerRoutes(app)
        checks.append(StorageReadinessCheck())
    case nil:
        app.logger.warning("S3_BUCKET is not set; uploads and publishing are unavailable")
        checks.append(NotConfiguredReadinessCheck(name: "objectStorage", variable: "S3_BUCKET"))
    }
    app.lifecycle.use(StorageLifecycle())
    app.usePublishedContent()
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
    app.asyncCommands.use(CleanupCommand(), as: "cleanup")
    app.asyncCommands.use(VerifyContentCommand(), as: "verify-content")

    _ = AppMetrics.registry
    if let token = config.metricsToken { try app.register(collection: MetricsController(token: token)) }
    if let url = config.errorWebhookURL {
        app.errorReporting = ErrorReporting(WebhookErrorReporter(url: url, client: app.http.client.shared))
    }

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
        M012_PublishingStatus(),
        M013_ProgressSync(),
    ]
}
