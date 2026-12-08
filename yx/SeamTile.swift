import SwiftUI

/// The running-conversation control on the seam, built to the `Pause` / `End` components on the Figma
/// page `00 Inspiration`: a 100 × 100 tile, radius 20, fill `#FFFCF3`, ink glyph, the same two soft
/// drop shadows as the GO tile. Sits centred on the hairline, half on each face.
///
/// `pause` is the Figma component verbatim (two 8 × 32 bars at x 39 / 55, y 34). `play` is a 40 pt
/// ink triangle with rounded joins, centred in the tile, since there is no Play component in the
/// file yet. `pips(n)` turns the tile into a die face (1–6, ink pips on the same tile) for the short
/// count under a translated line; the tile pushes 5° to one side as the face changes, alternating right and left. The patterns are
/// symmetric under a half turn, so both seats read the same number.
struct SeamTile: View {
    enum Glyph: Equatable { case pause, play, pips(Int) }

    let glyph: Glyph
    let action: () -> Void

    @State private var taps = 0
    /// Current lean in degrees; only ever non-zero while a count is changing.
    @State private var tilt = 0.0
    @State private var tiltTask: Task<Void, Never>?
    /// +1 swings to the right, -1 to the left; flips after every count so they alternate.
    @State private var tiltDirection = 1.0

    private let size: CGFloat = 100
    private let corner: CGFloat = 20
    /// The triangle's box; its rounded outline is centred inside it (see `RoundedTriangle`).
    private let playSize: CGFloat = 40

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            face
                .tilePressShade(RoundedRectangle(cornerRadius: Theme.buttonCornerRadius, style: .continuous))
                .rotationEffect(.degrees(tilt))
                .compositingGroup()
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(TilePressStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .onChange(of: glyph) { old, new in
            guard case .pips = new else {
                settleTilt()
                return
            }
            if case .pips = old { swingTilt() }
        }
        .accessibilityLabel(Text(accessibilityLabel))
    }

    /// One small push per count, in a single direction: out to 5°, then a springy return that overshoots
    /// a touch and settles upright. Directions alternate, starting to the right, so a countdown rocks
    /// right, left, right... instead of wiggling the same way every second.
    private func swingTilt() {
        let direction = tiltDirection
        tiltDirection = -direction
        tiltTask?.cancel()
        tiltTask = Task { @MainActor in
            withAnimation(.easeOut(duration: 0.10)) { tilt = 5 * direction }
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.28, bounce: 0.35)) { tilt = 0 }
        }
    }

    /// The count is over (or the tile paused): drop any swing in flight, rest upright, and start the
    /// next countdown to the right again.
    private func settleTilt() {
        tiltTask?.cancel()
        tiltTask = nil
        tiltDirection = 1
        withAnimation(.easeOut(duration: 0.12)) { tilt = 0 }
    }

    private var accessibilityLabel: String {
        switch glyph {
        case .pause: return "Pause conversation"
        case .play: return "Resume conversation"
        case .pips(let n): return "Pause conversation, \(n) second\(n == 1 ? "" : "s") left"
        }
    }

    private var face: some View {
        ZStack(alignment: .topLeading) {
            // Figma shadows carry a negative spread, which SwiftUI's `.shadow` lacks; each shadow is
            // cast by a copy of the tile inset by that spread instead.
            shape.inset(by: 8)
                .fill(Theme.goTileFace)
                .shadow(color: .black.opacity(0.10), radius: 8, y: 16)
            shape.inset(by: 4)
                .fill(Theme.goTileFace)
                .shadow(color: .black.opacity(0.05), radius: 2, y: 4)
            shape.fill(Theme.goTileFace)

            ZStack {
                switch glyph {
                case .pause:
                    pauseBars
                        .transition(.opacity)
                case .play:
                    playTriangle
                        .transition(.opacity)
                case .pips(let n):
                    // The pips swap instantly between counts (the tile tilts instead, see `body`);
                    // only arriving from or leaving for another glyph crossfades.
                    pips(n)
                        .transaction(value: n) { $0.animation = nil }
                        .transition(.opacity)
                }
            }
            .frame(width: size, height: size)
            .animation(.easeInOut(duration: 0.2), value: glyph)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Two 8 × 32 capsules at x 39 and 55, y 34 inside the tile, as in the Figma component.
    private var pauseBars: some View {
        ZStack(alignment: .topLeading) {
            Capsule().fill(Theme.ink).frame(width: 8, height: 32).offset(x: 39, y: 34)
            Capsule().fill(Theme.ink).frame(width: 8, height: 32).offset(x: 55, y: 34)
        }
        .frame(width: size, height: size, alignment: .topLeading)
    }

    /// Centred in the tile.
    private var playTriangle: some View {
        RoundedTriangle(radius: 7)
            .fill(Theme.ink)
            .frame(width: playSize, height: playSize)
    }

    /// Die pips on a 3 × 3 grid centred in the tile: 16 pt ink dots, 20 pt apart, so a full face spans
    /// 56 pt, a little larger than the pause bars and the play triangle.
    private func pips(_ n: Int) -> some View {
        let dot: CGFloat = 16
        let step: CGFloat = 20
        let points = Self.pipLayout(n)
        return ZStack {
            ForEach(points.indices, id: \.self) { index in
                Circle()
                    .fill(Theme.ink)
                    .frame(width: dot, height: dot)
                    .offset(x: points[index].x * step, y: points[index].y * step)
            }
        }
    }

    /// Pip positions in grid units; every pattern is unchanged by a half turn.
    private static func pipLayout(_ n: Int) -> [CGPoint] {
        let tl = CGPoint(x: -1, y: -1), tr = CGPoint(x: 1, y: -1)
        let bl = CGPoint(x: -1, y: 1), br = CGPoint(x: 1, y: 1)
        let ml = CGPoint(x: -1, y: 0), mr = CGPoint(x: 1, y: 0)
        let c = CGPoint.zero
        switch max(1, min(n, 6)) {
        case 1: return [c]
        case 2: return [tl, br]
        case 3: return [tl, c, br]
        case 4: return [tl, tr, bl, br]
        case 5: return [tl, tr, c, bl, br]
        default: return [tl, ml, bl, tr, mr, br]
        }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
    }
}

/// A right-pointing triangle with rounded joins, drawn with tangent arcs so every corner has the
/// same radius regardless of its angle. Rounding the sharp apex pulls the visible tip in further
/// than the two square-ish corners, so the finished outline is re-centred in `rect` afterwards;
/// what you see is centred, not just the construction triangle.
struct RoundedTriangle: Shape {
    var radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let points = [
            CGPoint(x: rect.minX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.midY),
            CGPoint(x: rect.minX, y: rect.maxY),
        ]
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        for i in points.indices {
            path.addArc(tangent1End: points[i], tangent2End: points[(i + 1) % points.count], radius: radius)
        }
        path.closeSubpath()

        let drawn = path.boundingRect
        let shift = CGAffineTransform(
            translationX: rect.midX - drawn.midX,
            y: rect.midY - drawn.midY
        )
        return path.applying(shift)
    }
}

