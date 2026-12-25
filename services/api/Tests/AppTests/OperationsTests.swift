@testable import App
import Foundation
import Logging
import Testing
import Vapor
import VaporTesting

@Suite("HTTP security")
struct HTTPSecurityTests {
    static let studio = "https://studio.example"

    static func withApp(_ change: (inout AppConfig) -> Void, _ body: (Application) async throws -> Void) async throws {
        var config = AppConfig.test()
        change(&config)
        try await withTestApp(config: config, body)
    }

    @Test("Security headers are on every answer, errors included; HSTS only when HTTPS is certain")
    func headers() async throws {
        try await withTestApp { app in
            for path in ["v1/health/live", "v1/nope", "v1/admin/words"] {
                let headers = try await app.testing().sendRequest(.GET, path).headers
                #expect(headers.first(name: "X-Content-Type-Options") == "nosniff" && headers.first(name: "X-Frame-Options") == "DENY", "\(path)")
                #expect(headers.first(name: "Content-Security-Policy") == "default-src 'none'; frame-ancestors 'none'" && headers.first(name: "Referrer-Policy") == "no-referrer")
                #expect(!headers.contains(name: "Strict-Transport-Security"))
            }
            struct OK: AsyncResponder { func respond(to request: Request) async throws -> Response { Response() } }
            let request = Request(application: app, on: app.eventLoopGroup.next())
            let secure = try await SecurityHeadersMiddleware(strictTransportSecurity: true).respond(to: request, chainingTo: OK())
            #expect(secure.headers.first(name: "Strict-Transport-Security") == "max-age=31536000")
        }
    }

    @Test("CORS: exactly the configured origins, on errors too, never with cookies")
    func cors() async throws {
        try await Self.withApp({ $0.corsAllowedOrigins = [Self.studio] }) { app in
            func send(_ method: HTTPMethod, _ origin: String?, preflight: Bool = false) async throws -> TestingHTTPResponse {
                var headers = HTTPHeaders()
                if let origin { headers.add(name: .origin, value: origin) }
                if preflight { headers.add(name: "Access-Control-Request-Method", value: "PATCH") }
                return try await app.testing().sendRequest(method, "v1/admin/words", headers: headers)
            }
            let preflight = try await send(.OPTIONS, Self.studio, preflight: true)
            #expect(preflight.status == .noContent && preflight.headers.first(name: .accessControlAllowOrigin) == Self.studio)
            #expect(preflight.headers.first(name: .accessControlAllowMethods)?.contains("PATCH") == true && preflight.headers.first(name: .accessControlAllowHeaders)?.contains("If-Match") == true)

            let refused = try await send(.GET, Self.studio)
            #expect(refused.status == .unauthorized && refused.headers.first(name: .accessControlAllowOrigin) == Self.studio)
            #expect(refused.headers.first(name: .accessControlExpose)?.contains("ETag") == true && refused.headers.first(name: .vary) == "Origin")
            #expect(!refused.headers.contains(name: .accessControlAllowCredentials))

            for origin in ["https://studio.example.evil.test", "http://studio.example", "https://evil.test", "null", nil] {
                for preflight in [true, false] {
                    let reply = try await send(preflight ? .OPTIONS : .GET, origin, preflight: preflight)
                    #expect(!reply.headers.contains(name: .accessControlAllowOrigin) && !reply.headers.contains(name: .accessControlAllowMethods), "\(origin ?? "none")")
                }
            }
        }
        try await withTestApp { app in // not configured
            let reply = try await app.testing().sendRequest(.OPTIONS, "v1/admin/words", headers: ["Origin": Self.studio, "Access-Control-Request-Method": "GET"])
            #expect(reply.status == .notFound && !reply.headers.contains(name: .accessControlAllowOrigin))
        }
    }

    @Test("Configured origins must be plain origins, and HTTPS in production")
    func origins() throws {
        #expect(try CORSOriginsMiddleware.parse(" https://a.example , http://localhost:3000,", requireHTTPS: false) == ["https://a.example", "http://localhost:3000"])
        #expect(try CORSOriginsMiddleware.parse("", requireHTTPS: true) == [])
        for bad in ["*", "https://*.example", "studio.example", "https://a.example/", "https://a.example/x", "https://u@a.example", "ftp://a.example", "https://A.example"] {
            #expect(throws: ConfigurationError.invalid(key: "CORS_ALLOWED_ORIGINS", value: bad)) { try CORSOriginsMiddleware.parse(bad, requireHTTPS: false) }
        }
        #expect(throws: ConfigurationError.self) { try CORSOriginsMiddleware.parse("http://a.example", requireHTTPS: true) }
    }
}

