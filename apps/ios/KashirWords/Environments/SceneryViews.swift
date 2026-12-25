import SwiftUI

struct MountainRange: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.maxY))
        path.addLine(to: CGPoint(x: 0, y: rect.height * 0.62))
        path.addLine(to: CGPoint(x: rect.width * 0.18, y: rect.height * 0.28))
        path.addLine(to: CGPoint(x: rect.width * 0.28, y: rect.height * 0.16))
        path.addLine(to: CGPoint(x: rect.width * 0.36, y: rect.height * 0.34))
        path.addLine(to: CGPoint(x: rect.width * 0.52, y: rect.height * 0.08))
        path.addLine(to: CGPoint(x: rect.width * 0.66, y: rect.height * 0.36))
        path.addLine(to: CGPoint(x: rect.width * 0.8, y: rect.height * 0.14))
        path.addLine(to: CGPoint(x: rect.width * 0.9, y: rect.height * 0.32))
        path.addLine(to: CGPoint(x: rect.width, y: rect.height * 0.48))
        path.addLine(to: CGPoint(x: rect.width, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct SnowPeaks: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            MountainRange()
                .fill(
                    LinearGradient(colors: [Color(red: 0.55, green: 0.68, blue: 0.78), KW.lakeDeep.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                )
            MountainRange()
                .fill(Color.white)
                .scaleEffect(y: 0.42, anchor: .top)
                .opacity(0.92)
        }
        .accessibilityHidden(true)
    }
}

struct DalLake: View {
    var body: some View {
        ZStack {
            Ellipse()
                .fill(
                    LinearGradient(colors: [KW.lake, KW.lakeDeep], startPoint: .top, endPoint: .bottom)
                )
            Ellipse()
                .fill(Color.white.opacity(0.28))
                .frame(width: 70, height: 14)
                .offset(x: -20, y: -10)
            Capsule()
                .fill(Color.white.opacity(0.18))
                .frame(width: 46, height: 6)
                .offset(x: 24, y: 8)
        }
        .accessibilityLabel("Dal Lake")
    }
}

struct ShikaraBoat: View {
    var body: some View {
        ZStack {
            Hull()
                .fill(Color(red: 0.45, green: 0.28, blue: 0.16))
                .frame(width: 120, height: 28)
                .offset(y: 18)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(KW.saffron)
                .frame(width: 54, height: 22)
                .offset(y: 2)
            Canopy()
                .fill(Color(red: 0.93, green: 0.82, blue: 0.55))
                .frame(width: 70, height: 28)
                .offset(y: -16)
        }
        .accessibilityLabel("Shikara boat")
    }
}

private struct Hull: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.midY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY), control: CGPoint(x: rect.midX, y: rect.maxY + 8))
        path.addQuadCurve(to: CGPoint(x: 0, y: rect.midY), control: CGPoint(x: rect.midX, y: rect.minY))
        return path
    }
}

private struct Canopy: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.minY - 8))
        path.closeSubpath()
        return path
    }
}

struct TimberHouse: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            RoofShape()
                .fill(Color(red: 0.55, green: 0.24, blue: 0.16))
                .frame(width: 120, height: 48)
                .offset(y: -36)
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(red: 0.72, green: 0.52, blue: 0.32))
                .frame(width: 92, height: 64)
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 3).fill(KW.lakeDeep.opacity(0.8)).frame(width: 16, height: 22)
                RoundedRectangle(cornerRadius: 3).fill(Color(red: 0.45, green: 0.26, blue: 0.14)).frame(width: 18, height: 28)
                RoundedRectangle(cornerRadius: 3).fill(KW.lakeDeep.opacity(0.8)).frame(width: 16, height: 22)
            }
            .offset(y: 10)
        }
        .accessibilityLabel("Wooden Kashmiri house")
    }
}

private struct RoofShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: 0))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: 0, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct ValleyFlower: View {
    var petal: Color = KW.saffron
    var body: some View {
        ZStack {
            Capsule()
                .fill(KW.pine)
                .frame(width: 4, height: 28)
                .offset(y: 14)
            ForEach(0..<5, id: \.self) { petalIndex in
                Capsule()
                    .fill(petal)
                    .frame(width: 10, height: 16)
                    .offset(y: -8)
                    .rotationEffect(.degrees(Double(petalIndex) * 72))
            }
            Circle()
                .fill(KW.gold)
                .frame(width: 8, height: 8)
        }
        .accessibilityHidden(true)
    }
}

struct GardenPatch: View {
    var body: some View {
        HStack(spacing: 10) {
            ValleyFlower(petal: KW.chinar)
            ValleyFlower(petal: KW.gold)
            ValleyFlower(petal: KW.lake)
        }
        .accessibilityHidden(true)
    }
}

struct RegionScenery: View {
    var unitID: String

    var body: some View {
        HStack(spacing: 12) {
            switch unitID {
            case "vegetables":
                ChinarLeaf()
                    .fill(KW.chinar)
                    .frame(width: 42, height: 38)
                GardenPatch()
            case "relations":
                TimberHouse()
                    .frame(width: 120, height: 90)
            case "numbers":
                SnowPeaks()
                    .frame(width: 140, height: 72)
            case "fruits":
                GardenPatch()
                Circle().fill(KW.chinar).frame(width: 22, height: 22)
                Circle().fill(KW.gold).frame(width: 18, height: 18)
            case "colors":
                DalLake()
                    .frame(width: 90, height: 36)
                ShikaraBoat()
                    .frame(width: 90, height: 54)
            default:
                GardenPatch()
                SnowPeaks()
                    .frame(width: 90, height: 48)
            }
        }
        .allowsHitTesting(false)
    }
}
