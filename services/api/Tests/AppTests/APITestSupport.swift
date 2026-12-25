@testable import App
import ContractKit
import Fluent
import Foundation
import SQLKit
import Testing
import Vapor
import VaporTesting

/// Drives the real HTTP stack against PostgreSQL. Every response body is validated against the
/// contract schema the caller names, so these tests are also the contract tests of the endpoints.
struct API {
    let app: Application
    let sql: any SQLDatabase
    var token: String?

    static let password = "correct horse battery"

    static func run(_ configure: (inout AppConfig) -> Void = { _ in }, _ body: (API) async throws -> Void) async throws {
        let url = try #require(DatabaseTestSupport.url)
        var config = AppConfig.test(databaseURL: url, timeout: 5)
        let files = FileManager.default.temporaryDirectory.appending(path: "kw-storage-mock-\(UUID().uuidString)").path()
        defer { try? FileManager.default.removeItem(atPath: files) }
        config.storage = .localMock(directory: files, baseURL: "http://localhost:8080")
        configure(&config)
        try await DatabaseTestSupport.withDatabase(migrate: true, config: config) { app, sql in
            try await body(API(app: app, sql: sql))
        }
    }

    struct Reply {
        var status: HTTPStatus
        var headers: HTTPHeaders
        var data: Data

        var json: [String: Any] { (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:] }
        var array: [[String: Any]] { (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] ?? [] }
        var items: [[String: Any]] { json["items"] as? [[String: Any]] ?? [] }
        var id: String { json["id"] as? String ?? "" }
        var code: String? { json["code"] as? String }
        /// `field: code` of every validation issue.
        var issues: [String: String] {
            let details = json["details"] as? [[String: Any]] ?? []
            return Dictionary(details.map { ($0["field"] as? String ?? "", $0["code"] as? String ?? "") }, uniquingKeysWith: { first, _ in first })
        }
        var etag: String? { headers.first(name: .eTag) }
    }

    private static let schemas = SchemaCache()