@Suite("Monitoring")
struct MonitoringTests {
    @Test("Metrics need the token; without a configured token there is no route")
    func metrics() async throws {
        let token = "test-only-metrics-token-0123456789"
        try await HTTPSecurityTests.withApp({ $0.metricsToken = token }) { app in
            _ = try await app.testing().sendRequest(.GET, "v1/health/live")
            #expect(try await app.testing().sendRequest(.GET, "metrics").status == .unauthorized)
            #expect(try await app.testing().sendRequest(.GET, "metrics", headers: ["Authorization": "Bearer \(token)x"]).status == .unauthorized)
            AppMetrics.rateLimited("login")
            AppMetrics.progressEvents(.accepted, 3)
            let reply = try await app.testing().sendRequest(.GET, "metrics", headers: ["Authorization": "Bearer \(token)"])
            #expect(reply.status == .ok && reply.headers.first(name: .contentType)?.hasPrefix("text/plain; version=0.0.4") == true)
            let text = String(buffer: reply.body)
            for part in ["http_requests_total{", "path=\"/v1/health/live\"", "http_request_duration_seconds_bucket", "kw_rate_limited_total{rule=\"login\"}", "kw_progress_events_total{status=\"accepted\"}"] {
                #expect(text.contains(part), "\(part)")
            }
        }
        try await withTestApp { app in
            let reply = try await app.testing().sendRequest(.GET, "metrics", headers: ["Authorization": "Bearer \(token)"])
            #expect(reply.status == .notFound)
        }
        #expect(throws: ConfigurationError.invalid(key: "METRICS_TOKEN", value: "too short")) { try AppConfig.load(environment: .development) { ["METRICS_TOKEN": "short"][$0] } }
        // The address is a secret, so the message must not repeat it.
        #expect(throws: ConfigurationError.invalid(key: "ERROR_WEBHOOK_URL", value: "not a URL")) { try AppConfig.load(environment: .development) { ["ERROR_WEBHOOK_URL": "hooks.example/secret"][$0] } }
    }

    @Test("Unexpected errors are reported without personal data; expected ones are not")
    func reports() async throws {
        struct Secret: Error { var email = "person@example.test" }
        let reporter = ErrorReporterMock()
        try await withTestApp { app in
            app.errorReporting = ErrorReporting(reporter)
            app.get("boom", ":id") { _ -> String in throw Secret() }
            let reply = try await app.testing().sendRequest(.GET, "boom/12345?email=person@example.test", headers: ["X-Request-ID": "r-1"])
            #expect(reply.status == .internalServerError)
            _ = try await app.testing().sendRequest(.GET, "v1/nope")
            let report = try await reporter.first()
            #expect(report.route == "/boom/:id" && report.method == "GET" && report.status == 500 && report.requestId == "r-1" && report.errorType.hasSuffix("Secret"))
            let json = try CanonicalJSON.string(report)
            #expect(!json.contains("person") && !json.contains("12345"))
            #expect(await !reporter.reports.contains { $0.status < 500 })
        }
    }

    @Test("Repeated errors are counted instead of sent; a failing reporter is harmless")
    func throttling() async {
        let reporter = ErrorReporterMock(), reporting = ErrorReporting(reporter, interval: 60), start = Date(), logger = Logger(label: "test")
        func report(_ type: String, after seconds: Double) -> ErrorReport {
            ErrorReport(environment: "testing", version: "1", occurredAt: start.addingTimeInterval(seconds), requestId: "r", method: "GET", route: "/a", status: 500, errorType: type, suppressed: 0, text: "")
        }
        for (type, seconds) in [("A", 0.0), ("A", 1), ("A", 59), ("B", 2), ("A", 61), ("A", 130)] { await reporting.report(report(type, after: seconds), logger: logger) }
        #expect(await reporter.reports.map { "\($0.errorType)\($0.suppressed)" } == ["A0", "B0", "A2", "A0"])
        await ErrorReporting(ErrorReporterMock(fails: true)).report(report("A", after: 0), logger: logger)
    }
}

private actor ErrorReporterMock: ErrorReporter {
    struct Failure: Error {}
    private(set) var reports: [ErrorReport] = []
    private let fails: Bool

    init(fails: Bool = false) { self.fails = fails }

    func send(_ report: ErrorReport) async throws {
        if fails { throw Failure() }
        reports.append(report)
    }

    /// Reports are sent in the background, after the response.
    func first() async throws -> ErrorReport {
        for _ in 0..<200 where reports.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        return try #require(reports.first)
    }
}

