@testable import App
import AsyncHTTPClient
import Foundation
import NIOCore
import Testing
import Vapor

extension DatabaseTests {
    @Suite("Assets")
    struct AssetTests {
        @Test("Upload: intent, PUT, complete; the verified file cannot be changed afterwards")
        func upload() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor), data = try API.recording()
                let request: [String: Any] = ["kind": "audio", "mimeType": "audio/mpeg", "byteSize": data.count, "sha256": SHA256Hex.of(data), "originalFilename": " a.mp3 "]
                let intent = try await editor.send(.POST, "admin/assets/upload-intents", request, schema: "UploadIntent", expect: .created).json
                let pending = try #require(intent["asset"] as? [String: Any]), url = try #require(intent["uploadUrl"] as? String)
                let path = "admin/assets/\(pending["id"]!)"
                #expect(pending["status"] as? String == "pendingUpload" && pending["deliveryUrl"] is NSNull && pending["originalFilename"] as? String == "a.mp3")
                #expect(try await api.put(data, to: url.replacingOccurrences(of: "signature=", with: "signature=0")) == .forbidden)
                #expect(try await api.put(data, to: url) == .ok)

                let ready = try await editor.send(.POST, "\(path)/complete", schema: "Asset")
                #expect(ready.json["status"] as? String == "ready" && (ready.json["durationMs"] as? Int ?? 0) > 500)
                let delivery = try #require(ready.json["deliveryUrl"] as? String)
                #expect(try await api.download(delivery) == data)

                // The upload URL is still valid, but only reaches the private upload area.
                #expect(try await api.put(Data("other".utf8), to: url) == .ok)
                #expect(try await api.download(delivery) == data)
                #expect(try await api.download(url) == nil)
                let again = try await editor.send(.POST, "\(path)/complete", schema: "Asset")
                #expect(again.data == ready.data)
                #expect(try await editor.send(.GET, path, schema: "Asset").data == ready.data)

                let word = try await editor.send(.POST, "admin/words", API.word("w").setting("audioAssetId", ready.id), schema: "Word", expect: .created)
                #expect(word.json["audioAssetId"] as? String == ready.id)
                let publisher = try await api.signedIn(.publisher)
                let audit = try await publisher.send(.GET, "admin/audit-log?entityType=asset", schema: "AuditPage")
                #expect(audit.items.map { $0["action"] as? String } == ["asset.verified", "asset.created"])
            }
        }

        @Test("Files that differ from what was declared are marked failed, for good")
        func failures() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor), mp3 = try API.recording()
                func reasons(_ data: Data, _ type: String, _ extra: [String: Any] = [:]) async throws -> [String]? {
                    let asset = try await editor.upload(data, type, declaring: extra)
                    #expect(asset.json["status"] as? String == "failed" && asset.json["deliveryUrl"] is NSNull)
                    try await editor.send(.POST, "admin/assets/\(asset.id)/complete", expect: .conflict)
                    return asset.json["failureReasons"] as? [String]
                }
                #expect(try await reasons(mp3, "audio/mpeg", ["byteSize": mp3.count + 1]) == ["size_mismatch"])
                #expect(try await reasons(mp3, "audio/mpeg", ["sha256": String(repeating: "0", count: 64)]) == ["checksum_mismatch"])
                #expect(try await reasons(SampleFile.png(5, 5), "audio/mpeg") == ["mime_mismatch"])
                #expect(try await reasons(Data("<svg/>".utf8), "image/png") == ["mime_mismatch"])
                #expect(try await reasons(Data("ID3".utf8) + Data(count: 500), "audio/mpeg") == ["unreadable_audio"])
                #expect(try await reasons(SampleFile.png(0, 5), "image/png") == ["unreadable_image"])
                #expect(try await reasons(SampleFile.png(4097, 5), "image/png") == ["dimensions_too_large"])
                let intent = try await editor.send(.POST, "admin/assets/upload-intents", ["kind": "image", "mimeType": "image/png", "byteSize": 9, "sha256": SHA256Hex.of(mp3)], schema: "UploadIntent", expect: .created).json
                let id = (intent["asset"] as! [String: Any])["id"]!
                #expect(try await editor.send(.POST, "admin/assets/\(id)/complete", schema: "Asset").json["failureReasons"] as? [String] == ["object_missing"])
                #expect(try await editor.send(.GET, "admin/assets?status=failed&limit=200", schema: "AssetPage").items.count == 8)
                #expect(try await editor.send(.GET, "admin/assets?status=failed&kind=audio", schema: "AssetPage").items.count == 4)
            }
        }

        @Test("Intent rules, replacements as new versions, and alt text")
        func metadata() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                let bad: [String: Any] = ["kind": "audio", "mimeType": "image/png", "byteSize": 5_242_881, "sha256": "ABC", "replacesAssetId": PermissionTests.id]
                #expect(try await editor.send(.POST, "admin/assets/upload-intents", bad, expect: .unprocessableEntity).issues
                    == ["mimeType": "invalid_value", "byteSize": "invalid_value", "sha256": "invalid_value", "replacesAssetId": "broken_reference"])
                #expect(try await editor.send(.POST, "admin/assets/upload-intents", bad.setting("mimeType", "image/svg+xml"), expect: .unprocessableEntity).issues == ["mimeType": "invalid_value"])

                let first = try await editor.upload(SampleFile.png(40, 30), "image/png")
                #expect(first.json["width"] as? Int == 40 && first.json["height"] as? Int == 30)
                let second = try await editor.upload(SampleFile.png(41, 30), "image/png", declaring: ["replacesAssetId": first.id])
                #expect(second.json["version"] as? Int == 2 && second.json["replacesAssetId"] as? String == first.id)
                #expect(try await editor.send(.GET, "admin/assets/\(first.id)", schema: "Asset").data == first.data) // the old one is untouched
                #expect(try await editor.send(.POST, "admin/assets/upload-intents", ["kind": "audio", "mimeType": "audio/mpeg", "byteSize": 1, "sha256": SHA256Hex.of(Data()), "replacesAssetId": first.id], expect: .unprocessableEntity)
                    .issues == ["replacesAssetId": "invalid_value"])

                let revision = "SELECT revision AS count FROM content_draft_state"
                let before = try await api.count(revision)
                #expect(try await editor.send(.PATCH, "admin/assets/\(first.id)", ["altText": " A boat "], schema: "Asset").json["altText"] as? String == "A boat")
                #expect(try await api.count(revision) == before + 1)
                #expect(try await editor.send(.PATCH, "admin/assets/\(first.id)", ["altText": NSNull()], schema: "Asset").json["altText"] is NSNull)
                #expect(try await editor.send(.PATCH, "admin/assets/\(first.id)", [String: String](), expect: .unprocessableEntity).issues == ["altText": "required"])
                try await editor.send(.GET, "admin/assets/\(PermissionTests.id)", expect: .notFound)
                try await editor.send(.POST, "admin/assets/\(PermissionTests.id)/complete", expect: .notFound)
            }
        }

        @Test("Without storage: uploads and publishing answer 503, everything else works")
        func withoutStorage() async throws {
            try await API.run({ $0.storage = nil }) { api async throws in
                let root = try await api.signedIn(.superAdmin)
                let request: [String: Any] = ["kind": "audio", "mimeType": "audio/mpeg", "byteSize": 5, "sha256": SHA256Hex.of(Data())]
                #expect(try await root.send(.POST, "admin/assets/upload-intents", request, expect: .serviceUnavailable).code == "unavailable")
                #expect(try await root.send(.POST, "admin/content/publish", ["notes": "x"], expect: .serviceUnavailable).code == "unavailable")
                try await root.send(.GET, "admin/assets", schema: "AssetPage")
                try await root.send(.POST, "admin/content/validate", schema: "ValidationReport")
            }
        }
    }
}

