import Foundation
import Observation

/// One scripted round trip: side 1 speaks, then side 2 answers. Played back by `MockTranslationService`
/// when no API key is configured; the script cycles until END is tapped.
///
/// Side-2 text is standard written Chinese with Hong Kong usage (書面語), Traditional characters.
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

/// How long the current state will last on its own, so views can draw an ambient countdown without
/// the model ticking. Views compute progress from `start` and the wall clock.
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

    /// Why the last turn failed, for the debug overlay. Cleared when a new turn starts processing.
    private(set) var lastError: String?

    /// What the faces should say about the failure while a failed state is up.
    private(set) var lastFailure: TurnFailure = .noSpeech

    /// Live microphone level, 0…1, while a recording state is active; 0 otherwise.
    private(set) var inputLevel: Double = 0

    /// Where `resume()` goes; set by `pause()`, cleared on resume or end.
    private(set) var resumeState: ConversationState?

    /// The state that was showing when Pause was tapped. The faces keep rendering it, frozen, under
    /// the glass layer; `nil` unless `state == .paused`.
    private(set) var pausedFrom: ConversationState?

    /// When `false`, states never advance on their own; use `advance()` (debug button). The pipeline
    /// still runs and parks its result until `advance()` is tapped.
    var autoAdvances: Bool

    // MARK: Dependencies

    private let sounds: SoundPlayer
    private let recorder: AudioRecording
    private let service: TranslationService
    /// Multiplier applied to every delay. `1` is real time; previews and tests can speed things up.
    private let timeScale: Double

    private var stateTask: Task<Void, Never>?
    private var pipelineTask: Task<Void, Never>?
    private var meterTask: Task<Void, Never>?
    /// Audio captured by the recording state that just ended, waiting for the processing state.
    private var lastAudio: RecordedAudio?
    /// The pipeline's result, shown when the matching transcript state is entered.
    private var pendingLine: TranscriptLine?
    /// Seconds left on a translated line. `moreTime()` adds to this while the hold is counting down.
    private var transcriptSecondsRemaining = 0

    /// - Parameter service: `nil` uses the scripted mock, with its delay scaled like everything else.
    init(
        sounds: SoundPlayer = .shared,
        recorder: AudioRecording,
        service: TranslationService? = nil,
        initialState: ConversationState = .idle,
        autoAdvances: Bool = true,
        timeScale: Double = 1
    ) {
        self.sounds = sounds
        sounds.preload()
        self.recorder = recorder
        self.service = service ?? MockTranslationService(delay: .seconds(1.5 * timeScale))
        self.autoAdvances = autoAdvances
        self.timeScale = timeScale
        enter(initialState)
    }

    // MARK: Derived

    var isCountingDown: Bool { countdown != nil }

    /// The state the faces should draw: the live one, or the frozen one while paused.
    var displayState: ConversationState {
        state == .paused ? (pausedFrom ?? state) : state
    }

    func phase(for side: Side) -> FacePhase {
        displayState.phase(for: side, isCountingDown: isCountingDown)
    }

    // MARK: Intents

    /// Ask for microphone permission and set up the audio session. Call once when the screen appears,
    /// so the prompt doesn't land in the middle of the intro countdown.
    func prepareAudio() {
        Task { await recorder.prepare() }
    }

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

    /// Side 1 needs longer to read the translated line. Each tap adds ten seconds to the hold
    /// and to the seam die's clock. The wording of the line does not change.
    func moreTime() {
        guard state.isShowingTranscript else { return }
        transcriptSecondsRemaining += 10
        if let timer = phaseTimer {
            phaseTimer = PhaseTimer(start: timer.start, duration: timer.duration + 10 * timeScale)
        }
    }

    /// Freeze the conversation (Pause tile). The recorder stops and that audio is dropped, any
    /// round trip is cancelled, timers stop. Play picks up at `state.resumeTarget`.
    func pause() {
        guard state.isConversationRunning, let target = state.resumeTarget else { return }
        let frozen = state
        let frozenCountdown = countdown
        resumeState = target
        enter(.paused)
        // Keep the picture exactly as it was: same phase, same digit, same line.
        pausedFrom = frozen
        countdown = frozenCountdown
    }

    /// Continue after `pause()` (Play tile): the interrupted turn restarts from its recording step, or
    /// the conversation moves on if a translated line was already up.
    func resume() {
        guard state == .paused else { return }
        let target = resumeState ?? .recordingSide1
        resumeState = nil
        pausedFrom = nil
        enter(target)
    }

    /// End the conversation right now, from any running or paused state.
    func end() {
        guard state.isConversationRunning else { return }
        resumeState = nil
        pausedFrom = nil
        enter(.ending)
    }

    /// Move to the next state immediately, cancelling any running timer or pipeline call. Used by
    /// the debug button and by the pipeline when a turn comes back. While paused it resumes.
    func advance() {
        if state == .paused {
            resume()
        } else {
            enter(state.next)
        }
    }

    /// The current processing step failed (network, no speech, bad response). Also the debug button.
    func failCurrentTurn(_ reason: TurnFailure = .noSpeech) {
        guard let target = state.failed else { return }
        lastFailure = reason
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
        pipelineTask?.cancel()
        pipelineTask = nil
        meterTask?.cancel()
        meterTask = nil
        inputLevel = 0
        countdown = nil
        if state.isRecording {
            lastAudio = recorder.stop()
        }

        if state == .ending && newState != .ending {
            sounds.stop(.shuffle, fadeOut: 0.3)
        }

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
            currentLine = nil
            pendingLine = nil
            pausedFrom = nil
        case .intro:
            currentLine = nil
            pendingLine = nil
            history = []
        case .recordingSide1, .recordingSide2:
            currentLine = nil
            do {
                try recorder.start()
                startMetering()
            } catch {
                // Nothing to do here; processing will fail with `noAudio` and offer Retry / Skip.
                lastError = error.localizedDescription
            }
        case .processingSide1, .processingSide2:
            runPipeline(for: newState)
        case .showingTranscriptSide1, .showingTranscriptSide2:
            transcriptSecondsRemaining = max(1, Int(newState.autoAdvanceDelay?.seconds ?? 5))
            if let line = pendingLine {
                record(line)
                pendingLine = nil
            } else {
                // Debug skip before the round trip returned.
                currentLine = nil
            }
        case .failedSide1, .failedSide2:
            currentLine = nil
        case .ending:
            // TODO(summary): kick off the summary request over `history` here.
            currentLine = nil
        case .paused:
            // Whatever was being recorded when Pause was tapped is not sent anywhere. `currentLine`
            // stays so a frozen transcript card keeps its text.
            lastAudio = nil
        }
    }

    /// Send the last recording through the service. On success the line waits in `pendingLine` and the
    /// state advances (if `autoAdvances`); on any error the turn fails and the side gets Retry / Skip.
    private func runPipeline(for processingState: ConversationState) {
        guard let side = processingState.activeSide else { return }
        let audio = lastAudio
        lastAudio = nil
        lastError = nil
        pipelineTask = Task { [weak self] in
            guard let self else { return }
            do {
                // The meter often stays quiet while the file has speech (the phone is on the table,
                // or the simulator's microphone reads low). Dropping those clips meant a clear
                // sentence never reached transcription. Empty speech-to-text still ends the turn.
                let turn = try await service.translate(audio, spokenBy: side)
                guard !Task.isCancelled, state == processingState else { return }
                guard !turn.transcript.isEmpty else { throw TranslationError.noSpeech }
                pendingLine = TranscriptLine(turn: turn, speaker: side)
                if autoAdvances { advance() }
            } catch {
                guard !Task.isCancelled, state == processingState else { return }
                lastError = error.localizedDescription
                failCurrentTurn(Self.failure(for: error))
            }
        }
    }

    private static func failure(for error: Error) -> TurnFailure {
        switch error as? TranslationError {
        case .noSpeech, .noAudio: return .noSpeech
        default: return .service
        }
    }

    /// Publish the recorder's level ~20× a second while recording, for the live meter.
    private func startMetering() {
        meterTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled, state.isRecording {
                inputLevel = recorder.level
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    /// Show `line` large and add it to the history.
    private func record(_ line: TranscriptLine) {
        currentLine = line
        history.append(line)
    }

    private func playCue(entering newState: ConversationState) {
        switch newState {
        case .recordingSide1: sounds.play(.pong)
        case .ending: sounds.play(.shuffle, fadeIn: 0.15)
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
            if enteredState.isShowingTranscript {
                // One click per second while the translated line is up; the tile reads the same
                // clock through `phaseTimer`. `moreTime()` can add seconds between clicks.
                if transcriptSecondsRemaining < 1 {
                    transcriptSecondsRemaining = max(1, Int(delay.seconds))
                }
                sounds.play(.tick)
                while transcriptSecondsRemaining > 0 {
                    try await sleep(.seconds(1))
                    guard !Task.isCancelled, state == enteredState else { return }
                    transcriptSecondsRemaining -= 1
                    if transcriptSecondsRemaining > 0 {
                        sounds.play(.tick)
                    }
                }
            } else {
                try await sleep(delay)
            }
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
    /// A frozen view model parked in `state`, for previews, with a scripted line on the transcript screens.
    static func preview(_ state: ConversationState, countdown: Int? = nil) -> ConversationViewModel {
        let model = ConversationViewModel(
            sounds: SoundPlayer(bundle: .main),
            recorder: NoopRecorder(),
            initialState: state,
            autoAdvances: false
        )
        model.stateTask?.cancel()
        model.pipelineTask?.cancel()
        model.countdown = countdown
        switch state {
        case .showingTranscriptSide1: model.record(MockExchange.sample[0].side1)
        case .showingTranscriptSide2: model.record(MockExchange.sample[0].side2)
        case .paused: model.pausedFrom = .recordingSide1
        default: break
        }
        return model
    }
}
#endif
