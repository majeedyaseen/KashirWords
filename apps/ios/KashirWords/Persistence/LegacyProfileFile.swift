import Foundation

/// The V2 app's progress file (`Application Support/KashirWords/learner-profile.json`).
///
/// Read-only since M1: it is imported once into SwiftData by `SwiftDataProgressRepository` and
/// then left on disk untouched, so nothing is lost if a migration ever needs to be repeated.
struct LegacyProfileFile: Sendable {
    static let filename = "learner-profile.json"

    let url: URL

    init(directory: URL) {
        url = directory.appendingPathComponent(Self.filename)
    }

    enum Contents: Equatable, Sendable {
        case missing
        case unreadable(String)
        case profile(LearnerProfile)
    }

    func read() -> Contents {
        guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return .profile(try decoder.decode(LearnerProfile.self, from: Data(contentsOf: url)))
        } catch {
            return .unreadable(error.localizedDescription)
        }
    }

    static func applicationSupportDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        return base.appendingPathComponent("KashirWords", isDirectory: true)
    }
}