    /// Sends a request. `schema` names the expected body; errors without one must match `Error`.
    @discardableResult
    func send(
        _ method: HTTPMethod, _ path: String, _ body: Any? = nil, schema: String? = nil, ifMatch: String? = nil, headers extra: HTTPHeaders = [:],
        expect status: HTTPStatus = .ok, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws -> Reply {
        var headers = extra
        if let token { headers.bearerAuthorization = .init(token: token) }
        if let ifMatch { headers.replaceOrAdd(name: .ifMatch, value: ifMatch) }
        var buffer: ByteBuffer?
        if let body {
            headers.contentType = .json
            buffer = ByteBuffer(data: try (body as? Data) ?? JSONSerialization.data(withJSONObject: body))
        }
        let response = try await app.testing().sendRequest(method, "v1/\(path)", headers: headers, body: buffer)
        let reply = Reply(status: response.status, headers: response.headers, data: Data(buffer: response.body))
        #expect(reply.status == status, "\(method) \(path): \(String(decoding: reply.data, as: UTF8.self))", sourceLocation: sourceLocation)

        if reply.status.code >= 400, schema == nil {
            try Self.validate(reply.data, "Error", "\(method) \(path)", sourceLocation)
            #expect(reply.json["requestId"] as? String == reply.headers.first(name: "X-Request-ID"), sourceLocation: sourceLocation)
        } else if let schema {
            if schema.hasPrefix("[") {
                let name = String(schema.dropFirst().dropLast())
                let elements = try #require(try JSONSerialization.jsonObject(with: reply.data) as? [Any], sourceLocation: sourceLocation)
                for element in elements { try Self.validate(try JSONSerialization.data(withJSONObject: element), name, "\(method) \(path)", sourceLocation) }
            } else {
                try Self.validate(reply.data, schema, "\(method) \(path)", sourceLocation)
            }
            if path.hasPrefix("admin/"), let revision = reply.json["revision"] as? Int {
                #expect(reply.etag == "\"\(revision)\"", sourceLocation: sourceLocation)
            }
        } else if reply.status == .noContent || reply.status == .notModified {
            #expect(reply.data.isEmpty, sourceLocation: sourceLocation)
        } else {
            Issue.record("Name the schema of \(method) \(path)", sourceLocation: sourceLocation)
        }
        return reply
    }

    private static func validate(_ data: Data, _ schema: String, _ request: String, _ sourceLocation: SourceLocation) throws {
        let problem = try schemas.problem(in: String(decoding: data, as: UTF8.self), schema: schema)
        #expect(problem == nil, "\(request) does not match \(schema): \(problem ?? "")", sourceLocation: sourceLocation)
    }

    func createUser(_ email: String, _ roles: [Role], name: String = "Test User") async throws -> AdminUser {
        try await UserService(database: app.db, hasher: app.passwordHasher, context: ChangeContext(actor: .command))
            .create(.init(email: email, displayName: name, roles: roles, initialPassword: Self.password))
    }

    func login(_ email: String, password: String = Self.password) async throws -> Reply {
        try await send(.POST, "auth/login", ["email": email, "password": password], schema: "TokenPair")
    }

    /// An API client signed in as a new user with `roles`.
    func signedIn(_ roles: Role..., email: String? = nil) async throws -> API {
        let email = email ?? "\(roles.map(\.rawValue).joined(separator: "-"))@example.test".lowercased()
        _ = try await createUser(email, roles)
        return with(token: try await login(email).json["accessToken"] as? String)
    }

    func with(token: String?) -> API { API(app: app, sql: sql, token: token) }

    func count(_ query: String) async throws -> Int { try await DatabaseTestSupport.count(sql, query) }

    /// Runs the upload flow the way Studio does. `declaring` overrides fields of the intent.
    func upload(_ data: Data, _ mimeType: String, declaring extra: [String: Any] = [:]) async throws -> Reply {
        var intent: [String: Any] = ["kind": mimeType == "audio/mpeg" ? "audio" : "image", "mimeType": mimeType, "byteSize": data.count, "sha256": SHA256Hex.of(data)]
        intent.merge(extra) { $1 }
        let created = try await send(.POST, "admin/assets/upload-intents", intent, schema: "UploadIntent", expect: .created).json
        let status = try await put(data, to: try #require(created["uploadUrl"] as? String), headers: try #require(created["uploadHeaders"] as? [String: String]))
        #expect(status == .ok)
        let id = try #require((created["asset"] as? [String: Any])?["id"] as? String)
        return try await send(.POST, "admin/assets/\(id)/complete", schema: "Asset")
    }

    /// PUTs to an upload URL of the storage mock.
    func put(_ data: Data, to url: String, headers: [String: String] = [:]) async throws -> HTTPStatus {
        try await app.testing().sendRequest(.PUT, String(url.dropFirst("http://localhost:8080/".count)), headers: HTTPHeaders(headers.map { ($0, $1) }), body: ByteBuffer(data: data)).status
    }

    /// Downloads a public file from the storage mock.
    func download(_ url: String) async throws -> Data? {
        let response = try await app.testing().sendRequest(.GET, String(url.dropFirst("http://localhost:8080/".count)))
        return response.status == .ok ? Data(buffer: response.body) : nil
    }

    func uploadSeedRecordings() async throws -> SeedImporter.Count {
        try await SeedRecordings(database: app.db, storage: try app.assetStorage).upload(from: LegacyContent.appRoot)
    }

    /// Seed content, recordings and version 1, as `App seed --recordings … --publish` leaves them.
    func publishSeed() async throws {
        _ = try await importSeed()
        _ = try await uploadSeedRecordings()
        guard case .published = try await PublishingService(database: app.db, storage: try app.assetStorage, context: ChangeContext(actor: .command)).publish(.init(notes: "Seed")) else {
            Issue.record("The seed could not be published"); return
        }
    }

    /// A real recording from the released app.
    static func recording(_ path: String = "Vegetables/brinjal") throws -> Data {
        try Data(contentsOf: LegacyContent.appRoot.appending(path: "SoundResource/\(path).mp3"))
    }

    /// Registers a `ready` asset directly, without a file.
    func readyAsset(_ kind: String, status: String = "ready") async throws -> String {
        let id = UUID(), mime = kind == "audio" ? "audio/mpeg" : "image/png"
        try await sql.raw("""
            INSERT INTO assets (id, kind, mime_type, byte_size, sha256, object_key, status, verified_at)
            VALUES (\(bind: id), \(bind: kind), \(bind: mime), 10, \(bind: String(repeating: "a", count: 64)), \(bind: id.uuidString), \(bind: status), now())
            """).run()
        return id.uuidString.lowercased()
    }

    /// The canonical seed from contracts/seed.
    func importSeed() async throws -> SeedImporter.Result {
        try await SeedImporter(database: app.db).run(SeedPackage.load(directory: Contract.contractsDir.appending(path: "seed")))
    }

    static func category(_ title: String, _ sortOrder: Int) -> [String: Any] { ["title": title, "sortOrder": sortOrder] }

    /// Placeholder text only: tests never contain made-up Kashmiri.
    static func word(_ form: String, translation: String = "placeholder", status: String = "unverified", script: String = "Latn") -> [String: Any] {
        ["writtenForms": [["script": script, "value": form, "verificationStatus": status]], "translations": [["language": "en", "value": translation]], "categoryIds": [String]()]
    }

    static func lesson(_ title: String, words: [String]) -> [String: Any] {
        ["title": title, "wordIds": words, "exerciseSequence": [["type": "listenAndIdentify", "questionCount": 3, "difficulty": "beginner"]]]
    }
}

/// Building a schema is slow; each is built once.
private final class SchemaCache: @unchecked Sendable {
    private let lock = NSLock()
    private var problems: [String: (String) throws -> String?] = [:]

    func problem(in json: String, schema name: String) throws -> String? {
        try lock.withLock {
            if problems[name] == nil {
                let schema = try Contract.componentSchema(name)
                problems[name] = { json in
                    let result = try Contract.validate(json, against: schema)
                    return result.isValid ? nil : Contract.describe(result)
                }
            }
            return try problems[name]!(json)
        }
    }
}

extension Dictionary where Key == String, Value == Any {
    func setting(_ key: String, _ value: Any) -> [String: Any] {
        var copy = self
        copy[key] = value
        return copy
    }
}
