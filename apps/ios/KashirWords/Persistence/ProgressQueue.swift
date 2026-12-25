import Foundation
import SwiftData

/// What sync needs from the progress store.
@MainActor
protocol ProgressSyncStore: AnyObject {
    /// The installation the queued events belong to.
    var installationId: UUID? { get throws }
    var queuedEventCount: Int { get throws }
    /// The oldest events, at most `limit` and `maxBytes` together, but always at least one if any wait.
    func oldestEvents(limit: Int, maxBytes: Int) throws -> [QueuedEvent]
    /// Reports progress under a new installation from now on. If an earlier one already holds part of
    /// it, everything earned so far is queued again as one event, because the new one starts empty.
    func adopt(installationId: UUID, now: Date) throws
    /// Removes answered events and takes over the server's view, plus what is still waiting.
    func settle(_ answered: Set<UUID>, snapshot: Contract.ProgressSnapshot) throws
    /// Gives up an event the server cannot read, so it does not block the ones behind it.
    func discard(_ eventId: UUID) throws
}

extension SwiftDataProgressRepository: ProgressSyncStore {
    var installationId: UUID? { get throws { try syncState()?.installationId } }

    var queuedEventCount: Int { get throws { try context.fetchCount(FetchDescriptor<QueuedEventRecord>()) } }

    func oldestEvents(limit: Int, maxBytes: Int) throws -> [QueuedEvent] {
        var descriptor = FetchDescriptor<QueuedEventRecord>(sortBy: [SortDescriptor(\.sequence)])
        descriptor.fetchLimit = max(limit, 1)
        var events: [QueuedEvent] = []
        var bytes = 0
        for record in try context.fetch(descriptor) {
            bytes += record.body.count + 1
            guard events.isEmpty || bytes <= maxBytes else { break }
            events.append(QueuedEvent(id: record.eventId, xp: record.xp, body: record.body))
        }
        return events
    }

    func adopt(installationId: UUID, now: Date) throws {
        try persist(profile) {
            guard let state = try syncState() else { return }
            if state.hasSynced {
                try context.fetch(FetchDescriptor<QueuedEventRecord>()).forEach(context.delete)
                try enqueueBaseline(now: now)
            }
            state.installationId = installationId
            state.hasSynced = false
        }
    }

    func settle(_ answered: Set<UUID>, snapshot: Contract.ProgressSnapshot) throws {
        let records = try context.fetch(FetchDescriptor<QueuedEventRecord>())
        let waiting = records.filter { !answered.contains($0.eventId) }
        var next = profile
        ProgressReconciler.apply(snapshot, to: &next, waitingXP: waiting.reduce(0) { $0 + $1.xp }, nothingWaiting: waiting.isEmpty)
        try persist(next) {
            records.filter { answered.contains($0.eventId) }.forEach(context.delete)
            try syncState()?.hasSynced = true
        }
        publish(next)
    }

    func discard(_ eventId: UUID) throws {
        try persist(profile) {
            try context.fetch(FetchDescriptor<QueuedEventRecord>(predicate: #Predicate { $0.eventId == eventId })).forEach(context.delete)
        }
    }

    // MARK: Queue

    func syncState() throws -> SyncStateRecord? {
        try context.fetch(FetchDescriptor<SyncStateRecord>()).first
    }

    /// First open since sync exists. Progress from before is reported once, as one event.
    func startQueue() throws {
        try persist(profile) {
            context.insert(SyncStateRecord())
            try enqueueBaseline(now: Date())
        }
    }

    func enqueue(_ events: [QueuedEvent]) throws {
        guard let state = try syncState() else { return }
        for event in events {
            context.insert(QueuedEventRecord(eventId: event.id, sequence: state.nextSequence, xp: event.xp, body: event.body))
            state.nextSequence += 1
        }
    }

    private func enqueueBaseline(now: Date) throws {
        let factory = ProgressEventFactory(occurredAt: now, contentVersion: 0, mode: profile.mode, calendar: .current)
        try enqueue([factory.baseline(profile, knownLessons: knownLessons)].compactMap(\.self))
    }
}

/// Device against server (docs/OFFLINE_SYNC.md): XP is the server's total plus what it has not seen
/// yet; stars, accuracy and badges are the best of both.
enum ProgressReconciler {
    static func apply(_ snapshot: Contract.ProgressSnapshot, to profile: inout LearnerProfile, waitingXP: Int, nothingWaiting: Bool) {
        profile.xp = max(snapshot.totalXp, 0) + waitingXP
        for lesson in snapshot.lessons {
            var stat = profile.lessonStats[lesson.lessonId] ?? LessonStat(stars: 0, bestAccuracy: 0, xpAwarded: 0, completedAt: nil)
            stat.stars = max(stat.stars, lesson.bestStars)
            stat.bestAccuracy = max(stat.bestAccuracy, lesson.bestAccuracy)
            stat.attempts = max(stat.attempts, lesson.completedCount)
            stat.completedAt = [stat.completedAt, lesson.lastCompletedAt].compactMap(\.self).max()
            profile.lessonStats[lesson.lessonId] = stat
        }
        profile.achievementIds += snapshot.achievementKeys.filter { !profile.achievementIds.contains($0) }
        // Both sides count days the same way, so with nothing waiting the server's streak is complete.
        if nothingWaiting, let day = snapshot.lastActiveDate, day >= profile.lastActiveDay ?? "" {
            profile.streakCount = max(snapshot.currentStreakDays, day == profile.lastActiveDay ? profile.streakCount : 0)
            profile.lastActiveDay = day
        }
    }
}
