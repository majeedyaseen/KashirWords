import XCTest
@testable import KashirWords

/// Dependency container, build configuration and view-model wiring (iOS M1).
@MainActor
final class AppWiringTests: XCTestCase {

    func testDebugBuildReadsTheLocalAPIBaseURLFromItsXcconfig() {
        XCTAssertEqual(AppConfiguration.bundled().apiBaseURL, URL(string: "http://localhost:8080/v1"))
    }

    func testAnEmptyBaseURLLeavesRemoteContentOff() {
        XCTAssertNil(AppConfiguration(infoDictionary: [AppConfiguration.apiBaseURLKey: ""]).apiBaseURL)
        XCTAssertNil(AppConfiguration(infoDictionary: [:]).apiBaseURL)
    }

    func testAppModelBuildsASessionFromInjectedDependencies() throws {
        let progress = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil)
        let model = AppModel(container: container(content: BundledContentRepository(), progress: progress))
        guard case .ready(let session) = model.phase else {
            return XCTFail("Expected a ready session, got \(model.phase)")
        }
        XCTAssertEqual(session.content.words.count, 61)
        for word in session.content.words {
            XCTAssertNotNil(session.audioURL(for: word), word.legacyKey ?? "")
        }

        session.setMode(.reader)
        let lesson = try XCTUnwrap(session.content.allLessons.first)
        let outcome = session.record(
            lessonId: lesson.id,
            answers: lesson.wordIds.map { LessonAnswer(wordId: $0, correct: true) },
            economy: session.content.economy
        )
        XCTAssertEqual(outcome?.stars, 3)
        XCTAssertEqual(progress.profile.mode, .reader, "the session writes through the injected repository")
        XCTAssertEqual(progress.profile.lessonStats[lesson.id]?.stars, 3)
        XCTAssertEqual(session.profile, progress.profile)
    }

    func testAppModelShowsAFailureWhenContentCannotLoad() {
        struct Broken: ContentRepository {
            func loadActiveContent() throws -> LearningContent { throw ContentError.emptyCurriculum }
        }
        let model = AppModel(container: container(content: Broken(), progress: nil))
        guard case .failed(let message) = model.phase else {
            return XCTFail("Expected failure, got \(model.phase)")
        }
        XCTAssertEqual(message, ContentError.emptyCurriculum.errorDescription)
    }

    private func container(content: any ContentRepository, progress: SwiftDataProgressRepository?) -> AppContainer {
        AppContainer(
            configuration: AppConfiguration(apiBaseURL: nil),
            content: content,
            makeProgress: { try progress ?? SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil) },
            entitlements: ConfigEntitlementService(),
            makeAssetLocator: { BundleAssetLocator(bundle: .main, content: $0) }
        )
    }
}
