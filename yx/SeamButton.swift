import SwiftUI

/// The one control that lives on the seam between the two faces.
///
/// It changes job with the conversation:
/// - `idle`: the GO tile (`GoTile`), a two-of-circles mahjong tile reading G / O.
/// - `intro` and `ending`: nothing. The faces already count 3-2-1 in big digits, and the tile
///   arriving at the same moment as GO leaves is one move too many; it appears when side 1 starts
///   speaking.
/// - running: the Pause tile (`SeamTile`). Tapping it freezes the conversation. During the short
///   waits the same tile turns into a die and counts: 3-2-1 before side 2 speaks and 5-4-3-2-1
///   while a translated line is up (the model ticks along). A tap still pauses.
/// - `paused`: the same tile showing Play. Tapping it resumes; an **End Conversation** button
///   hangs below it meanwhile.
///
/// Every move is under 300 ms.
struct SeamButton: View {
    let state: ConversationState
    /// The model's entry countdown (3, 2, 1), when one is running.
    let countdown: Int?
    /// Length of the current state, read against the wall clock for the 5-4-3-2-1 count.
    let timer: PhaseTimer?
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
                // One tile for all of these so the glyph crossfades inside it instead of the tile
                // re-entering. The clock only runs while the translated-line count is on.
                TimelineView(.animation(minimumInterval: 0.2, paused: !countsFromClock)) { context in
                    SeamTile(glyph: glyph(at: context.date)) {
                        if mode == .play { onResume() } else { onPause() }
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: mode)
    }

    private var countsFromClock: Bool {
        mode == .pause && state.isShowingTranscript && timer != nil
    }

    /// What the tile shows right now.
    private func glyph(at date: Date) -> SeamTile.Glyph {
        if mode == .play { return .play }
        if let countdown, countdown > 0 { return .pips(countdown) }
        if countsFromClock, let timer {
            let seconds = timer.secondsRemaining(at: date)
            if seconds > 0 { return .pips(min(seconds, 6)) }
        }
        return .pause
    }
}

// MARK: - Previews

#Preview("GO tile") {
    SeamButton(state: .idle, countdown: nil, timer: nil, onBegin: {}, onPause: {}, onResume: {})
        .padding(40)
        .background(Theme.cream)
}

#Preview("Intro: nothing") {
    SeamButton(state: .intro, countdown: 3, timer: nil, onBegin: {}, onPause: {}, onResume: {})
        .padding(40)
        .background(Theme.cream)
}

#Preview("Running: Pause") {
    SeamButton(state: .recordingSide1, countdown: nil, timer: nil, onBegin: {}, onPause: {}, onResume: {})
        .padding(40)
        .background(Theme.green)
}

#Preview("Side 2 countdown: die 3") {
    SeamButton(state: .recordingSide2, countdown: 3, timer: nil, onBegin: {}, onPause: {}, onResume: {})
        .padding(40)
        .background(Theme.cream)
}

#Preview("Translated line: die 5…1") {
    SeamButton(
        state: .showingTranscriptSide1,
        countdown: nil,
        timer: PhaseTimer(start: .now, duration: 5),
        onBegin: {}, onPause: {}, onResume: {}
    )
    .padding(40)
    .background(Theme.green)
}

#Preview("Paused: Play") {
    SeamButton(state: .paused, countdown: nil, timer: nil, onBegin: {}, onPause: {}, onResume: {})
        .padding(40)
        .background(Theme.cream)
}
