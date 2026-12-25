@testable import App
import Foundation
import JWT
import SQLKit
import Testing
import Vapor

extension DatabaseTests {
    @Suite("Authentication")
    struct AuthTests {
        @Test("Login issues a session; /auth/me returns the user without secrets")
        func login() async throws {
            try await API.run { api async throws in
                _ = try await api.createUser("Editor@Example.test", [.contentEditor], name: "Editor")
                let reply = try await api.login("editor@example.TEST") // case-insensitive
                let me = try await api.with(token: reply.json["accessToken"] as? String).send(.GET, "auth/me", schema: "AdminUser")
                #expect(me.json["email"] as? String == "Editor@Example.test")
                #expect(me.json["roles"] as? [String] == ["contentEditor"])
                #expect(me.json["lastLoginAt"] is String)
                #expect(!String(decoding: me.data, as: UTF8.self).lowercased().contains("password"))

                // Only hashes are stored.
                let refresh = try #require(reply.json["refreshToken"] as? String)
                #expect(try await api.count("SELECT count(*) FROM refresh_tokens WHERE token_hash = '\(refresh)'") == 0)
                #expect(try await api.count("SELECT count(*) FROM users WHERE password_hash LIKE '$2%'") == 1)
            }
        }

        @Test("Wrong password, unknown email and inactive user are indistinguishable")
        func loginFailures() async throws {
            try await API.run { api async throws in
                _ = try await api.createUser("a@example.test", [.contentEditor])
                _ = try await api.createUser("off@example.test", [.contentEditor])
                try await api.sql.raw("UPDATE users SET is_active = false WHERE email = 'off@example.test'").run()
                var messages = Set<String>()
                for (email, password) in [("a@example.test", "wrong"), ("nobody@example.test", API.password), ("off@example.test", API.password)] {
                    let reply = try await api.send(.POST, "auth/login", ["email": email, "password": password], expect: .unauthorized)
                    #expect(reply.code == "invalid_credentials")
                    messages.insert(reply.json["message"] as? String ?? "")
                }
                #expect(messages.count == 1)
            }
        }

        @Test("Malformed JSON is 400; missing or invalid fields are 422 naming the field")
        func badBodies() async throws {
            try await API.run { api async throws in
                #expect(try await api.send(.POST, "auth/login", Data("{".utf8), expect: .badRequest).code == "bad_request")
                #expect(try await api.send(.POST, "auth/login", expect: .badRequest).code == "bad_request")
                #expect(try await api.send(.POST, "auth/login", ["email": "a@example.test"], expect: .unprocessableEntity).issues == ["password": "required"])
                #expect(try await api.send(.POST, "auth/login", ["email": 5, "password": "x"], expect: .unprocessableEntity).issues == ["email": "invalid_value"])
            }
        }

        @Test("Refresh rotates; reusing the old token ends the whole session at once")
        func rotationAndReuse() async throws {
            try await API.run { api async throws in
                _ = try await api.createUser("a@example.test", [.contentEditor])
                let first = try await api.login("a@example.test").json
                let second = try await api.send(.POST, "auth/refresh", ["refreshToken": first["refreshToken"]!], schema: "TokenPair").json
                #expect(second["refreshToken"] as? String != first["refreshToken"] as? String)
                let signedIn = api.with(token: second["accessToken"] as? String)
                try await signedIn.send(.GET, "auth/me", schema: "AdminUser")

                #expect(try await api.send(.POST, "auth/refresh", ["refreshToken": first["refreshToken"]!], expect: .unauthorized).code == "refresh_token_reused")
                #expect(try await api.send(.POST, "auth/refresh", ["refreshToken": second["refreshToken"]!], expect: .unauthorized).code == "refresh_token_invalid")
                #expect(try await signedIn.send(.GET, "auth/me", expect: .unauthorized).code == "unauthorized")
                #expect(try await api.send(.POST, "auth/refresh", ["refreshToken": "nonsense"], expect: .unauthorized).code == "refresh_token_invalid")
            }
        }

