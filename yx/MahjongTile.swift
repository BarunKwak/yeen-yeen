import SwiftUI

/// A single mahjong tile drawn in SwiftUI: ivory face with a side edge for depth, the traditional
/// magenta ornamental frame of a flower tile, and a glyph in place of the chrysanthemum.
/// Everything is vector, so it stays crisp at any size.
struct MahjongTile: View {
    let glyph: String
    var width: CGFloat = 68

    private var height: CGFloat { width * 1.38 }
    private var corner: CGFloat { width * 0.14 }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(Theme.tileEdge)
                .offset(y: width * 0.07)

            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: [Theme.tileFace, Theme.tileFaceShade], startPoint: .top, endPoint: .bottom))

            frame

            VStack(spacing: width * 0.04) {
                Text(glyph)
                    .font(.system(size: width * 0.5, weight: .black, design: .rounded))
                    .foregroundStyle(Theme.tilePink)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                sprig
            }
            .padding(.top, width * 0.03)
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.18), radius: 6, y: 4)
        .accessibilityHidden(true)
    }

    /// Double border with a small scroll at each corner, like the printed frame on a flower tile.
    private var frame: some View {
        let inset = width * 0.1
        return ZStack {
            RoundedRectangle(cornerRadius: corner * 0.55, style: .continuous)
                .strokeBorder(Theme.tilePink, lineWidth: width * 0.035)
                .padding(inset)
            RoundedRectangle(cornerRadius: corner * 0.35, style: .continuous)
                .strokeBorder(Theme.tilePink.opacity(0.75), lineWidth: width * 0.014)
                .padding(inset + width * 0.055)
            ForEach(0..<4, id: \.self) { i in
                cornerScroll
                    .rotationEffect(.degrees(Double(i) * 90))
                    .offset(
                        x: (i == 1 || i == 2 ? 1 : -1) * (width / 2 - inset - width * 0.06),
                        y: (i >= 2 ? 1 : -1) * (height / 2 - inset - width * 0.06)
                    )
            }
        }
    }

    private var cornerScroll: some View {
        Circle()
            .strokeBorder(Theme.tilePink, lineWidth: width * 0.02)
            .background(Circle().fill(Theme.tileFace))
            .frame(width: width * 0.11, height: width * 0.11)
    }

    /// Two leaves and a stem, the last trace of the chrysanthemum.
    private var sprig: some View {
        ZStack {
            Capsule()
                .fill(Theme.tileGreen)
                .frame(width: width * 0.16, height: width * 0.07)
                .rotationEffect(.degrees(-30))
                .offset(x: -width * 0.08)
            Capsule()
                .fill(Theme.tileGreen)
                .frame(width: width * 0.16, height: width * 0.07)
                .rotationEffect(.degrees(30))
                .offset(x: width * 0.08)
            Rectangle()
                .fill(Theme.tileGreen)
                .frame(width: width * 0.02, height: width * 0.12)
        }
        .frame(height: width * 0.14)
    }
}

/// Five overlapping tiles spelling S·T·A·R·T, each a little askew, as the one tap that begins a chat.
/// Sits on the seam, so it reads as a pile of tiles between the two people.
struct StartTiles: View {
    let action: () -> Void
    var tileWidth: CGFloat = 68

    private let glyphs = ["S", "T", "A", "R", "T"]
    // Fixed "random" tilt and lift per tile so the pile looks tossed but never jitters between renders.
    private let tilts: [Double] = [-7, 4, -3, 6, -5]
    private let lifts: [CGFloat] = [2, -9, 3, -7, 0]

    var body: some View {
        Button(action: action) {
            HStack(spacing: -tileWidth * 0.28) {
                ForEach(glyphs.indices, id: \.self) { i in
                    MahjongTile(glyph: glyphs[i], width: tileWidth)
                        .rotationEffect(.degrees(tilts[i]))
                        .offset(y: lifts[i])
                        .zIndex(Double(i))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
            .contentShape(Rectangle())
        }
        .buttonStyle(TilePressStyle())
        .accessibilityLabel("Start")
        .accessibilityHint("Begins the conversation")
    }
}

/// Presses the whole pile down a touch, like tiles being pushed across the table.
private struct TilePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .offset(y: configuration.isPressed ? 2 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Previews

#Preview("Start tiles") {
    VStack(spacing: 0) {
        Theme.green
        Theme.cream
    }
    .overlay { StartTiles(action: {}) }
    .ignoresSafeArea()
}

#Preview("One tile") {
    MahjongTile(glyph: "S", width: 160)
        .padding(40)
        .background(Theme.cream)
}
