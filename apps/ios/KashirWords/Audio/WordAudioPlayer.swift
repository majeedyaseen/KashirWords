import AVFoundation
import Foundation

@MainActor
final class WordAudioPlayer: ObservableObject {
    @Published private(set) var isPlaying = false
    private var player: AVAudioPlayer?
    private var endTask: Task<Void, Never>?

    /// Plays a local recording; `nil` (asset not available) just leaves the player idle.
    func play(url: URL?) {
        endTask?.cancel()
        guard let fileURL = url else {
            isPlaying = false
            return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            player = try AVAudioPlayer(contentsOf: fileURL)
            player?.prepareToPlay()
            player?.play()
            isPlaying = true
            let duration = max(player?.duration ?? 0.6, 0.3)
            endTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(duration))
                guard !Task.isCancelled else { return }
                self?.isPlaying = false
            }
        } catch {
            player = nil
            isPlaying = false
        }
    }
}
