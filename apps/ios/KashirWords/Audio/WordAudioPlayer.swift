import AVFoundation
import Foundation

/// Plays word recordings, one at a time, and says what is happening so views can show it.
@MainActor
final class WordAudioPlayer: ObservableObject {
    enum State: Equatable {
        case idle
        case playing
        /// The last recording could not be played.
        case unavailable
    }

    @Published private(set) var state: State = .idle
    var isPlaying: Bool { state == .playing }

    private var player: AVAudioPlayer?
    private var work: Task<Void, Never>?

    /// Plays a local recording. A `delay` leaves room for a cue before the word.
    func play(url: URL?, after delay: Duration = .zero) {
        stop()
        guard let url else {
            state = .unavailable
            return
        }
        work = Task { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled, let duration = self?.start(url) else { return }
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.state = .idle
        }
    }

    /// Ends playback at once: the learner left, or the app went to the background.
    func stop() {
        work?.cancel()
        player?.stop()
        player = nil
        state = .idle
    }

    private func start(_ url: URL) -> TimeInterval? {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            guard player.play() else {
                state = .unavailable
                return nil
            }
            self.player = player
            state = .playing
            return max(player.duration, 0.3)
        } catch {
            state = .unavailable
            return nil
        }
    }
}