/// The real S3 protocol against the local stack's storage (RustFS), not the mock.
@Suite("S3 storage", .enabled(if: ProcessInfo.processInfo.environment["TEST_S3_ENDPOINT"] != nil, "TEST_S3_ENDPOINT not set"))
struct S3StorageTests {
    static func withStorage(key secret: String = "kashir-local-only", _ body: (S3ObjectStorage) async throws -> Void) async throws {
        let environment = ProcessInfo.processInfo.environment
        let storage = S3ObjectStorage(.init(
            endpoint: environment["TEST_S3_ENDPOINT"], region: "us-east-1", bucket: environment["TEST_S3_BUCKET"] ?? "kashir-words-assets",
            accessKeyID: environment["TEST_S3_ACCESS_KEY_ID"] ?? "kashir-local", secretAccessKey: environment["TEST_S3_SECRET_ACCESS_KEY"] ?? secret
        ))
        do { try await body(storage) } catch { try? await storage.shutdown(); throw error }
        try await storage.shutdown()
    }

    @Test("Write, size, read, delete; a missing object is nil")
    func objects() async throws {
        try await Self.withStorage { storage in
            let key = "uploads/test-\(UUID().uuidString)", data = Data("hello".utf8)
            try await storage.checkAvailable()
            #expect(try await storage.byteSize(of: key) == nil)
            #expect(try await storage.read(key) == nil)
            try await storage.write(data, to: key, contentType: "text/plain")
            #expect(try await storage.byteSize(of: key) == 5)
            #expect(try await storage.read(key) == data)
            try await storage.delete(key)
            #expect(try await storage.read(key) == nil)
        }
    }

    @Test("Upload URL: accepts exactly the declared bytes and headers, nothing else")
    func presignedUpload() async throws {
        try await Self.withStorage { storage in
            let key = "uploads/test-\(UUID().uuidString)", data = try API.recording()
            let headers = ["Content-Type": "audio/mpeg", "x-amz-checksum-sha256": AssetService.base64(hex: SHA256Hex.of(data))]
            let url = try await storage.presignUpload(key, headers: headers, expiresIn: 60)
            func put(_ data: Data, _ headers: [String: String], _ url: String) async throws -> UInt {
                var request = HTTPClientRequest(url: url)
                request.method = .PUT
                for (name, value) in headers { request.headers.add(name: name, value: value) }
                request.body = .bytes(ByteBuffer(data: data))
                return try await HTTPClient.shared.execute(request, timeout: .seconds(10)).status.code
            }
            #expect(try await put(data, ["Content-Type": "text/html", "x-amz-checksum-sha256": headers["x-amz-checksum-sha256"]!], url) == 403)
            #expect(try await put(data, headers, url.replacingOccurrences(of: key, with: "assets/other")) == 403)
            #expect(try await put(Data("other".utf8), headers, url) == 400)
            #expect(try await storage.byteSize(of: key) == nil)
            #expect(try await put(data, headers, url) == 200)
            #expect(try await storage.read(key) == data)
            try await storage.delete(key)
        }
    }

    @Test("Wrong credentials are a storage failure, not a missing object")
    func wrongCredentials() async throws {
        try await Self.withStorage(key: "wrong") { storage in
            await #expect(throws: StorageUnavailable.self) { _ = try await storage.read("uploads/none") }
            await #expect(throws: (any Error).self) { try await storage.checkAvailable() }
        }
    }
}
