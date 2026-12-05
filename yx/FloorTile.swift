import SwiftUI

/// The cha chaan teng floor tile from the Figma page `00 Inspiration` (component `Tile`, 60 × 60),
/// drawn natively so it can be laid by the hundred without an image per tile.
///
/// Geometry at 1 : 1 on the 60 pt design: an ivory square with a 1 pt green border; four 11 pt
/// squares in the corners and a 19.17 pt square in the centre, both in the lighter tile green with
/// the foundation green as their line; a diagonal from each corner to the centre square, and a cross
/// from each mid-edge to it. Everything scales with `rect`.
enum FloorTile {
    /// Side of one tile in the design, and the size the floor is laid at.
    static let size: CGFloat = 60

    static func draw(in context: inout GraphicsContext, rect: CGRect) {
        let unit = rect.width / size
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: unit, y: unit)

        let line = GraphicsContext.Shading.color(Theme.green)
        let fill = GraphicsContext.Shading.color(Theme.floorTileGreen)

        let face = Path(CGRect(x: 0.5, y: 0.5, width: 59, height: 59))
        context.fill(face, with: .color(Theme.goTileFace))
        context.stroke(face, with: line, lineWidth: 1)

        var diagonals = Path()
        diagonals.move(to: CGPoint(x: 1.361, y: 0.654)); diagonals.addLine(to: CGPoint(x: 24.361, y: 24.654))
        diagonals.move(to: CGPoint(x: 35.639, y: 24.654)); diagonals.addLine(to: CGPoint(x: 58.639, y: 0.654))
        diagonals.move(to: CGPoint(x: 59.154, y: 58.361)); diagonals.addLine(to: CGPoint(x: 35.154, y: 35.361))
        diagonals.move(to: CGPoint(x: 24.361, y: 35.346)); diagonals.addLine(to: CGPoint(x: 1.361, y: 59.346))
        context.stroke(diagonals, with: line, lineWidth: 1)

        for origin in [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 48.5, y: 0.5), CGPoint(x: 48.5, y: 48.5), CGPoint(x: 0.5, y: 48.5)] {
            let corner = Path(CGRect(origin: origin, size: CGSize(width: 11, height: 11)))
            context.fill(corner, with: fill)
            context.stroke(corner, with: line, lineWidth: 1)
        }

        let centre = Path(CGRect(x: 20.4167, y: 20.4167, width: 19.1667, height: 19.1667))
        context.fill(centre, with: fill)
        context.stroke(centre, with: line, lineWidth: 0.8333)

        var cross = Path()
        cross.move(to: CGPoint(x: 30.5, y: 1)); cross.addLine(to: CGPoint(x: 30.5, y: 20))
        cross.move(to: CGPoint(x: 30.5, y: 40)); cross.addLine(to: CGPoint(x: 30.5, y: 59))
        cross.move(to: CGPoint(x: 1, y: 29.5)); cross.addLine(to: CGPoint(x: 20, y: 29.5))
        cross.move(to: CGPoint(x: 40, y: 29.5)); cross.addLine(to: CGPoint(x: 59, y: 29.5))
        context.stroke(cross, with: line, lineWidth: 1)
    }
}

/// One tile, for previews and anywhere a single tile is wanted.
struct FloorTileView: View {
    var body: some View {
        Canvas { context, size in
            FloorTile.draw(in: &context, rect: CGRect(origin: .zero, size: size))
        }
        .frame(width: FloorTile.size, height: FloorTile.size)
    }
}

/// The floor taking over the screen at the end of a conversation: a grid of tiles anchored at the
/// top-left corner (clipped at the right and bottom edges, like a real floor), each tile landing a
/// little after the one above and to the left of it, so the pattern ripples diagonally from the
/// top-left to the bottom-right and then stays.
///
/// Drawn in one `Canvas` from the time since appearance, so a hundred tiles cost one view and no
/// per-tile state; the timeline pauses once the last tile has landed.
struct TileRipple: View {
    /// Delay between one diagonal of tiles and the next.
    var step: TimeInterval = 0.055
    /// How long each tile takes to land (scale 0.6 → 1, opacity 0 → 1).
    var landing: TimeInterval = 0.28

    @State private var start = Date()
    @State private var finished = false

    var body: some View {
        TimelineView(.animation(paused: finished)) { timeline in
            Canvas { context, size in
                let elapsed = timeline.date.timeIntervalSince(start)
                let tile = FloorTile.size
                let cols = Int(ceil(size.width / tile))
                let rows = Int(ceil(size.height / tile))
                for row in 0..<rows {
                    for col in 0..<cols {
                        let progress = min(max((elapsed - Double(col + row) * step) / landing, 0), 1)
                        guard progress > 0 else { continue }
                        let eased = 1 - pow(1 - progress, 3)
                        let rect = CGRect(x: CGFloat(col) * tile, y: CGFloat(row) * tile, width: tile, height: tile)
                        var tileContext = context
                        tileContext.opacity = eased
                        let scale = 0.6 + 0.4 * eased
                        tileContext.translateBy(x: rect.midX, y: rect.midY)
                        tileContext.scaleBy(x: scale, y: scale)
                        tileContext.translateBy(x: -rect.midX, y: -rect.midY)
                        FloorTile.draw(in: &tileContext, rect: rect)
                    }
                }
            }
        }
        .onAppear { start = Date() }
        .task {
            // Generous: the last diagonal is (cols + rows − 2) steps away, about 20 on a phone.
            try? await Task.sleep(for: .seconds(step * 60 + landing + 0.1))
            finished = true
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Bye! / 拜拜! at the end of a conversation: the idle headline's big display type in the foundation
/// red, on a plate cut like the GO tile (20 pt corners, the GO tile's cream and its two drop
/// shadows). Tapping it returns to idle.
struct ByeTile: View {
    let text: String
    let action: () -> Void

    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            Text(text)
                .font(Theme.display(88))
                .tracking(-1)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(Theme.red)
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
                .background {
                    // Figma shadows carry a negative spread, which SwiftUI's `.shadow` lacks; each
                    // shadow is cast by a copy of the plate inset by that spread, as in `GoTile`.
                    ZStack {
                        shape.inset(by: 8)
                            .fill(Theme.goTileFace)
                            .shadow(color: .black.opacity(0.10), radius: 8, y: 16)
                        shape.inset(by: 4)
                            .fill(Theme.goTileFace)
                            .shadow(color: .black.opacity(0.05), radius: 2, y: 4)
                        shape.fill(Theme.goTileFace)
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(TilePressStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .accessibilityHint("Returns to the start")
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.buttonCornerRadius, style: .continuous)
    }
}

#Preview("Floor tile") {
    FloorTileView()
        .padding()
        .background(Theme.cream)
}

#Preview("Tile ripple") {
    ZStack {
        VStack(spacing: 0) {
            Theme.green
            Theme.cream
        }
        TileRipple()
        VStack(spacing: 0) {
            ByeTile(text: "拜拜!", action: {})
                .frame(maxHeight: .infinity)
                .rotationEffect(.degrees(180))
            ByeTile(text: "Bye!", action: {})
                .frame(maxHeight: .infinity)
        }
    }
    .ignoresSafeArea()
}
