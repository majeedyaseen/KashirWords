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
