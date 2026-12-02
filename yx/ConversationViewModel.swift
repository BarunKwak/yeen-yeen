import Foundation
import Observation

/// One mock round trip: side 1 speaks, then side 2 answers. The script cycles until END is tapped.
///
/// Side-2 text is standard written Chinese with Hong Kong usage (書面語), Traditional characters.
/// TODO(speech): replace with live recognition results.
/// TODO(translation): replace with the translation service response.
struct MockExchange {
    let side1: TranscriptLine
    let side2: TranscriptLine

    static let sample: [MockExchange] = [
        MockExchange(
            side1: TranscriptLine(
                speaker: .side1,
                english: "Hi! Could we get a table for two, please?",
                other: "你好！請問可以安排一張兩人桌嗎？"
            ),
            side2: TranscriptLine(
                speaker: .side2,
                english: "Of course. Would you like to sit by the window?",
                other: "當然可以。請問想坐窗邊嗎？"
            )
        ),
        MockExchange(
            side1: TranscriptLine(
                speaker: .side1,
                english: "Yes, by the window would be lovely. Thank you.",
                other: "好的，窗邊最好，謝謝。"
            ),
            side2: TranscriptLine(
                speaker: .side2,
                english: "This way, please. The menu is on the table.",
                other: "請跟我來，菜單在桌上。"
            )
        ),
    ]
}

/// How long the current state will last on its own, so views can draw an ambient countdown (the seam die)
/// without the model ticking. Views compute progress from `start` and the wall clock.
struct PhaseTimer: Equatable {
    let start: Date
    /// Total length in seconds, already scaled by the model's `timeScale`.
    let duration: TimeInterval

    func progress(at now: Date) -> Double {
        guard duration > 0 else { return 1 }
        return min(1, max(0, now.timeIntervalSince(start) / duration))
    }

    func secondsRemaining(at now: Date) -> Int {
        max(0, Int((duration - now.timeIntervalSince(start)).rounded(.up)))
    }
}

/// Owns the conversation state and advances it. All transition logic lives here (and in
/// `ConversationState.next` / `.retry` / `.failed`); views only render and send intents.
@MainActor
@Observable
final class ConversationViewModel {
    // MARK: Observable state

    private(set) var state: ConversationState = .idle

    /// Current "3, 2, 1" value while a state's entry countdown is running; `nil` otherwise.
    private(set) var countdown: Int?

    /// Countdown plus auto-advance length of the current state; `nil` when the state waits for input.
    private(set) var phaseTimer: PhaseTimer?

    /// The line being shown large during `showingTranscriptSide1` / `showingTranscriptSide2`.
    private(set) var currentLine: TranscriptLine?

    /// Everything said so far in this conversation.
    /// TODO(persistence): store finished conversations for the summary and history screens.
    private(set) var history: [TranscriptLine] = []

    /// When `false`, states never advance on their own; use `advance()` (debug button).
    var autoAdvances: Bool

    // MARK: Dependencies

    private let sounds: SoundPlayer
    private let script: [MockExchange]
    /// Multiplier applied to every delay. `1` is real time; previews and tests can speed things up.
    private let timeScale: Double

    private var exchangeIndex = 0
    private var stateTask: Task<Void, Never>?

    init(
        sounds: SoundPlayer = .shared,
        script: [MockExchange] = MockExchange.sample,
        initialState: ConversationState = .idle,
        autoAdvances: Bool = true,
        timeScale: Double = 1
    ) {
        self.sounds = sounds
        self.script = script
        self.autoAdvances = autoAdvances
        self.timeScale = timeScale
        enter(initialState)
    }

    // MARK: Derived

    var isCountingDown: Bool { countdown != nil }

    func phase(for side: Side) -> FacePhase {
        state.phase(for: side, isCountingDown: isCountingDown)
    }

    private var currentExchange: MockExchange? {
        script.indices.contains(exchangeIndex) ? script[exchangeIndex] : nil
    }

    // MARK: Intents

    /// Start a new conversation from `idle`.
    func start() {
        guard state == .idle else { return }
        advance()
    }

    /// This side has finished speaking. Only meaningful while recording.
    func done() {
        guard state.isRecording else { return }
        advance()
    }

    /// Record the failed side again.
    func retry() {
        guard let target = state.retry else { return }
        enter(target)
    }

    /// Give up on the failed message and pass the turn.
    func skip() {
        guard state.isFailed else { return }
        advance()
    }

    /// Side 1 doesn't want to wait out the translated-text hero.
    func skipTranscript() {
        guard state.isShowingTranscript else { return }
        advance()
    }

    /// End the conversation right now, from any running state.
    func end() {
        guard state.isConversationRunning else { return }
        enter(.ending)
    }

