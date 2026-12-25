import AVFoundation
import UIKit

/// Moments that are felt and heard as well as seen. A wrong answer is only a soft tap: there is no
/// failure sound anywhere in the app.
enum Cue: Hashable, Sendable {
    case matched, correct, tryAgain
    case lessonDone, star(Int), xp, goalMet, badge, placeOpened
}

/// Plays cues. Tests use a recording double.
@MainActor
protocol CuePlaying: AnyObject {
    func play(_ cue: Cue)
}

/// The learner's choices, on by default and changed in Profile.
enum CueSettings {
    static let soundsKey = "KWSounds"
    static let hapticsKey = "KWHaptics"

    static func isOn(_ key: String, _ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: key) as? Bool ?? true
    }
}

/// UIKit haptics, plus short notes synthesised on the device (`PluckedNotes`).
@MainActor
final class CuePlayer: CuePlaying {
    private let tap = UIImpactFeedbackGenerator(style: .light)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let thud = UIImpactFeedbackGenerator(style: .medium)
    private let notice = UINotificationFeedbackGenerator()
    private var sounds: [Cue: AVAudioPlayer] = [:]

    init() {
        Task { [weak self] in
            // Rendered off the main thread, once.
            let rendered = await Task.detached(priority: .utility) {
                Dictionary(uniqueKeysWithValues: PluckedNotes.scores.map { ($0.key, PluckedNotes.wav($0.value)) })
            }.value
            self?.sounds = rendered.compactMapValues {
                let player = try? AVAudioPlayer(data: $0)
                player?.volume = 0.35
                player?.prepareToPlay()
                return player
            }
        }
    }

    func play(_ cue: Cue) {
        if CueSettings.isOn(CueSettings.hapticsKey) {
            switch cue {
            case .matched, .xp: tap.impactOccurred()
            case .tryAgain: soft.impactOccurred(intensity: 0.6)
            case .star(let number): thud.impactOccurred(intensity: 0.6 + 0.13 * Double(min(number, 3)))
            case .correct, .lessonDone, .goalMet, .badge, .placeOpened: notice.notificationOccurred(.success)
            }
        }
        if CueSettings.isOn(CueSettings.soundsKey), let sound = sounds[cue] {
            sound.currentTime = 0
            sound.play()
        }
    }
}

/// Small plucked-string phrases, rendered to WAV in memory, so no sound files are needed.
enum PluckedNotes {
    struct Note: Sendable { var pitch: Double; var start: Double }

    static let sampleRate = 22_050

    /// Phrases on one five-note scale, so cues that overlap still agree with each other.
    static let scores: [Cue: [Note]] = {
        func phrase(_ steps: [Int], gap: Double) -> [Note] {
            steps.enumerated().map { Note(pitch: 523.25 * pow(2, Double($1) / 12), start: Double($0) * gap) }
        }
        return [
            .matched: phrase([7], gap: 0),
            .correct: phrase([7, 12], gap: 0.09),
            .lessonDone: phrase([0, 4, 7, 12], gap: 0.11),
            .star(1): phrase([7], gap: 0),
            .star(2): phrase([9], gap: 0),
            .star(3): phrase([12, 16], gap: 0.07),
            .goalMet: phrase([4, 7, 12], gap: 0.1),
            .badge: phrase([0, 7, 12, 16], gap: 0.09),
            .placeOpened: phrase([0, 2, 4, 7, 9, 12], gap: 0.12)
        ]
    }()

    /// 16-bit mono WAV of the notes.
    static func wav(_ notes: [Note], ring: Double = 0.7) -> Data {
        let length = Int(((notes.map(\.start).max() ?? 0) + ring) * Double(sampleRate))
        var mix = [Double](repeating: 0, count: length)
        for note in notes {
            let first = Int(note.start * Double(sampleRate))
            for index in first..<min(first + Int(ring * Double(sampleRate)), length) {
                let t = Double(index - first) / Double(sampleRate)
                let attack = min(t / 0.004, 1), release = min((ring - t) / 0.05, 1)
                let phase = 2 * Double.pi * note.pitch * t
                // Higher partials fade sooner, like a struck string.
                let tone = sin(phase) * exp(-5 * t) + 0.4 * sin(2.001 * phase) * exp(-8 * t) + 0.18 * sin(3.003 * phase) * exp(-13 * t)
                mix[index] += tone * attack * release
            }
        }
        let peak = max(mix.map(abs).max() ?? 1, 0.001)
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(length * 2)
        data.append(contentsOf: "RIFF".utf8); put(36 + bytes); data.append(contentsOf: "WAVEfmt ".utf8)
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(sampleRate)); put(UInt32(sampleRate * 2)); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: "data".utf8); put(bytes)
        for sample in mix { put(Int16(sample / peak * 0.8 * Double(Int16.max))) }
        return data
    }
}
