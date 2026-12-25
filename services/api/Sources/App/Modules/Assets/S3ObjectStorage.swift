import Foundation
import NIOCore
import SotoS3

/// S3-compatible storage through the S3 protocol only (ADR-0008): RustFS locally, any managed
/// service in production.
struct S3ObjectStorage: ObjectStorage {
    struct Configuration: Equatable, Sendable {
        /// nil means AWS itself.
        var endpoint: String?
        /// The endpoint browsers reach, when it differs from the one the API uses (Docker). Upload
        /// URLs are signed for it, because the host is part of the signature.
        var publicEndpoint: String?
        var region: String
        var bucket: String
        /// nil uses the SDK's default chain (instance role, environment).
        var accessKeyID: String?
        var secretAccessKey: String?
    }

    private let client: AWSClient
    private let s3: S3
    private let signer: S3
    private let bucket: String
    private let uploadBase: String

    init(_ configuration: Configuration) {
        if let id = configuration.accessKeyID, let secret = configuration.secretAccessKey {
            client = AWSClient(credentialProvider: .static(accessKeyId: id, secretAccessKey: secret))
        } else {
            client = AWSClient()
        }
        let region = Region(rawValue: configuration.region)
        s3 = S3(client: client, region: region, endpoint: configuration.endpoint, timeout: .seconds(20))
        signer = S3(client: client, region: region, endpoint: configuration.publicEndpoint ?? configuration.endpoint)
        bucket = configuration.bucket
        uploadBase = "\(signer.endpoint)/\(configuration.bucket)"
    }

    func presignUpload(_ key: String, headers: [String: String], expiresIn seconds: Int) async throws -> String {
        try await reaching {
            guard let url = URL(string: "\(uploadBase)/\(key)") else { throw URLError(.badURL) }
            var signed = HTTPHeaders()
            for (name, value) in headers { signed.add(name: name, value: value) }
            return try await signer.signURL(url: url, httpMethod: .PUT, headers: signed, expires: .seconds(Int64(seconds))).absoluteString
        }
    }

    func byteSize(of key: String) async throws -> Int? {
        try await reaching {
            try await s3.headObject(.init(bucket: bucket, key: key)).contentLength.map(Int.init)
        }
    }

    func read(_ key: String) async throws -> Data? {
        try await reaching {
            let object = try await s3.getObject(.init(bucket: bucket, key: key))
            let buffer = try await object.body.collect(upTo: AssetPolicy.maximumByteSize + 1)
            return Data(buffer: buffer)
        }
    }

    func write(_ data: Data, to key: String, contentType: String) async throws {
        _ = try await reaching {
            try await s3.putObject(.init(
                body: .init(buffer: ByteBuffer(bytes: data)), bucket: bucket,
                cacheControl: "public, max-age=31536000, immutable", contentType: contentType, key: key
            ))
        }
    }

    func delete(_ key: String) async throws {
        _ = try await reaching { try await s3.deleteObject(.init(bucket: bucket, key: key)) }
    }

    func checkAvailable() async throws {
        _ = try await s3.headBucket(.init(bucket: bucket))
    }

    func shutdown() async throws { try await client.shutdown() }

    /// A missing object is nil; every other failure is `StorageUnavailable`.
    private func reaching<T>(_ body: () async throws -> T?) async throws -> T? {
        do {
            return try await body()
        } catch let error as any AWSErrorType where error.context?.responseCode == .notFound && error.errorCode != "NoSuchBucket" {
            return nil
        } catch {
            throw StorageUnavailable(underlying: error)
        }
    }

    private func reaching<T>(_ body: () async throws -> T) async throws -> T {
        do { return try await body() } catch { throw StorageUnavailable(underlying: error) }
    }
}
