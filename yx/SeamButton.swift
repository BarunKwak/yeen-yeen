import SwiftUI

/// The one control that lives on the seam between the two faces.
///
/// It changes job with the conversation:
/// - `idle`: the GO tile (`GoTile`), a two-of-circles mahjong tile reading G / O.
/// - `intro`: nothing. The faces already count 3-2-1 in big digits, and the die arriving at the
///   same moment as the tile leaves is one move too many; it appears when side 1 starts speaking.
/// - running: a single die (`SeamDie`). It counts the short waits, 3-2-1 before someone speaks and
///   5-4-3-2-1 while a translated line is up, and shows a red stop square while someone is talking.
///   It rolls once when a turn goes off for translation.
/// - tapped while running: the die rolls and lands on one big red pip, **Tap again to end**.
///   A second tap within 4 s ends the chat; otherwise it rolls back to where it was.
///
/// Every move is under 300 ms.
struct SeamButton: View {
    let state: ConversationState
    let countdown: Int?
    let timer: PhaseTimer?
    let onBegin: () -> Void
    let onEnd: () -> Void

    @State private var confirming = false
    @State private var tumble = 0
    @State private var revertTask: Task<Void, Never>?

    private enum Mode: Equatable { case begin, hidden, die }

    private var mode: Mode {
        switch state {
        case .idle: return .begin
        case .intro: return .hidden
        default: return .die
        }
    }

    private let dieSize: CGFloat = 56

    var body: some View {
        Group {
            switch mode {
            case .begin:
                GoTile(action: onBegin)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            case .hidden:
                Color.clear.frame(width: dieSize, height: dieSize)
            case .die:
                die
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: mode)
        .onChange(of: state) { _, newState in
            if !newState.isConversationRunning { setConfirming(false) }
            if newState.isProcessing { tumble += 1 }
        }
    }

    // MARK: Die

    private var die: some View {
        Button {
            if confirming {
                setConfirming(false)
                onEnd()
            } else {
                tumble += 1
                setConfirming(true)
            }
        } label: {
            TimelineView(.animation(minimumInterval: 0.2, paused: !state.isShowingTranscript)) { context in
                SeamDie(face: face(at: context.date), tumble: tumble, size: dieSize)
            }
            .padding(4)
            .contentShape(Rectangle())
            .opacity(state.isFailed ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!state.isConversationRunning)
        .overlay(alignment: .top) {
            if confirming {
                Text("Tap again to end")
                    .font(Theme.label(13))
                    .foregroundStyle(Theme.inkMuted)
                    .fixedSize()
                    .offset(y: dieSize + 14)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: confirming)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityHint(Text(accessibilityHint))
    }

    private var accessibilityLabel: String {
        confirming ? "Tap again to end chat" : "End chat"
    }

    private var accessibilityHint: String {
        confirming ? "" : "Shows the seconds left in short waits. Tap to roll, then tap again to end the conversation."
    }

    /// Which face the die shows right now.
    private func face(at date: Date) -> SeamDie.Face {
        if confirming { return .end }
        if let countdown, countdown > 0 { return .pips(countdown) }
        if state.isShowingTranscript, let timer {
            let seconds = timer.secondsRemaining(at: date)
            return seconds > 0 ? .pips(min(seconds, 6)) : .stop
        }
        return .stop
    }

    private func setConfirming(_ value: Bool) {
        revertTask?.cancel()
        revertTask = nil
        confirming = value
        guard value else { return }
        revertTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            confirming = false
        }
    }
}

// MARK: - Previews

#Preview("GO tile") {
    SeamButton(state: .idle, countdown: nil, timer: nil, onBegin: {}, onEnd: {})
        .padding(40)
        .background(Theme.cream)
}

#Preview("Die, transcript 5…1") {
    SeamButton(
        state: .showingTranscriptSide1,
        countdown: nil,
        timer: PhaseTimer(start: .now, duration: 5),
        onBegin: {},
        onEnd: {}
    )
    .padding(40)
    .background(Theme.green)
}

#Preview("Intro: no die") {
    SeamButton(state: .intro, countdown: 3, timer: nil, onBegin: {}, onEnd: {})
        .padding(40)
        .background(Theme.cream)
}

#Preview("Die, countdown 3") {
    SeamButton(state: .recordingSide2, countdown: 3, timer: nil, onBegin: {}, onEnd: {})
        .padding(40)
        .background(Theme.cream)
}

#Preview("Die, failed") {
    SeamButton(state: .failedSide2, countdown: nil, timer: nil, onBegin: {}, onEnd: {})
        .padding(40)
        .background(Theme.cream)
}
