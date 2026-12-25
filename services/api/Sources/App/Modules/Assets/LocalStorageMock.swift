import Crypto
import Foundation
import Vapor

/// MOCK of object storage: files in a local directory, served by the API itself.
///
/// Opt-in with `STORAGE_DRIVER=local-mock`, for tests and for running the API without Docker.
/// Refused in production. It is not S3: it checks the upload URL's signature and expiry, but not the
/// signed headers. Use the Docker stack to test the real integration.
struct LocalStorageMock: ObjectStorage {
    static let routePrefix = "local-storage-mock"
    private static let readablePrefixes = ["assets/", "packages/", "manifests/"]

    let directory: URL
    let baseURL: String
    /// Bytes, because `SymmetricKey` is not `Sendable` on Linux.
    private let secret = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }

    init(directory: String, baseURL: String) {
        self.directory = URL(fileURLWithPath: directory, isDirectory: true)
        self.baseURL = baseURL
    }

    func presignUpload(_ key: String, headers: [String: String], expiresIn seconds: Int) async throws -> String {
        let expires = Int(Date().timeIntervalSince1970) + seconds
        return "\(baseURL)/\(Self.routePrefix)/\(key)?expires=\(expires)&signature=\(signature(key, expires))"
    }

    func byteSize(of key: String) async throws -> Int? { try await read(key)?.count }

    func read(_ key: String) async throws -> Data? { FileManager.default.contents(atPath: try file(key).path) }

    func write(_ data: Data, to key: String, contentType: String) async throws {
        let file = try file(key)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }

    func delete(_ key: String) async throws { try? FileManager.default.removeItem(at: file(key)) }

    func checkAvailable() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func shutdown() async throws {}

    private func file(_ key: String) throws -> URL {
        guard key.wholeMatch(of: /[A-Za-z0-9_-]+(\/[A-Za-z0-9_-]+)*(\.[a-z0-9]+)?/) != nil else { throw APIError.notFound() }
        return directory.appendingPathComponent(key)
    }

    private func signature(_ key: String, _ expires: Int) -> String {
        HMAC<SHA256>.authenticationCode(for: Data("\(key)\n\(expires)".utf8), using: SymmetricKey(data: secret)).hexString
    }

    func registerRoutes(_ app: Application) {
        let routes = app.grouped(.constant(Self.routePrefix))
        routes.on(.PUT, "**", body: .collect(maxSize: "6mb")) { request async throws in
            let key = request.parameters.getCatchall().joined(separator: "/")
            guard key.hasPrefix("uploads/"), let expires = request.query[Int.self, at: "expires"], expires >= Int(Date().timeIntervalSince1970),
                  request.query[String.self, at: "signature"] == signature(key, expires)
            else { throw APIError.forbidden("The upload URL is not valid or has expired") }
            try await write(request.body.data.map { Data(buffer: $0) } ?? Data(), to: key, contentType: "")
            return HTTPStatus.ok
        }
        routes.get("**") { request async throws in
            let key = request.parameters.getCatchall().joined(separator: "/")
            guard Self.readablePrefixes.contains(where: key.hasPrefix), let data = try await read(key) else { throw APIError.notFound() }
            let type = key.split(separator: ".").last.flatMap { HTTPMediaType.fileExtension(String($0)) } ?? .binary
            return Response(headers: ["Content-Type": type.serialize()], body: .init(data: data))
        }
    }
}
