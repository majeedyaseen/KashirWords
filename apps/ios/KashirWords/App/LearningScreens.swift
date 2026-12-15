import AVFoundation
import SwiftUI
import UIKit

enum LearningTheme {
    static let background = KW.cream
    static let card = Color.white
    static let ink = KW.ink
    static let saffron = KW.saffron
    static let pine = KW.pine
    static let moss = KW.moss
    static let blush = KW.blush
    static let mist = KW.mist
}

struct RootView: View {
    @StateObject private var model = AppModel()

    var body: some View {
        ZStack {
            KashmirBackdrop()
            Group {
                switch model.phase {
                case .loading:
                    ProgressView("Opening Kashir Words")
                        .tint(KW.saffron)
                case .failed(let message):
                    VStack(spacing: 16) {
                        SheenMascot(mood: .gentle, size: 140)
                        Text("Kashir Words could not open the lessons.")
                            .font(.title3.weight(.semibold))
                            .multilineTextAlignment(.center)
                        Text(message)
                            .font(.body)
                            .foregroundStyle(KW.ink.opacity(0.7))
                            .multilineTextAlignment(.center)
                        Button("Try again", action: model.load)
                            .buttonStyle(PlayfulButtonStyle())
                    }
                    .padding(24)
                case .ready(let session):
                    ReadyView(session: session)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(KW.ink)
    }
}

struct ReadyView: View {
    @ObservedObject var session: LearningSession

    var body: some View {
        Group {
            if session.profile.mode == nil && session.content.features.learnerModePicker {
                ModeWelcomeView(session: session)
            } else {
                NavigationStack {
                    JourneyHomeView(session: session)
                }
            }
        }
        .onAppear {
            if session.profile.mode == nil && !session.content.features.learnerModePicker {
                session.setMode(.picture)
            }
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { session.lastError != nil },
                set: { if !$0 { session.lastError = nil } }
            )
        ) {
            Button("OK") { session.lastError = nil }
        } message: {
            Text(session.lastError ?? "")
        }
    }
}

struct WordVisualView: View {
    let visual: WordVisual
    var size: CGFloat = 72

    var body: some View {
        switch visual.kind {
        case .emoji:
            Text(visual.value)
                .font(.system(size: size))
        case .numeral:
            Text(visual.value)
                .font(.system(size: size * 0.62, weight: .bold, design: .rounded))
        case .color:
            Circle()
                .fill(Color(kwHex: visual.value))
                .frame(width: size, height: size)
                .overlay(Circle().stroke(KW.ink.opacity(0.12), lineWidth: 1))
        case .symbol:
            Image(systemName: visual.value)
                .font(.system(size: size * 0.55))
        }
    }
}

@MainActor
final class WordAudioPlayer: ObservableObject {
    @Published private(set) var isPlaying = false
    private var player: AVAudioPlayer?
    private var endTask: Task<Void, Never>?

    func play(resourcePath: String, bundle: Bundle = .main) {
        endTask?.cancel()
        guard let fileURL = Self.url(for: resourcePath, in: bundle) else {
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

    nonisolated static func url(for resourcePath: String, in bundle: Bundle) -> URL? {
        if let direct = bundle.url(forResource: resourcePath, withExtension: nil) {
            return direct
        }
        let nsPath = resourcePath as NSString
        let fileName = (nsPath.lastPathComponent as NSString)
        let subdirectory = nsPath.deletingLastPathComponent
        let name = fileName.deletingPathExtension
        let ext = fileName.pathExtension
        if let nested = bundle.url(
            forResource: name,
            withExtension: ext.isEmpty ? nil : ext,
            subdirectory: subdirectory.isEmpty ? nil : subdirectory
        ) {
            return nested
        }
        if let path = bundle.path(forResource: resourcePath, ofType: nil) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }
}
