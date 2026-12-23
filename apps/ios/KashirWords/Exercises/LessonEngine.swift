import Foundation

protocol EntitlementProviding: Sendable {
    func canAccess(entitlement: String) -> Bool
}

struct ConfigEntitlementService: EntitlementProviding {
    var unlocked: Set<String>

    init(unlocked: Set<String> = []) {
        self.unlocked = unlocked
    }

    func canAccess(entitlement: String) -> Bool {
        if entitlement == "free" {
            return true
        }
        return unlocked.contains(entitlement)
    }
}

struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0xA076_1D64_78BD_642F : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum ExerciseKind: String, Equatable {
    case listenChooseVisual
    case listenChooseRoman
    case romanChooseEnglish
    case visualChooseRoman
    case romanChooseVisual
}

struct Exercise: Identifiable, Equatable {
    var id: String
    var kind: ExerciseKind
    var prompt: LexiconWord
    var choices: [LexiconWord]
    var correctWordId: UUID
}

struct ExerciseGenerator {
    func makeSession(
        lesson: CurriculumLesson,
        wordsById: [UUID: LexiconWord],
        distractorPool: [LexiconWord],
        mode: LearnerMode,
        seed: UInt64
    ) -> [Exercise] {
        let prompts = lesson.wordIds.compactMap { wordsById[$0] }
        guard !prompts.isEmpty else { return [] }

        var rng = SeededGenerator(seed: seed)
        var order = prompts
        order.shuffle(using: &rng)

        var exercises: [Exercise] = []
        let count = max(lesson.exerciseCount, 1)
        for index in 0..<count {
            let prompt = order[index % order.count]
            let kind: ExerciseKind
            switch mode {
            case .picture:
                kind = .listenChooseVisual
            case .reader:
                kind = index.isMultiple(of: 2) ? .listenChooseRoman : .romanChooseEnglish
            }

            var pool = distractorPool
            if !pool.contains(where: { $0.id == prompt.id }) {
                pool.append(prompt)
            }
            let targetCount = mode == .picture ? 3 : 4
            let choiceCount = max(1, min(targetCount, pool.count))
            var others = pool.filter { $0.id != prompt.id }
            others.shuffle(using: &rng)
            var choices = [prompt] + Array(others.prefix(choiceCount - 1))
            choices.shuffle(using: &rng)

            exercises.append(
                Exercise(
                    id: "\(lesson.seedKey)#\(index)#\(kind.rawValue)#\(prompt.id)",
                    kind: kind,
                    prompt: prompt,
                    choices: choices,
                    correctWordId: prompt.id
                )
            )
        }
        return exercises
    }

    static func stableSeed(for lessonId: String) -> UInt64 {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in lessonId.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return hash == 0 ? 1 : hash
    }
}

enum LessonAvailability: Equatable, Hashable {
    case available
    /// Started but not finished: the learner's current lesson.
    case inProgress
    case completed
    case upcoming
    case lockedEntitlement
}

extension LessonAvailability {
    /// The lesson the learner should play next.
    var isPlayableNext: Bool { self == .available || self == .inProgress }
    var isPlayable: Bool { isPlayableNext || self == .completed }
}

/// The five states the adventure map draws (master plan §4.3).
enum LessonMapState: String, Equatable, CaseIterable, Sendable {
    case locked, available, inProgress, completed, perfect
}

struct PathLesson: Identifiable, Hashable {
    var id: UUID { lesson.id }
    var unit: CurriculumUnit
    var lesson: CurriculumLesson
    var availability: LessonAvailability
    var stars: Int

    var mapState: LessonMapState {
        switch availability {
        case .upcoming, .lockedEntitlement: return .locked
        case .available: return .available
        case .inProgress: return .inProgress
        case .completed: return stars >= 3 ? .perfect : .completed
        }
    }
}

struct PathUnit: Identifiable, Equatable {
    var id: UUID
    var title: String
    var symbolName: String
    var lessons: [PathLesson]
}

struct LessonPlanner {
    func units(
        content: LearningContent,
        profile: LearnerProfile,
        entitlements: EntitlementProviding
    ) -> [PathUnit] {
        var frontierOpen = true
        var pathUnits: [PathUnit] = []

        for course in content.courses {
            for unit in course.units {
                var pathLessons: [PathLesson] = []
                for lesson in unit.lessons {
                    let entitled = entitlements.canAccess(entitlement: lesson.entitlement)
                    let record = profile.lessonStats[lesson.id]
                    let completed = record?.completedAt != nil
                    let availability: LessonAvailability
                    if !entitled {
                        availability = .lockedEntitlement
                    } else if completed {
                        availability = .completed
                    } else if frontierOpen {
                        availability = record == nil ? .available : .inProgress
                        frontierOpen = false
                    } else {
                        availability = .upcoming
                    }
                    pathLessons.append(
                        PathLesson(
                            unit: unit,
                            lesson: lesson,
                            availability: availability,
                            stars: record?.stars ?? 0
                        )
                    )
                }
                pathUnits.append(
                    PathUnit(
                        id: unit.id,
                        title: unit.title,
                        symbolName: unit.symbolName,
                        lessons: pathLessons
                    )
                )
            }
        }
        return pathUnits
    }

    func continueLesson(
        content: LearningContent,
        profile: LearnerProfile,
        entitlements: EntitlementProviding
    ) -> PathLesson? {
        let lessons = units(content: content, profile: profile, entitlements: entitlements).flatMap(\.lessons)
        return lessons.first { $0.availability.isPlayableNext }
            ?? lessons.first { $0.availability == .completed }
    }
}