extension DatabaseTests {
    @Suite("Maintenance")
    struct MaintenanceTests {
        @Test("Cleanup removes only sessions and uploads that are finished with")
        func cleanup() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                let device = try await api.installation()
                // An app that lost the answer to a refresh and then stayed away for 40 days.
                let away = try await api.send(.POST, "installations", ["installationId": UUID().uuidString.lowercased(), "platform": "ios", "appVersion": "2.0.0"], schema: "TokenPair", expect: .created).json
                func refreshAway() async throws { _ = try await api.send(.POST, "auth/refresh", ["refreshToken": away["refreshToken"]!], schema: "TokenPair") }
                try await refreshAway()
                try await api.sql.raw("UPDATE refresh_tokens SET revoked_at = now() - interval '40 days' WHERE revoked_at IS NOT NULL").run()
                let image = SampleFile.png(4, 4)
                func intent() async throws -> String {
                    let body: [String: Any] = ["kind": "image", "mimeType": "image/png", "byteSize": image.count, "sha256": SHA256Hex.of(image)]
                    return ((try await editor.send(.POST, "admin/assets/upload-intents", body, schema: "UploadIntent", expect: .created).json["asset"]) as! [String: Any])["id"] as! String
                }
                let old = try await intent(), recent = try await intent(), ready = try await editor.upload(image, "image/png").id
                try await api.sql.raw("UPDATE assets SET created_at = now() - interval '25 hours' WHERE id <> \(bind: UUID(uuidString: recent)!)").run()
                try await api.sql.raw("""
                    INSERT INTO refresh_tokens (family_id, user_id, token_hash, issued_at, expires_at, revoked_at, revoked_reason)
                    SELECT gen_random_uuid(), (SELECT id FROM users), h, now() - interval '60 days', now() + e, now() - r, CASE WHEN r IS NULL THEN NULL ELSE 'rotated' END
                    FROM (VALUES ('expired', interval '-1 minute', NULL::interval), ('used long ago', interval '9 days', interval '31 days'), ('used recently', interval '9 days', interval '29 days')) AS t(h, e, r)
                    """).run()

                let result = try await Maintenance(app: api.app).cleanUp()
                #expect(result.tokens == 2 && result.uploads == 1)
                #expect(try await api.count("SELECT count(*) FROM refresh_tokens WHERE token_hash = 'used recently'") == 1)
                let closed = try await editor.send(.GET, "admin/assets/\(old)", schema: "Asset").json
                #expect(closed["status"] as? String == "failed" && closed["failureReasons"] as? [String] == ["object_missing"])
                #expect(try await editor.send(.GET, "admin/assets/\(recent)", schema: "Asset").json["status"] as? String == "pendingUpload")
                #expect(try await editor.send(.GET, "admin/assets/\(ready)", schema: "Asset").json["status"] as? String == "ready")
                #expect(try await api.count("SELECT count(*) FROM audit_logs WHERE action = 'asset.failed' AND actor_type = 'command'") == 1)
                try await device.send(.GET, "progress", schema: "ProgressSnapshot") // live sessions stay
                try await refreshAway()
                let again = try await Maintenance(app: api.app).cleanUp()
                #expect(again.tokens == 0 && again.uploads == 0)
            }
        }

        @Test("verify-content finds missing and damaged files and versions")
        func verify() async throws {
            try await API.run { api async throws in
                try await api.publishSeed()
                let maintenance = Maintenance(app: api.app), objects = try api.app.assetStorage.objects
                let healthy = try await maintenance.verifyContent()
                #expect(healthy.versions == 1 && healthy.files == 63 && healthy.problems.isEmpty)

                let keys = try await api.sql.raw("SELECT object_key FROM assets ORDER BY object_key LIMIT 2").all().map { try $0.decode(column: "object_key", as: String.self) }
                try await objects.delete(keys[0])
                try await objects.write(Data("x".utf8), to: keys[1], contentType: "audio/mpeg")
                try await api.sql.raw("ALTER TABLE content_versions DISABLE TRIGGER USER").run()
                try await api.sql.raw("UPDATE content_versions SET package = jsonb_set(package, '{schemaVersion}', '2')").run()
                let problems = try await maintenance.verifyContent().problems
                #expect(problems.count == 3 && problems[0].hasPrefix("version 1 in the database is damaged") && Array(problems.dropFirst()) == ["\(keys[0]) is missing", "\(keys[1]) is damaged"], "\(problems)")
            }
        }
    }
}
