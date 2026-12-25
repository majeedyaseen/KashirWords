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
                    StartupFailureView(message: message, retry: model.load)
                case .ready(let session):
                    ReadyView(session: session)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(KW.ink)
    }
}

/// Shown when the lessons or the saved progress cannot be opened. Nothing is deleted or replaced.
struct StartupFailureView: View {
    var message: String
    var retry: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: KWSpace.l) {
                SheenMascot(mood: .gentle, size: 140)
                Text("Kashir Words could not open the lessons.")
                    .font(.title3.weight(.semibold))
                Text("Nothing was deleted. Try again, or ask a grown-up for help.")
                    .font(.body)
                Button("Try again", action: retry)
                    .buttonStyle(PlayfulButtonStyle())
                // For whoever helps: the reason the system gave.
                Text(message)
                    .font(.footnote)
            }
            .multilineTextAlignment(.center)
            .padding(KWSpace.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center)
    }
}

struct ReadyView: View {
    @ObservedObject var session: LearningSession
    @Environment(\.scenePhase) private var scenePhase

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
        .environment(\.sheenAccent, SheenPheran(avatarId: session.profile.avatarId).color)
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active { session.syncProgress() }
        }
        .onAppear {
            if session.profile.mode == nil && !session.content.features.learnerModePicker {
                session.setMode(.picture)
            }
        }
        .alert(
            "That could not be saved",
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
