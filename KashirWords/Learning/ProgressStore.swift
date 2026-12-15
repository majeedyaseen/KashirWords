import Foundation

struct WordStat: Codable, Equatable {
    var correct: Int
    var incorrect: Int
    var dueDate: Date?
}

struct LessonStat: Codable, Equatable {
    var stars: Int
    var bestAccuracy: Double
    var xpAwarded: Int
    var completedAt: Date?
}

struct LearnerProfile: Codable, Equatable {
    var mode: LearnerMode?
    var xp: Int
    var wordStats: [String: WordStat]
    var lessonStats: [String: LessonStat]

    static let empty = LearnerProfile(mode: nil, xp: 0, wordStats: [:], lessonStats: [:])
}

struct LessonAnswer: Equatable {
    var wordId: String
    var correct: Bool
}

struct LessonOutcome: Equatable {
    var correctCount: Int
    var totalCount: Int
    var accuracy: Double
    var stars: Int
    var xpEarned: Int
}

final class ProgressStore {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private(set) var profile: LearnerProfile

    init(directory: URL, filename: String = "learner-profile.json") throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent(filename)
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if FileManager.default.fileExists(atPath: fileURL.path) {
            do {
                let data = try Data(contentsOf: fileURL)
                profile = try decoder.decode(LearnerProfile.self, from: data)
            } catch {
                let backup = fileURL.appendingPathExtension("bad")
                try? FileManager.default.removeItem(at: backup)
                try? FileManager.default.moveItem(at: fileURL, to: backup)
                profile = .empty
                try save()
            }
        } else {
            profile = .empty
        }
    }

    static func applicationSupportDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return base.appendingPathComponent("KashirWords", isDirectory: true)
    }

    func setMode(_ mode: LearnerMode) throws {
        profile.mode = mode
        try save()
    }

    @discardableResult
    func recordSession(
        lessonId: String,
        answers: [LessonAnswer],
        economy: EconomyConfig,
        now: Date = Date()
    ) throws -> LessonOutcome {
        let total = answers.count
        let correct = answers.filter(\.correct).count
        let accuracy = total == 0 ? 0 : Double(correct) / Double(total)
        let stars = economy.stars(forAccuracy: accuracy)
        let xpEarned = correct * max(economy.xpPerCorrect, 0)

        profile.xp += xpEarned
        for answer in answers {
            var stat = profile.wordStats[answer.wordId] ?? WordStat(correct: 0, incorrect: 0, dueDate: nil)
            if answer.correct {
                stat.correct += 1
                stat.dueDate = now.addingTimeInterval(86_400)
            } else {
                stat.incorrect += 1
                stat.dueDate = now
            }
            profile.wordStats[answer.wordId] = stat
        }

        var lesson = profile.lessonStats[lessonId] ?? LessonStat(stars: 0, bestAccuracy: 0, xpAwarded: 0, completedAt: nil)
        lesson.stars = max(lesson.stars, stars)
        lesson.bestAccuracy = max(lesson.bestAccuracy, accuracy)
        lesson.xpAwarded += xpEarned
        lesson.completedAt = now
        profile.lessonStats[lessonId] = lesson
        try save()

        return LessonOutcome(
            correctCount: correct,
            totalCount: total,
            accuracy: accuracy,
            stars: stars,
            xpEarned: xpEarned
        )
    }

    private func save() throws {
        let data = try encoder.encode(profile)
        try data.write(to: fileURL, options: .atomic)
    }
}