    /// Move to the next state immediately, cancelling any running timer. Used by the debug button.
    func advance() {
        let next = state.next
        if state == .showingTranscriptSide2, next == .recordingSide1, !script.isEmpty {
            exchangeIndex = (exchangeIndex + 1) % script.count
        }
        enter(next)
    }

    /// Debug: pretend the current processing step failed.
    /// TODO(translation): call this from the real pipeline on network / empty-transcript errors.
    func failCurrentTurn() {
        guard let target = state.failed else { return }
        enter(target)
    }

    /// Drop everything and go back to `idle`.
    func reset() {
        enter(.idle)
    }

    // MARK: Transitions

    private func enter(_ newState: ConversationState) {
        stateTask?.cancel()
        stateTask = nil
        countdown = nil

        state = newState
        phaseTimer = Self.phaseTimer(for: newState, timeScale: timeScale)
        apply(entering: newState)
        playCue(entering: newState)

        stateTask = Task { [weak self] in
            await self?.runTimers(for: newState)
        }
    }

    /// Side effects on entering a state (data, not timing).
    private func apply(entering newState: ConversationState) {
        switch newState {
        case .idle:
            exchangeIndex = 0
            currentLine = nil
        case .intro:
            exchangeIndex = 0
            currentLine = nil
            history = []
        case .recordingSide1, .recordingSide2:
            // TODO(speech): start the recorder for this side here; stop it in `done()`.
            currentLine = nil
        case .processingSide1, .processingSide2:
            // TODO(translation): upload the recording, transcribe, translate; then `advance()` or `failCurrentTurn()`.
            break
        case .showingTranscriptSide1:
            if let line = currentExchange?.side1 {
                record(line)
            }
        case .showingTranscriptSide2:
            if let line = currentExchange?.side2 {
                record(line)
            }
        case .failedSide1, .failedSide2:
            currentLine = nil
        case .ending:
            // TODO(summary): kick off the summary request over `history` here.
            currentLine = nil
        }
    }

    /// Show `line` large and add it to the history. The script cycles, so each utterance gets a fresh id
    /// rather than reusing the static sample's; history entries must stay unique.
    private func record(_ line: TranscriptLine) {
        let utterance = TranscriptLine(speaker: line.speaker, english: line.english, other: line.other)
        currentLine = utterance
        history.append(utterance)
    }

    private func playCue(entering newState: ConversationState) {
        switch newState {
        case .intro: sounds.play(.shuffle)
        case .recordingSide1: sounds.play(.pong)
        case .showingTranscriptSide1, .showingTranscriptSide2: sounds.play(.clack)
        case .ending: sounds.play(.shuffle)
        default: break
        }
    }

    /// Runs the entry countdown and the auto-advance delay for a state. Cancelled by `enter(_:)`.
    private func runTimers(for enteredState: ConversationState) async {
        guard !Task.isCancelled else { return }
        do {
            if enteredState.countdownSeconds > 0 {
                for tick in stride(from: enteredState.countdownSeconds, through: 1, by: -1) {
                    countdown = tick
                    sounds.play(.countdownBeep)
                    try await sleep(.seconds(1))
                }
                countdown = nil
                if enteredState == .recordingSide2 {
                    sounds.play(.pong)
                }
            }

            guard autoAdvances, let delay = enteredState.autoAdvanceDelay else { return }
            try await sleep(delay)
            guard !Task.isCancelled, state == enteredState else { return }
            advance()
        } catch {
            // Cancelled: a newer state took over.
        }
    }

    private func sleep(_ duration: Duration) async throws {
        try await Task.sleep(for: duration * timeScale)
    }

    /// Nominal length of `state`; independent of `autoAdvances` so previews still show a count.
    private static func phaseTimer(for state: ConversationState, timeScale: Double) -> PhaseTimer? {
        guard let delay = state.autoAdvanceDelay else { return nil }
        let total = (Double(state.countdownSeconds) + delay.seconds) * timeScale
        return PhaseTimer(start: .now, duration: total)
    }
}

private extension Duration {
    var seconds: Double {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}

// MARK: - Previews

#if DEBUG
extension ConversationViewModel {
    /// A frozen view model parked in `state`, for previews. Seeds one line of history so the pinned strip shows.
    static func preview(_ state: ConversationState, countdown: Int? = nil) -> ConversationViewModel {
        let model = ConversationViewModel(
            sounds: SoundPlayer(bundle: .main),
            initialState: state,
            autoAdvances: false
        )
        model.stateTask?.cancel()
        model.countdown = countdown
        if model.history.isEmpty, state.isConversationRunning, state != .intro {
            model.history = [MockExchange.sample[0].side1]
        }
        return model
    }
}
#endif
