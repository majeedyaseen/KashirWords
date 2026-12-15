import SwiftUI

enum KW {
    static let saffron = Color(red: 0.91, green: 0.42, blue: 0.12)
    static let saffronDeep = Color(red: 0.72, green: 0.28, blue: 0.08)
    static let pine = Color(red: 0.08, green: 0.36, blue: 0.31)
    static let pineDeep = Color(red: 0.05, green: 0.24, blue: 0.22)
    static let lake = Color(red: 0.16, green: 0.52, blue: 0.62)
    static let lakeDeep = Color(red: 0.07, green: 0.30, blue: 0.40)
    static let chinar = Color(red: 0.73, green: 0.22, blue: 0.16)
    static let gold = Color(red: 0.95, green: 0.72, blue: 0.22)
    static let goldDeep = Color(red: 0.72, green: 0.48, blue: 0.08)
    static let ink = Color(red: 0.16, green: 0.12, blue: 0.11)
    static let cream = Color(red: 1.0, green: 0.97, blue: 0.93)
    static let mist = Color(red: 0.93, green: 0.89, blue: 0.84)
    static let blush = Color(red: 0.99, green: 0.86, blue: 0.82)
    static let moss = Color(red: 0.78, green: 0.91, blue: 0.82)
    static let sky = Color(red: 0.55, green: 0.78, blue: 0.93)
    static let blossom = Color(red: 0.98, green: 0.90, blue: 0.82)
    static let snow = Color.white

    static let press = Animation.spring(response: 0.28, dampingFraction: 0.62)
    static let gentle = Animation.spring(response: 0.55, dampingFraction: 0.78)
    static let bouncy = Animation.spring(response: 0.42, dampingFraction: 0.52)

    static let radiusCard: CGFloat = 28
    static let radiusButton: CGFloat = 22
    static let radiusChip: CGFloat = 16
}

extension Color {
    init(kwHex: String) {
        var cleaned = kwHex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red = Double((value >> 16) & 0xFF) / 255
        let green = Double((value >> 8) & 0xFF) / 255
        let blue = Double(value & 0xFF) / 255
        self.init(red: red, green: green, blue: blue)
    }
}

struct KashmirBackdrop: View {
    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [KW.sky, KW.cream, KW.blossom],
                startPoint: .top,
                endPoint: .bottom
            )
            MountainRange()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.92), KW.lake.opacity(0.35)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(height: 150)
                .padding(.top, 8)
                .opacity(0.85)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .ignoresSafeArea()
    }
}

struct PlayfulButtonStyle: ButtonStyle {
    var fill: Color = KW.saffron
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.bold))
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: KW.radiusButton, style: .continuous)
                    .fill(fill)
                    .shadow(color: fill.opacity(isEnabled ? 0.32 : 0), radius: configuration.isPressed ? 2 : 10, y: configuration.isPressed ? 1 : 6)
            )
            .scaleEffect(configuration.isPressed && isEnabled ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(KW.press, value: configuration.isPressed)
    }
}

struct SoftCard<Content: View>: View {
    var tint: Color = Color.white.opacity(0.92)
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: KW.radiusCard, style: .continuous)
                    .fill(tint)
                    .shadow(color: KW.ink.opacity(0.08), radius: 14, y: 8)
            )
    }
}

struct StatChip: View {
    var systemImage: String
    var text: String
    var tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.bold))
            Text(text)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(KW.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(tint, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

extension View {
    func playfulPress() -> some View {
        modifier(PressScale())
    }
}

private struct PressScale: ViewModifier {
    func body(content: Content) -> some View {
        content.buttonStyle(ChoicePressStyle())
    }
}

struct ChoicePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(KW.press, value: configuration.isPressed)
    }
}
