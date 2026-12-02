import SwiftUI

/// A flat die that sits on the hairline, half on each face.
///
/// It is split at the seam so it reads on both backgrounds: a light body with dark pips on the green
/// half, a dark body with light pips on the cream half. Pip patterns for 1–6 are symmetric under a
/// half turn, so the same face reads correctly from both seats.
///
/// Changing `face` turns the pips a quarter turn (200 ms); bumping `tumble` rolls the whole die
/// (half turn with a lift, 280 ms). Nothing here is longer than 300 ms.
struct SeamDie: View {
    enum Face: Hashable {
        case blank
        case pips(Int)
        /// Single red pip: "tap again to end".
        case end
    }

    let face: Face
    /// Counter; every increment plays one roll.
    var tumble: Int = 0
    var size: CGFloat = 56

    @State private var quarterTurns = 0

    var body: some View {
        ZStack {
            half(fill: Theme.tileFace, pip: Theme.ink)
                .mask(alignment: .top) { Rectangle().frame(height: size / 2) }
            half(fill: Theme.ink, pip: Theme.tileFace)
                .mask(alignment: .bottom) { Rectangle().frame(height: size / 2) }
        }
        .frame(width: size, height: size)
        .onChange(of: face) { _, _ in
            quarterTurns += 1
        }
    }

    private func half(fill: Color, pip: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(fill)
            pips(pip)
                .rotationEffect(.degrees(Double(quarterTurns) * 90))
                .animation(.easeOut(duration: 0.2), value: quarterTurns)
        }
        .rotationEffect(.degrees(Double(tumble) * 180))
        .phaseAnimator([false, true], trigger: tumble) { view, lifted in
            view.scaleEffect(lifted ? 1.12 : 1)
        } animation: { _ in
            .easeInOut(duration: 0.14)
        }
        .animation(.easeInOut(duration: 0.28), value: tumble)
    }

    private func pips(_ color: Color) -> some View {
        let dot = size * 0.17
        let step = size * 0.24
        let points = Self.layout(for: face)
        let pipColor = face == .end ? Theme.red : color
        return ZStack {
            ForEach(points.indices, id: \.self) { index in
                Circle()
                    .fill(pipColor)
                    .frame(width: dot, height: dot)
                    .offset(x: points[index].x * step, y: points[index].y * step)
            }
        }
        .transition(.opacity)
        .id(face)
        .animation(.easeOut(duration: 0.2), value: face)
    }

    /// Pip positions on a 3×3 grid, in units of the grid step.
    private static func layout(for face: Face) -> [CGPoint] {
        let tl = CGPoint(x: -1, y: -1), tr = CGPoint(x: 1, y: -1)
        let bl = CGPoint(x: -1, y: 1), br = CGPoint(x: 1, y: 1)
        let ml = CGPoint(x: -1, y: 0), mr = CGPoint(x: 1, y: 0)
        let c = CGPoint.zero
        switch face {
        case .blank: return []
        case .end: return [c]
        case .pips(let n):
            switch max(0, min(n, 6)) {
            case 1: return [c]
            case 2: return [tl, br]
            case 3: return [tl, c, br]
            case 4: return [tl, tr, bl, br]
            case 5: return [tl, tr, c, bl, br]
            case 6: return [tl, ml, bl, tr, mr, br]
            default: return []
            }
        }
    }
}

// MARK: - Previews

#Preview("All faces") {
    VStack(spacing: 0) {
        Theme.green
        Theme.cream
    }
    .overlay {
        HStack(spacing: 20) {
            ForEach([5, 4, 3, 2, 1], id: \.self) { n in
                SeamDie(face: .pips(n))
            }
            SeamDie(face: .blank)
            SeamDie(face: .end)
        }
    }
    .ignoresSafeArea()
}