        @Test("Two simultaneous refreshes of one token cannot both succeed")
        func concurrentRefresh() async throws {
            try await API.run { api async throws in
                _ = try await api.createUser("a@example.test", [.contentEditor])
                let token = try #require(try await api.login("a@example.test").json["refreshToken"] as? String)
                let app = api.app
                let statuses = try await withThrowingTaskGroup(of: HTTPStatus.self) { group in
                    for _ in 0..<2 {
                        group.addTask {
                            try await app.testing().sendRequest(.POST, "v1/auth/refresh", headers: ["Content-Type": "application/json"], body: ByteBuffer(string: #"{"refreshToken":"\#(token)"}"#)).status
                        }
                    }
                    return try await group.reduce(into: []) { $0.append($1) }
                }
                #expect(statuses.sorted { $0.code < $1.code } == [.ok, .unauthorized])
            }
        }

        @Test("Expired refresh tokens and deactivated users cannot refresh")
        func expiredRefresh() async throws {
            try await API.run { api async throws in
                _ = try await api.createUser("a@example.test", [.contentEditor])
                let expired = try await api.login("a@example.test").json["refreshToken"]!
                try await api.sql.raw("UPDATE refresh_tokens SET issued_at = now() - interval '2 days', expires_at = now() - interval '1 day'").run()
                #expect(try await api.send(.POST, "auth/refresh", ["refreshToken": expired], expect: .unauthorized).code == "refresh_token_invalid")
                let live = try await api.login("a@example.test").json["refreshToken"]!
                try await api.sql.raw("UPDATE users SET is_active = false").run()
                #expect(try await api.send(.POST, "auth/refresh", ["refreshToken": live], expect: .unauthorized).code == "refresh_token_invalid")
            }
        }

        @Test("Logout ends the session immediately, and only the caller's sessions")
        func logout() async throws {
            try await API.run { api async throws in
                let a = try await api.signedIn(.contentEditor, email: "a@example.test")
                try await a.send(.POST, "auth/logout", expect: .noContent)
                try await a.send(.GET, "auth/me", expect: .unauthorized)

                _ = try await api.createUser("b@example.test", [.contentEditor])
                let b = try await api.login("b@example.test").json
                let other = api.with(token: try await api.login("a@example.test").json["accessToken"] as? String)
                // Someone else's refresh token: accepted silently, but nothing happens to it.
                try await other.send(.POST, "auth/logout", ["refreshToken": b["refreshToken"]!], expect: .noContent)
                try await api.with(token: b["accessToken"] as? String).send(.GET, "auth/me", schema: "AdminUser")
                try await api.with(token: b["accessToken"] as? String).send(.POST, "auth/logout", ["refreshToken": b["refreshToken"]!], expect: .noContent)
                try await api.with(token: b["accessToken"] as? String).send(.GET, "auth/me", expect: .unauthorized)
            }
        }

        @Test("Changing the password keeps this session and ends the others")
        func changePassword() async throws {
            try await API.run { api async throws in
                let current = try await api.signedIn(.contentEditor, email: "a@example.test")
                let other = api.with(token: try await api.login("a@example.test").json["accessToken"] as? String)
                let new = "another long password"
                #expect(try await current.send(.POST, "auth/password", ["currentPassword": "wrong", "newPassword": new], expect: .unauthorized).code == "invalid_credentials")
                #expect(try await current.send(.POST, "auth/password", ["currentPassword": API.password, "newPassword": "short"], expect: .unprocessableEntity).issues == ["newPassword": "too_short"])
                try await current.send(.POST, "auth/password", ["currentPassword": API.password, "newPassword": new], expect: .noContent)
                try await current.send(.GET, "auth/me", schema: "AdminUser")
                try await other.send(.GET, "auth/me", expect: .unauthorized)
                try await api.send(.POST, "auth/login", ["email": "a@example.test", "password": API.password], expect: .unauthorized)
                _ = try await api.login("a@example.test", password: new)
                #expect(try await api.count("SELECT count(*) FROM audit_logs WHERE action = 'user.passwordChanged' AND before IS NULL AND after IS NULL") == 1)
            }
        }

        @Test("Passwords longer than Bcrypt's 72 bytes are compared in full")
        func longPasswords() async throws {
            try await API.run { api async throws in
                let hasher = api.app.passwordHasher
                let base = String(repeating: "x", count: 80)
                let hash = try await hasher.hash(base + "1")
                #expect(try await hasher.verify(base + "1", against: hash))
                #expect(try await !hasher.verify(base + "2", against: hash))
            }
        }

        @Test("Forged, expired, foreign and installation tokens are rejected")
        func badAccessTokens() async throws {
            try await API.run { api async throws in
                let user = try await api.createUser("a@example.test", [.superAdmin])
                _ = try await api.login("a@example.test")
                let sid = try #require(try await api.sql.raw("SELECT family_id::text AS f FROM refresh_tokens").first()).decode(column: "f", as: String.self)
                func claims(typ: AccessTokenClaims.TokenType = .admin, expires: TimeInterval = 600, issuer: String = AccessTokenClaims.issuer, audience: String = AccessTokenClaims.audience) -> AccessTokenClaims {
                    AccessTokenClaims(
                        sub: .init(value: user.id.description), typ: typ, sid: sid, roles: [.superAdmin], scope: "admin", iat: .init(value: Date()),
                        exp: .init(value: Date().addingTimeInterval(expires)), iss: .init(value: issuer), aud: .init(value: audience)
                    )
                }
                let own = api.app.jwt.keys
                try await api.with(token: try await own.sign(claims())).send(.GET, "auth/me", schema: "AdminUser") // the helper itself is sound
                let foreign = await JWTKeyCollection().add(hmac: HMACKey(from: "some-other-key-0123456789abcdef0123"), digestAlgorithm: .sha256)
                let unsigned = await JWTKeyCollection().addUnsecuredNone()
                var tokens = ["garbage", try await foreign.sign(claims()), try await unsigned.sign(claims())]
                tokens.append(try await own.sign(claims(typ: .installation)))
                tokens.append(try await own.sign(claims(expires: -1)))
                tokens.append(try await own.sign(claims(issuer: "someone-else")))
                tokens.append(try await own.sign(claims(audience: "something-else")))
                for token in tokens {
                    #expect(try await api.with(token: token).send(.GET, "auth/me", expect: .unauthorized).code == "unauthorized")
                }
            }
        }

        @Test("Login is limited per email and address, and per address, with Retry-After")
        func rateLimits() async throws {
            try await API.run { api async throws in
                for _ in 0..<5 { try await api.send(.POST, "auth/login", ["email": "a@example.test", "password": "x"], expect: .unauthorized) }
                let limited = try await api.send(.POST, "auth/login", ["email": "A@example.test", "password": "x"], expect: .tooManyRequests)
                #expect(limited.code == "rate_limited")
                let retry = try #require(limited.headers.first(name: "Retry-After").flatMap(Int.init))
                #expect((1...60).contains(retry))
                for i in 0..<14 { try await api.send(.POST, "auth/login", ["email": "u\(i)@example.test", "password": "x"], expect: .unauthorized) }
                try await api.send(.POST, "auth/login", ["email": "new@example.test", "password": "x"], expect: .tooManyRequests)
            }
        }
    }
}

@Suite("Rate limiter")
struct RateLimiterTests {
    @Test("Counts per key and starts again after the window")
    func windows() async throws {
        let limiter = RateLimiter(), rule = RateLimits.Rule(limit: 2, windowSeconds: 60), start = Date()
        try await limiter.hit("a", rule, now: start)
        try await limiter.hit("a", rule, now: start)
        await #expect(throws: APIError.self) { try await limiter.hit("a", rule, now: start.addingTimeInterval(59)) }
        try await limiter.hit("b", rule, now: start)
        try await limiter.hit("a", rule, now: start.addingTimeInterval(60))
    }
}

@Suite("Authentication configuration")
struct AuthConfigurationTests {
    @Test("Production needs a signing key of at least 32 bytes")
    func signingKey() throws {
        let base = ["DATABASE_URL": "postgres://x", "S3_BUCKET": "b", "ASSET_PUBLIC_BASE_URL": "https://cdn.example"]
        #expect(throws: ConfigurationError.missing(key: "JWT_SIGNING_KEY")) { try AppConfig.load(environment: .production) { base[$0] } }
        #expect(throws: ConfigurationError.self) { try AppConfig.load(environment: .development) { ["JWT_SIGNING_KEY": "short"][$0] } }
        let config = try AppConfig.load(environment: .production) { base.merging(["JWT_SIGNING_KEY": String(repeating: "k", count: 32), "ACCESS_TOKEN_TTL_SECONDS": "60"]) { $1 }[$0] }
        #expect(config.accessTokenTTL == 60 && config.refreshTokenTTL == 1_209_600 && config.installationRefreshTokenTTL == 34_560_000 && !config.trustProxyHeaders && config.bcryptCost == 12)
    }
}
