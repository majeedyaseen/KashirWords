import Foundation
import OSLog

/// When to try again after a failed sync: pauses double, with some chance in them so that many
/// devices do not return at the same moment.
struct SyncBackoff: Sendable {
    var first: TimeInterval = 5
    /// Longest pause while the server has trouble.
    var longest: TimeInterval = 900
    /// Longest pause while the server cannot be reached at all, which is mostly the learner's network.
    var longestOffline: TimeInterval = 60
    /// 0…1.
    var chance: @Sendable () -> Double = { .random(in: 0...1) }

    func pause(failures: Int, after error: any Error) -> TimeInterval {
        var limit = longest
        var asked: TimeInterval = 0
        switch error as? APIError {
        case .transport?: limit = longestOffline
        case .http(_, _, let retryAfter)?: asked = min(max(retryAfter ?? 0, 0), 86_400)
        default: break
        }
        let doubled = min(first * pow(2, Double(min(max(failures, 1), 20) - 1)), limit)
        return max(doubled * (0.5 + 0.5 * chance()), asked)
    }
}

enum ProgressSyncResult: Equatable, Sendable {
    case nothingToSend
    /// Every waiting event has a final answer.
    case synced(events: Int)
    /// The remaining events stay queued and are sent again, unchanged, after `retryIn` seconds.
    case failed(String, retryIn: TimeInterval)
}

/// Sends queued progress events and takes over the server's totals (docs/OFFLINE_SYNC.md, ADR-0021).
///
/// Learning never waits for it. The queue lives in the progress store, so a sync that stops at any
/// point is simply done again: the server counts every event once.
@MainActor
final class ProgressSyncService {
    private let api: APIClient
    private let store: any ProgressSyncStore
    private let credentials: any CredentialStoring
    private let appVersion: String
    private let backoff: SyncBackoff
    private let now: @MainActor () -> Date
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    private let batchLimit: Int
    /// Below the server's limit of 1 MB for a whole request.
    private static let maxBatchBytes = 900_000

    /// Called when the stored profile may have changed.
    var onChange: @MainActor () -> Void = {}
    private var running: Task<ProgressSyncResult, Never>?
    private var retry: Task<Void, Never>?
    private var failures = 0
    private var pausedUntil = Date.distantPast
    private let log = Logger(subsystem: "com.KashmiriWords", category: "progress-sync")

    init(
        api: APIClient,
        store: any ProgressSyncStore,
        credentials: any CredentialStoring,
        appVersion: String,
        backoff: SyncBackoff = SyncBackoff(),
        batchLimit: Int = 200,
        now: @escaping @MainActor () -> Date = { Date() },
        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
    ) {
        self.api = api
        self.store = store
        self.credentials = credentials
        self.appVersion = String(appVersion.prefix(32))
        self.backoff = backoff
        self.batchLimit = batchLimit
        self.now = now
        self.sleep = sleep
    }

    /// Something may be waiting: the app opened or a lesson ended. Respects the pause after a failure.
    func syncIfDue() {
        guard running == nil, now() >= pausedUntil else { return }
        Task { await sync() }
    }

    /// Sends everything that waits. A second call while one is running joins it.
    @discardableResult
    func sync() async -> ProgressSyncResult {
        if let running { return await running.value }
        retry?.cancel()
        retry = nil
        let task = Task { await run() }
        running = task
        return await task.value
    }

    private func run() async -> ProgressSyncResult {
        // Cleared in the same step as the last look at the queue, so an event queued right after it
        // starts a new sync.
        defer { running = nil }
        do {
            let sent = try await sendAll()
            failures = 0
            pausedUntil = .distantPast
            return sent == 0 ? .nothingToSend : .synced(events: sent)
        } catch {
            failures += 1
            let pause = backoff.pause(failures: failures, after: error)
            pausedUntil = now().addingTimeInterval(pause)
            log.notice("Progress not sent, next try in \(Int(pause)) s: \(Self.kind(of: error), privacy: .public)")
            retry = Task { [weak self, sleep] in
                try? await sleep(pause)
                guard !Task.isCancelled else { return }
                await self?.retryNow()
            }
            return .failed(Self.kind(of: error), retryIn: pause)
        }
    }

    private func retryNow() async {
        retry = nil
        await sync()
    }

    private func sendAll() async throws -> Int {
        var sent = 0
        var limit = batchLimit
        var session: InstallationCredentials?
        var renewed = false
        while try store.queuedEventCount > 0 {
            let current: InstallationCredentials
            if let session { current = session } else { current = try await openSession() }
            session = current
            // Read after opening the session: moving to a new installation rewrites the queue.
            let batch = try store.oldestEvents(limit: limit, maxBytes: Self.maxBatchBytes)
            guard !batch.isEmpty else { break }
            do {
                let response = try await api.syncProgress(batch, accessToken: current.tokens.accessToken)
                let answered = Set(batch.map(\.id)).intersection(response.results.map(\.eventId))
                guard !answered.isEmpty else { throw APIError.decoding("No event was answered") }
                try store.settle(answered, snapshot: response.snapshot)
                onChange()
                report(response.results)
                sent += answered.count
                renewed = false
            } catch APIError.http(401, _, _) where !renewed {
                renewed = true
                session = try await renew(current)
            } catch APIError.http(let status, _, _) where status == 413 || status == 422 {
                // The server could not take the request as a whole. Smaller ones find the event at fault.
                if batch.count > 1 {
                    limit = batch.count / 2
                } else {
                    log.error("Progress event given up, status \(status)")
                    try store.discard(batch[0].id)
                }
            }
        }
        return sent
    }

    // MARK: Identity

    private func openSession() async throws -> InstallationCredentials {
        guard let stored = try credentials.load(), try stored.installationId == store.installationId else {
            // No tokens, or tokens of progress that is no longer on this device: the Keychain
            // outlives a deleted app.
            return try await register()
        }
        return stored.tokens.accessTokenExpiresAt > now().addingTimeInterval(60) ? stored : try await renew(stored)
    }

    private func renew(_ old: InstallationCredentials) async throws -> InstallationCredentials {
        do {
            let new = InstallationCredentials(installationId: old.installationId, tokens: try await api.refresh(old.tokens.refreshToken))
            // Saved before first use. If the answer or the save is lost, the old token still works.
            try credentials.save(new)
            return new
        } catch APIError.http(401, _, _) {
            return try await register()
        }
    }

    /// Always with a new ID: after a lost answer the old one is taken and its tokens are gone.
    private func register() async throws -> InstallationCredentials {
        let id = UUID()
        let new = InstallationCredentials(installationId: id, tokens: try await api.register(installationId: id, appVersion: appVersion))
        try credentials.save(new)
        try store.adopt(installationId: id, now: now())
        return new
    }

    // MARK: Diagnostics

    /// Counts and reasons only: IDs and tokens never reach the log.
    private func report(_ results: [Contract.ProgressEventResult]) {
        let reasons = Dictionary(grouping: results.filter { $0.status == .rejected }) { $0.reason ?? "unknown" }
            .map { "\($0)=\($1.count)" }.sorted().joined(separator: " ")
        log.info("Progress sent: \(results.count) events")
        if !reasons.isEmpty { log.error("Progress events refused: \(reasons, privacy: .public)") }
    }

    private static func kind(of error: any Error) -> String {
        switch error as? APIError {
        case .http(let status, _, _)?: return "status \(status)"
        case .transport?: return "no connection"
        case .decoding?, .invalidResponse?: return "unreadable answer"
        default: return String(describing: type(of: error))
        }
    }
}
