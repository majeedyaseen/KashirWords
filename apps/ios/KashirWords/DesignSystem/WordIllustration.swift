import SwiftUI

/// The word's own picture, straight from the lesson content, with nothing behind it.
struct WordIllustration: View {
    let word: LexiconWord
    var size: CGFloat = 96

    var body: some View {
        Group {
            switch word.visual?.kind {
            case .emoji:
                // Drawn, not laid out as text: assistive technologies would read the emoji as a word.
                Canvas { context, canvas in
                    context.draw(Text(word.visual?.value ?? "").font(.system(size: size * 0.82)), at: CGPoint(x: canvas.width / 2, y: canvas.height / 2))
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
