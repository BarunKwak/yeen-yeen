import SwiftUI

/// A flat white die with red pips that sits on the hairline, half on each face.
///
/// Pip patterns for 1–6 are symmetric under a half turn, so the same face reads correctly from both
/// seats. A hairline edge keeps the white body visible on cream.
///
/// Changing `face` turns the pips a quarter turn (200 ms); bumping `tumble` rolls the whole die
/// (half turn with a lift, 280 ms). Nothing here is longer than 300 ms.
struct SeamDie: View {
    enum Face: Hashable {
        /// Red stop square: shown while someone is speaking, when there is nothing to count.
        case stop
        case pips(Int)
        /// One big red pip, like the ace on a Chinese die: "tap again to end".
        case end
    }

    let face: Face
    /// Counter; every increment plays one roll.
    var tumble: Int = 0
    var size: CGFloat = 56

    @State private var quarterTurns = 0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(Theme.dieFace)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                        .strokeBorder(Theme.dieEdge, lineWidth: 1)
                )
            pips
                .rotationEffect(.degrees(Double(quarterTurns) * 90))
                .animation(.easeOut(duration: 0.2), value: quarterTurns)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(Double(tumble) * 180))
        .phaseAnimator([false, true], trigger: tumble) { view, lifted in
            view.scaleEffect(lifted ? 1.12 : 1)
        } animation: { _ in
            .easeInOut(duration: 0.14)
        }
        .animation(.easeInOut(duration: 0.28), value: tumble)
        .onChange(of: face) { _, _ in
            quarterTurns += 1
        }
    }

    private var pips: some View {
        let dot = size * (face == .end ? 0.38 : 0.21)
        let step = size * 0.25
        let points = Self.layout(for: face)
        return ZStack {
            if face == .stop {
                RoundedRectangle(cornerRadius: size * 0.05, style: .continuous)
                    .fill(Theme.red)
                    .frame(width: size * 0.32, height: size * 0.32)
            }
            ForEach(points.indices, id: \.self) { index in
                Circle()
                    .fill(Theme.red)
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
        case .stop: return []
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
            SeamDie(face: .stop)
            SeamDie(face: .end)
        }
    }
    .ignoresSafeArea()
}
