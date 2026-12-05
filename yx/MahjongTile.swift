import SwiftUI

/// A single mahjong tile drawn in SwiftUI: ivory face on a thick side edge (the tile's depth shows
/// along the bottom and right, as if lit from the top left), the double ornamental frame of a flower
/// tile with a small scroll at each corner, and a glyph in place of the chrysanthemum with a leaf
/// sprig beneath. Everything is vector, so it stays crisp at any size.
struct MahjongTile: View {
    let glyph: String
    var width: CGFloat = 68
    /// Face proportions. Mahjong tiles are about 1 : 1.38; the START tile is wider than it is tall.
    var aspect: CGFloat = 1.38
    /// Frame, scrolls and glyph colour. Flower tiles are magenta; the START tile uses the house red.
    var accent: Color = Theme.tilePink
    /// Glyph size relative to the tile's shorter side.
    var glyphScale: CGFloat = 0.5

    private var height: CGFloat { width * aspect }
    private var unit: CGFloat { min(width, height) }
    private var corner: CGFloat { unit * 0.14 }
    /// Thickness of the visible side edge.
    private var depth: CGFloat { unit * 0.09 }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(Theme.tileEdge)
                .offset(x: depth * 0.6, y: depth)

            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: [Theme.tileFace, Theme.tileFaceShade], startPoint: .top, endPoint: .bottom))

            frame

            VStack(spacing: unit * 0.05) {
                Text(glyph)
                    .font(.system(size: unit * glyphScale, weight: .black, design: .rounded))
                    .foregroundStyle(accent)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                sprig
            }
            .padding(.top, unit * 0.03)
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.2), radius: 8, x: 2, y: 6)
        .accessibilityHidden(true)
    }

    /// Double border with a small scroll at each corner, like the printed frame on a flower tile.
    private var frame: some View {
        let inset = unit * 0.1
        return ZStack {
            RoundedRectangle(cornerRadius: corner * 0.55, style: .continuous)
                .strokeBorder(accent, lineWidth: unit * 0.035)
                .padding(inset)
            RoundedRectangle(cornerRadius: corner * 0.35, style: .continuous)
                .strokeBorder(accent.opacity(0.75), lineWidth: unit * 0.014)
                .padding(inset + unit * 0.055)
            ForEach(0..<4, id: \.self) { i in
                cornerScroll
                    .offset(
                        x: (i == 1 || i == 2 ? 1 : -1) * (width / 2 - inset - unit * 0.06),
                        y: (i >= 2 ? 1 : -1) * (height / 2 - inset - unit * 0.06)
                    )
            }
        }
    }

    private var cornerScroll: some View {
        Circle()
            .strokeBorder(accent, lineWidth: unit * 0.02)
            .background(Circle().fill(Theme.tileFace))
            .frame(width: unit * 0.11, height: unit * 0.11)
    }

    /// Two leaves and a stem, the last trace of the chrysanthemum.
    private var sprig: some View {
        ZStack {
            Capsule()
                .fill(Theme.tileGreen)
                .frame(width: unit * 0.16, height: unit * 0.07)
                .rotationEffect(.degrees(-30))
                .offset(x: -unit * 0.08)
            Capsule()
                .fill(Theme.tileGreen)
                .frame(width: unit * 0.16, height: unit * 0.07)
                .rotationEffect(.degrees(30))
                .offset(x: unit * 0.08)
            Rectangle()
                .fill(Theme.tileGreen)
                .frame(width: unit * 0.02, height: unit * 0.12)
        }
        .frame(height: unit * 0.14)
    }
}

/// One wide tile reading START, lying on the seam between the two people. Red frame and lettering,
/// the leaf sprig beneath, and three short strokes off its top-right corner: "tap this one".
struct StartTile: View {
    let action: () -> Void
    var tileWidth: CGFloat = 168

    private var tileHeight: CGFloat { tileWidth * 0.68 }

    var body: some View {
        Button(action: action) {
            MahjongTile(glyph: "START", width: tileWidth, aspect: 0.68, accent: Theme.red, glyphScale: 0.34)
                .overlay(alignment: .topTrailing) {
                    tapStrokes
                        .offset(x: tileWidth * 0.16, y: -tileHeight * 0.3)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(TilePressStyle())
        .accessibilityLabel("Start")
        .accessibilityHint("Begins the conversation")
    }

    /// Three strokes fanning out from the corner, like the emphasis marks in a comic.
    private var tapStrokes: some View {
        let length = tileWidth * 0.11
        return ZStack {
            ForEach(0..<3, id: \.self) { i in
                Capsule()
                    .fill(Theme.tileFace)
                    .frame(width: tileWidth * 0.025, height: length)
                    .offset(y: -length * 0.9)
                    .rotationEffect(.degrees(Double(i) * 32 - 10))
            }
        }
        .frame(width: length * 2.4, height: length * 2.4)
        .accessibilityHidden(true)
    }
}

/// Presses the tile down onto its edge, like a tile being pushed across the table.
private struct TilePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .offset(x: configuration.isPressed ? 2 : 0, y: configuration.isPressed ? 3 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Previews

#Preview("Start tile") {
    VStack(spacing: 0) {
        Theme.green
        Theme.cream
    }
    .overlay { StartTile(action: {}) }
    .ignoresSafeArea()
}

#Preview("One flower tile") {
    MahjongTile(glyph: "S", width: 160)
        .padding(40)
        .background(Theme.cream)
}
