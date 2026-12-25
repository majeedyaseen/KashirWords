import SwiftUI

/// Real pictures for the words whose seed visual is only a coloured dot. The seed value stays as it
/// is (contract, inventory); any other visual, such as one an editor picks in Studio, is drawn as given.
enum WordArt: Equatable {
    case emoji(String)
    case image(String)

    static let dots: Set<String> = ["🟢", "🟡", "🟣", "🔴"]

    static func replacing(_ word: LexiconWord) -> WordArt? {
        guard let visual = word.visual, visual.kind == .emoji, dots.contains(visual.value) else { return nil }
        switch word.legacyKey {
        case "vegetables.peas": return .emoji("🫛")
        case "vegetables.turnip": return .image("WordArt/turnip")
        case "fruits.plum": return .image("WordArt/plum")
        case "fruits.pomegranade": return .image("WordArt/pomegranate")
        default: return nil
        }
    }
}

/// The word's own picture, straight from the lesson content, with nothing behind it.
struct WordIllustration: View {
    let word: LexiconWord
    var size: CGFloat = 96

    private var art: WordArt? { WordArt.replacing(word) }

    private var emoji: String {
        if case .emoji(let value)? = art { return value }
        return word.visual?.value ?? ""
    }

    var body: some View {
        Group {
            switch word.visual?.kind {
            case .emoji:
                if case .image(let name)? = art {
                    Image(name).resizable().scaledToFit().padding(size * 0.04)
                } else {
                    // Drawn, not laid out as text: assistive technologies would read the emoji as a word.
                    Canvas { context, canvas in
                        context.draw(Text(emoji).font(.system(size: size * 0.82)), at: CGPoint(x: canvas.width / 2, y: canvas.height / 2))
                    }
                }
            case .numeral:
                Text(word.visual?.value ?? "")
                    .font(.system(size: size * 0.74, weight: .black).width(.expanded))
                    .foregroundStyle(KW.ink)
            case .color:
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(Color(kwHex: word.visual?.value ?? ""))
                    .overlay(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).strokeBorder(KW.ink, lineWidth: max(2, size * 0.03)))
                    .padding(size * 0.1)
            case .symbol:
                Image(systemName: word.visual?.value ?? "").font(.system(size: size * 0.6, weight: .bold)).foregroundStyle(KW.ink)
            case nil:
                ChinarLeaf().fill(KW.ink).padding(size * 0.2)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.3)
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(word.english)
        .accessibilityAddTraits(.isImage)
    }
}
