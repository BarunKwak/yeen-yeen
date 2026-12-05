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

    private let size = CGSize(width: 150, height: 208)
    private let corner: CGFloat = 20
    private let circle: CGFloat = 60
    private let circleX: CGFloat = 45
    private let circleYs: [CGFloat] = [40, 108]
    private let letters = ["G", "O"]

    var body: some View {
        Button(action: action) {
            face
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(GoPressStyle())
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

/// Presses the tile down a touch, like a tile being pushed across the table.
private struct GoPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .offset(y: configuration.isPressed ? 2 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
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
