import SwiftUI

/// The one control that lives on the seam between the two faces.
///
/// It changes job with the conversation:
/// - `idle`: the GO tile (`GoTile`), a two-of-circles mahjong tile reading G / O.
/// - `intro` and `ending`: nothing. The faces already count 3-2-1 in big digits, and the tile
///   arriving at the same moment as GO leaves is one move too many; it appears when side 1 starts
///   speaking.
/// - running: the Pause tile (`SeamTile`). Tapping it freezes the conversation.
/// - `paused`: the same tile showing Play. Tapping it resumes; side 1's action bar offers
///   **End Convo** meanwhile.
///
/// Every move is under 300 ms.
struct SeamButton: View {
    let state: ConversationState
    let onBegin: () -> Void
    let onPause: () -> Void
    let onResume: () -> Void

    private enum Mode: Equatable { case begin, hidden, pause, play }

    private var mode: Mode {
        switch state {
        case .idle: return .begin
        case .intro, .ending: return .hidden
        case .paused: return .play
        default: return .pause
        }
    }

    private let tileSize: CGFloat = 100

    var body: some View {
        Group {
            switch mode {
            case .begin:
                GoTile(action: onBegin)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            case .hidden:
                Color.clear.frame(width: tileSize, height: tileSize)
            case .pause, .play:
                // One tile for both so the glyph crossfades inside it instead of the tile re-entering.
                SeamTile(glyph: mode == .play ? .play : .pause) {
                    if mode == .play { onResume() } else { onPause() }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: mode)
    }
}

// MARK: - Previews

#Preview("GO tile") {
    SeamButton(state: .idle, onBegin: {}, onPause: {}, onResume: {})
        .padding(40)
        .background(Theme.cream)
}

#Preview("Intro: nothing") {
    SeamButton(state: .intro, onBegin: {}, onPause: {}, onResume: {})
        .padding(40)
        .background(Theme.cream)
}

#Preview("Running: Pause") {
    SeamButton(state: .recordingSide1, onBegin: {}, onPause: {}, onResume: {})
        .padding(40)
        .background(Theme.green)
}

#Preview("Paused: Play") {
    SeamButton(state: .paused, onBegin: {}, onPause: {}, onResume: {})
        .padding(40)
        .background(Theme.cream)
}
