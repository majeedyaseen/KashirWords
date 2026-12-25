import SwiftUI

/// Renders the app icon and launch artwork from the app's own drawing code, so they match the app.
/// Run with `sh apps/ios/Tools/render-brand-art.sh`; it is not part of any app target.
@main
@MainActor
struct BrandArt {
    static func main() throws {
        let assets = URL(fileURLWithPath: CommandLine.arguments[1])
        let icon = assets.appendingPathComponent("AppIcon.appiconset")
        try save(AppIconArt(style: .light), 1, icon, "AppIcon.png", opaque: true)
        try save(AppIconArt(style: .dark), 1, icon, "AppIcon-dark.png", opaque: true)
        try save(AppIconArt(style: .tinted), 1, icon, "AppIcon-tinted.png", opaque: true)
        for scale in [2, 3] {
            try save(LaunchTitle(), CGFloat(scale), assets.appendingPathComponent("LaunchTitle.imageset"), "LaunchTitle@\(scale)x.png", opaque: false)
            try save(LaunchRidges(), CGFloat(scale), assets.appendingPathComponent("LaunchRidges.imageset"), "LaunchRidges@\(scale)x.png", opaque: false)
        }
    }

    static func save(_ view: some View, _ scale: CGFloat, _ folder: URL, _ name: String, opaque: Bool) throws {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, .light))
        renderer.scale = scale
        renderer.isOpaque = opaque
        guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
        // The App Store refuses an icon with an alpha channel, so opaque art is redrawn without one.
        let alpha: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: alpha.rawValue) else { throw CocoaError(.fileWriteUnknown) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let flat = context.makeImage(), let data = NSBitmapImageRep(cgImage: flat).representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appendingPathComponent(name))
    }
}

/// Sheen looking over a ridge. Two colours and one face, so it still reads at 29 points.
struct AppIconArt: View {
    enum Style { case light, dark, tinted }
    var style: Style

    /// Dark and tinted grounds stay light enough for the ink ears and outline to show.
    private var ground: Color {
        switch style {
        case .light: return BlockTheme(.village).ground
        case .dark: return Color(kwHex: "B4561B")
        case .tinted: return Color(white: 0.45)
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ground
            SheenRig(pose: .rest.with { $0.smile = 0.9 }, accent: style == .tinted ? Color(white: 0.8) : SheenPheran.lake.color, headOnly: true)
                .scaleEffect(5.7)
                // The middle of the head sits at (100, 76) in the rig.
                .offset(y: (120 - 76) * 5.7)
                .frame(width: 1024, height: 1024)
                .offset(y: 0)
            RangeShape(seed: 8, rise: 120).fill(KW.ink).frame(height: 285)
        }
        .frame(width: 1024, height: 1024)
        .clipped()
    }
}

struct LaunchTitle: View {
    var body: some View {
        VStack(spacing: 12) {
            SheenRig(pose: MascotState.waving.timeline.stillPose, accent: SheenPheran.sheen.color)
                .frame(width: 200, height: 240)
            VStack(spacing: -10) {
                Text("Kashir")
                Text("Words")
            }
            .font(.system(size: 64, weight: .black).width(.expanded))
            .tracking(-1)
            .foregroundStyle(KW.ink)
            .fixedSize()
        }
        .frame(width: 330, height: 400)
    }
}

/// Same colours, seeds and heights as the first-launch screen.
struct LaunchRidges: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            RangeShape(seed: 34, rise: 110).fill(BlockTheme(.flowerMeadows).ground)
            RangeShape(seed: 8, rise: 90).fill(BlockTheme(.village).ground).frame(height: 180)
        }
        .frame(width: 430, height: 340)
    }
}