/// Finger down: the tile sinks into the table (0.97, 2 pt down) and its face goes about 11% darker.
/// Shared by the GO tile, the pause / play tile, End Conversation and the Bye plates, so every tile
/// feels the same under the thumb. The style only knows the press; each tile shades its own plate
/// with `tilePressShade(_:)` (the GO and pause tiles pad their labels for a bigger tap target, so a
/// wash over the whole label would show around the plate).
struct TilePressStyle: ButtonStyle {
    /// Every press clacks except End Conversation, which has the shuffle instead.
    var clacks = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.tilePressed, configuration.isPressed)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .offset(y: configuration.isPressed ? 2 : 0)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
            .pressSound(isPressed: configuration.isPressed && clacks)
    }
}

private struct TilePressedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether the enclosing `TilePressStyle` button is held down.
    var tilePressed: Bool {
        get { self[TilePressedKey.self] }
        set { self[TilePressedKey.self] = newValue }
    }
}

/// A black wash (11%) over `shape` while the enclosing `TilePressStyle` button is pressed, in and out
/// over 100 ms. The glyph on the plate darkens by the same factor, so its contrast holds.
private struct TilePressShade<S: Shape>: ViewModifier {
    @Environment(\.tilePressed) private var pressed
    let shape: S

    func body(content: Content) -> some View {
        content
            .overlay {
                shape
                    .fill(.black.opacity(pressed ? 0.11 : 0))
                    .allowsHitTesting(false)
            }
            .animation(.easeOut(duration: 0.1), value: pressed)
    }
}

extension View {
    /// Darkens this plate about 11% while the enclosing `TilePressStyle` button is held.
    func tilePressShade<S: Shape>(_ shape: S) -> some View {
        modifier(TilePressShade(shape: shape))
    }
}

#Preview("Pause, Play and die faces on the seam") {
    VStack(spacing: 24) {
        HStack(spacing: 40) {
            SeamTile(glyph: .pause, action: {})
            SeamTile(glyph: .play, action: {})
        }
        HStack(spacing: 8) {
            ForEach([5, 4, 3, 2, 1], id: \.self) { n in
                SeamTile(glyph: .pips(n), action: {})
            }
        }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background {
        VStack(spacing: 0) {
            Theme.green
            Theme.cream
        }
    }
    .ignoresSafeArea()
}
