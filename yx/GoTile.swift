import SwiftUI

/// The start control, built to the `GO BUTTON` component on the Figma page `00 Inspiration`
/// (frame `IDLE USE THIS`): a two-of-circles mahjong tile whose circles read **G** and **O**.
///
/// Every measurement is taken from the design at 1 : 1 (the frame is a 402 pt iPhone):
/// 150 × 208 tile, radius 20, fill `#FFFCF3`; the "2" index in the top-left corner; two 60 pt
/// circles with a 4 pt green inner stroke; letters in the design-foundation red; two soft drop
/// shadows. It sits centred on the hairline, half on each face.
struct GoTile: View {
    let action: () -> Void

    /// Pointer hover (iPad trackpad, Mac, the simulator's cursor): the tile lifts a little and its
    /// shadow deepens, a quiet hint that it can be tapped. Touch-only iPhones never see this state.
    @State private var hovered = false
    /// Set on release: the tile springs up off the table (with a light haptic) and the conversation
    /// starts while it is still in the air, so the seam transition carries it away.
    @State private var lifted = false

    /// How long the tile is in the air before `action` runs.
    private static let liftDelay: Duration = .milliseconds(140)

    private let size = CGSize(width: 150, height: 208)
    private let corner: CGFloat = 20
    private let circle: CGFloat = 60
    private let circleX: CGFloat = 45
    private let circleYs: [CGFloat] = [40, 108]
    private let letters = ["G", "O"]

    var body: some View {
        Button {
            guard !lifted else { return }
            lifted = true
            Task { @MainActor in
                try? await Task.sleep(for: Self.liftDelay)
                action()
                try? await Task.sleep(for: .milliseconds(400))
                lifted = false
            }
        } label: {
            face
                // Flatten first: without this, `.shadow` is cast by every layer of the face on its
                // own, so the "2", the circle strokes and the letters each grow a halo.
                .compositingGroup()
                .shadow(color: .black.opacity(lifted ? 0.10 : (hovered ? 0.07 : 0)), radius: lifted ? 12 : 10, y: lifted ? 10 : 8)
                .scaleEffect(lifted ? 1.06 : (hovered ? 1.04 : 1))
                .animation(.easeOut(duration: 0.18), value: hovered)
                .animation(.spring(response: 0.22, dampingFraction: 0.6), value: lifted)
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(GoPressStyle())
        .onHover { hovered = $0 }
        .sensoryFeedback(.impact(weight: .light), trigger: lifted) { _, new in new }
        .accessibilityLabel("Go")
        .accessibilityHint("Begins the conversation")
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

            Text("2")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .frame(width: 21, alignment: .center)
                .offset(x: 14, y: 10)

            ForEach(letters.indices, id: \.self) { i in
                ZStack {
                    Circle()
                        .fill(.white)
                    Circle()
                        .strokeBorder(Theme.green, lineWidth: 4)
                    Text(letters[i])
                        .font(Theme.display(48))
                        .foregroundStyle(Theme.red)
                }
                .frame(width: circle, height: circle)
                .offset(x: circleX, y: circleYs[i])
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
    }
}

/// Finger down: the tile sinks into the table (0.97, 2 pt down); the lift on release is `GoTile`'s.
private struct GoPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .offset(y: configuration.isPressed ? 2 : 0)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

#Preview("GO tile on the seam") {
    VStack(spacing: 0) {
        Theme.green
        Theme.cream
    }
    .overlay { GoTile(action: {}) }
    .ignoresSafeArea()
}
