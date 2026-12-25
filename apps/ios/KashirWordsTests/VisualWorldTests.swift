import SwiftUI
import XCTest
@testable import KashirWords

/// Journey map, mascot choreography and lesson states (iOS M3).
@MainActor
final class VisualWorldTests: XCTestCase {
    private var content: LearningContent!
    private var store: SwiftDataProgressRepository!

    override func setUp() async throws {
        content = try BundledContentRepository().loadActiveContent()
        store = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil)
    }

    private func units() -> [PathUnit] {
        LessonPlanner().units(content: content, profile: store.profile, entitlements: ConfigEntitlementService())
    }

    private func finish(_ lesson: CurriculumLesson, wrong: Int = 0) throws {
        let answers = lesson.wordIds.enumerated().map { LessonAnswer(wordId: $1, correct: $0 >= wrong) }
        try store.recordSession(lessonId: lesson.id, answers: answers, economy: content.economy)
    }

    // MARK: Lesson states

    func testNewLearnerHasOneAvailableLessonAndTheRestLocked() {
        let states = units().flatMap(\.lessons).map(\.mapState)
        XCTAssertEqual(states.count, 12)
        XCTAssertEqual(states.first, .available)
        XCTAssertTrue(states.dropFirst().allSatisfy { $0 == .locked })
    }

    func testAllFiveStatesComeFromProgress() throws {
        let lessons = content.allLessons
        try finish(lessons[0])
        try finish(lessons[1], wrong: 1)
        XCTAssertEqual(units().flatMap(\.lessons).prefix(4).map(\.mapState), [.perfect, .completed, .available, .locked])
        try store.markLessonStarted(lessons[2].id)
        XCTAssertEqual(units().flatMap(\.lessons).prefix(4).map(\.mapState), [.perfect, .completed, .inProgress, .locked])
        let next = LessonPlanner().continueLesson(content: content, profile: store.profile, entitlements: ConfigEntitlementService())
        XCTAssertEqual(next?.id, lessons[2].id)
    }

    func testStartingALessonIsNotCompletingIt() throws {
        let lesson = content.allLessons[0]
        try store.markLessonStarted(lesson.id)
        XCTAssertEqual(store.profile.lessonsCompleted, 0)
        XCTAssertTrue(store.profile.completedLessonIds.isEmpty)
        XCTAssertEqual(store.profile.xp, 0)
    }

    func testReplayingACompletedLessonKeepsItsResult() throws {
        let lesson = content.allLessons[0]
        try finish(lesson)
        let before = store.profile
        try store.markLessonStarted(lesson.id)
        XCTAssertEqual(store.profile, before)
    }

    func testStartedLessonStillEarnsItsFullFirstReward() throws {
        let lesson = content.allLessons[0]
        let other = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil)
        try store.markLessonStarted(lesson.id)
        try finish(lesson)
        try other.recordSession(lessonId: lesson.id, answers: lesson.wordIds.map { LessonAnswer(wordId: $0, correct: true) }, economy: content.economy)
        XCTAssertEqual(store.profile.xp, other.profile.xp)
    }

    func testStartedLessonSurvivesReopeningTheStore() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).store")
        let lesson = content.allLessons[0].id
        try SwiftDataProgressRepository(storeURL: url, legacyProfile: nil).markLessonStarted(lesson)
        let reopened = try SwiftDataProgressRepository(storeURL: url, legacyProfile: nil).profile
        XCTAssertNotNil(reopened.lessonStats[lesson])
        XCTAssertNil(reopened.lessonStats[lesson]?.completedAt)
    }

    // MARK: Locations

    func testEachLegacyUnitHasItsOwnLocation() {
        let kinds = units().enumerated().map { $1.environment(index: $0) }
        XCTAssertEqual(kinds, [.flowerMeadows, .village, .snowyMountains, .chinarGarden, .dalLake, .himalayanAdventure])
    }

    func testLocationKeyWinsAndUnknownUnitsStillGetALocation() {
        XCTAssertEqual(EnvironmentKind.forUnit(sceneKey: "dalLake", legacyKey: "animals", index: 0), .dalLake)
        XCTAssertEqual(EnvironmentKind.forUnit(sceneKey: "moon", legacyKey: nil, index: 7), EnvironmentKind.allCases[1])
    }

    func testLocationOpensWhenThePreviousOneIsFinished() throws {
        XCTAssertEqual(units().map(\.isUnlocked), [true, false, false, false, false, false])
        for lesson in units()[0].lessons { try finish(lesson.lesson) }
        XCTAssertEqual(units().map(\.isUnlocked), [true, true, false, false, false, false])
        XCTAssertTrue(units()[0].isFinished)
    }

    func testNewLocationStaysUnderMistUntilTheMapArrivesThere() throws {
        try finish(content.allLessons[0])
        let before = units()
        try finish(content.allLessons[1])
        let between = units().keepingClosed(from: before)
        XCTAssertTrue(between[0].isFinished)
        XCTAssertFalse(between[1].isUnlocked)
        XCTAssertTrue(units()[1].isUnlocked)
    }

    // MARK: Trail

    func testTrailLightsUpToTheFurthestOpenLesson() {
        let layout = TrailLayout(width: 400, lessonCount: 2, index: 0)
        XCTAssertEqual(layout.litFraction(for: [.locked, .locked]), 0)
        let first = layout.litFraction(for: [.available, .locked])
        let second = layout.litFraction(for: [.completed, .inProgress])
        XCTAssertGreaterThan(first, 0)
        XCTAssertGreaterThan(second, first)
        XCTAssertLessThan(second, 1)
        XCTAssertEqual(layout.litFraction(for: [.perfect, .completed]), 1)
    }

    func testMarkersStayInsideTheLocationForAnyLessonCount() {
        for count in 0...8 {
            for width in [320, 440, 1024] as [CGFloat] {
                let layout = TrailLayout(width: width, lessonCount: count, index: 1)
                XCTAssertEqual(layout.lessons.count, count)
                for point in layout.lessons {
                    XCTAssertTrue((60...(width - 60)).contains(point.x))
                    XCTAssertLessThan(point.y + 140, layout.size.height, "name plate clear of the cloud bank")
                }
            }
        }
    }

    // MARK: Mascot

    func testEveryMascotStateMovesAndLoopsSeamlessly() {
        XCTAssertEqual(MascotState.allCases.count, 9)
        for state in MascotState.allCases {
            let timeline = state.timeline
            XCTAssertGreaterThan(timeline.loopDuration, 0, state.rawValue)
            XCTAssertEqual(timeline.loop.first?.pose, timeline.loop.last?.pose, "\(state.rawValue) loop closes")
            if let end = timeline.intro.last { XCTAssertEqual(end.pose, timeline.loop.first?.pose, "\(state.rawValue) intro joins loop") }
            for frames in [timeline.intro, timeline.loop] {
                XCTAssertEqual(frames.map(\.time), frames.map(\.time).sorted(), state.rawValue)
            }
            let start = timeline.pose(at: 0)
            XCTAssertTrue((1...20).contains { timeline.pose(at: Double($0) * 0.13) != start }, "\(state.rawValue) moves")
        }
    }

    func testPheranColoursKeepSavedChoicesAndFallBack() {
        // These raw values are stored in learners' profiles.
        XCTAssertEqual(SheenPheran.allCases.map(\.rawValue), ["sheen", "lake", "pine", "chinar"])
        XCTAssertEqual(SheenPheran(avatarId: "pine"), .pine)
        XCTAssertEqual(SheenPheran(avatarId: "from-the-future"), .sheen)
        XCTAssertEqual(Set(SheenPheran.allCases.map(\.title)).count, 4)
    }

    func testStatesHaveDistinctStillPosesForReduceMotion() {
        let poses = MascotState.allCases.map(\.timeline.stillPose)
        for (index, pose) in poses.enumerated() {
            XCTAssertFalse(poses[(index + 1)...].contains(pose), MascotState.allCases[index].rawValue)
        }
        XCTAssertEqual(Set(MascotState.allCases.map(\.accessibilityDescription)).count, 9)
    }

    func testMoodsMapOntoStates() {
        XCTAssertEqual(SheenMascot(mood: .happy).state, .idle)
        XCTAssertEqual(SheenMascot(mood: .happy, waves: true).state, .waving)
        XCTAssertEqual(SheenMascot(mood: .celebrating).state, .celebrating)
        XCTAssertEqual(SheenMascot(mood: .gentle).state, .encouraging)
    }

    func testBlinkIsBrief() {
        let samples = (0..<7400).map { MascotBlink.openness(at: Double($0) / 1000) }
        XCTAssertTrue(samples.contains { $0 < 0.05 })
        XCTAssertLessThan(Double(samples.filter { $0 < 1 }.count) / 7400, 0.08)
    }

    func testMarkerLabelsSayTheState() throws {
        try finish(content.allLessons[0], wrong: 1)
        let labels = units().flatMap(\.lessons).prefix(3).map(LessonMarker.accessibilityLabel(for:))
        XCTAssertTrue(labels[0].contains("completed with"))
        XCTAssertTrue(labels[1].hasSuffix("ready to play"))
        XCTAssertTrue(labels[2].hasSuffix("locked"))
    }

    func testLessonTextHasEnoughContrast() {
        func luminance(_ color: Color) -> Double {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
            let c = [r, g, b].map { $0 <= 0.03928 ? Double($0) / 12.92 : pow((Double($0) + 0.055) / 1.055, 2.4) }
            return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
        }
        func ratio(_ a: Color, _ b: Color) -> Double {
            let (x, y) = (luminance(a), luminance(b))
            return (max(x, y) + 0.05) / (min(x, y) + 0.05)
        }
        for tone in [CardTone.plain, .selected, .correct, .wrong] {
            XCTAssertGreaterThan(ratio(KW.ink, tone.fill), 4.5, "\(tone)")
        }
        XCTAssertGreaterThan(ratio(KW.cream, KW.ink), 4.5, "label on a button")
        for kind in EnvironmentKind.allCases {
            // Ink on the page, and the page's colour as text on the ink feedback panel.
            XCTAssertGreaterThan(ratio(KW.ink, BlockTheme(kind).ground), 6, "\(kind)")
        }
    }
}
