import Lottie
import SwiftUI

/// Named Lottie assets the app knows about.
enum LottieAsset: String {
    /// Mahjong tiles tumbling at the end of a conversation.
    /// TODO(design): drop `mahjong_tile_fall.json` into the `yx` folder; the placeholder below is used until then.
    case mahjongTileFall = "mahjong_tile_fall"

    var fileName: String { rawValue }

    /// Whether the real animation is bundled.
    var isBundled: Bool {
        Bundle.main.url(forResource: fileName, withExtension: "json") != nil
            || Bundle.main.url(forResource: fileName, withExtension: "lottie") != nil
    }
}

/// Thin SwiftUI wrapper around lottie-ios. Falls back to a simple SwiftUI tile-fall placeholder when the
/// named asset isn't in the bundle yet, so the ending state is visible before the real file lands.
struct LottieView: View {
    let asset: LottieAsset
    var loopMode: LottieLoopMode = .playOnce
    var speed: CGFloat = 1

    var body: some View {
        if asset.isBundled {
            LottieAnimationRepresentable(name: asset.fileName, loopMode: loopMode, speed: speed)
        } else {
            MahjongFallPlaceholder()
        }
    }
}

// MARK: - UIKit bridge

private struct LottieAnimationRepresentable: UIViewRepresentable {
    let name: String
    let loopMode: LottieLoopMode
    let speed: CGFloat

    func makeUIView(context: Context) -> LottieAnimationView {
        let view = LottieAnimationView(name: name)
        view.contentMode = .scaleAspectFit
        view.loopMode = loopMode
        view.animationSpeed = speed
        view.backgroundBehavior = .pauseAndRestore
        view.play()
        return view
    }

    func updateUIView(_ uiView: LottieAnimationView, context: Context) {
        uiView.loopMode = loopMode
        uiView.animationSpeed = speed
    }
}

// MARK: - Placeholder

/// A handful of "tiles" dropping and fading. Stands in for the real Lottie file.
private struct MahjongFallPlaceholder: View {
    private struct Tile: Identifiable {
        let id: Int
        let x: CGFloat       // 0...1 across the width
        let delay: Double
        let tilt: Double
    }

    private let tiles: [Tile] = (0..<9).map { index in
        Tile(
            id: index,
            x: CGFloat((index * 7 % 9) + 1) / 10,
            delay: Double(index) * 0.12,
            tilt: Double((index * 37 % 40) - 20)
        )
    }

    @State private var dropped = false

    var body: some View {
        GeometryReader { proxy in
            ForEach(tiles) { tile in
                tileShape
                    .rotationEffect(.degrees(dropped ? tile.tilt : -tile.tilt))
                    .position(
                        x: tile.x * proxy.size.width,
                        y: dropped ? proxy.size.height * 0.78 : -60
                    )
                    .animation(.easeIn(duration: 1.2).delay(tile.delay), value: dropped)
                    .opacity(dropped ? 0 : 1)
                    .animation(.easeIn(duration: 0.5).delay(tile.delay + 1.0), value: dropped)
            }
        }
        .onAppear { dropped = true }
        .allowsHitTesting(false)
    }

    private var tileShape: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Theme.cream)
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(Theme.green, lineWidth: 2)
            )
            .overlay(
                Circle().fill(Theme.red).frame(width: 10, height: 10)
            )
            .frame(width: 34, height: 46)
            .shadow(color: .black.opacity(0.15), radius: 4, y: 3)
    }
}

#Preview("Placeholder fall") {
    LottieView(asset: .mahjongTileFall)
        .background(Theme.green)
}
