import Foundation

/// The two faces of the phone.
/// - `side1`: the user. Reads English, controls the conversation, always upright for the user.
/// - `side2`: the other person. Rotated 180° so it reads correctly from across the table.
enum Side: String, CaseIterable, Identifiable {
    case side1
    case side2

    var id: String { rawValue }

    var opposite: Side {
        switch self {
        case .side1: return .side2
        case .side2: return .side1
        }
    }
}

/// What a single face is showing right now. Derived from `ConversationState`; the views only render this.
enum FacePhase: Hashable {
    /// Nothing is happening. Side 1 shows the start prompt.
    case idle
    /// Intro greeting with the 3-2-1 countdown.
    case greeting
    /// "READY 3, 2, 1" before this side records.
    case countdown
    /// This side is being recorded; shows the DONE button.
    case recording
    /// The other side is being recorded.
    case listening
    /// This side spoke and is waiting for its message to be processed.
    case translating
    /// The other side spoke; their message is being processed. Pulsing "one moment".
    case wait
    /// Show the current transcript line.
    case transcript
    /// This side's message couldn't be processed; shows RETRY / SKIP.
    case error
    /// The other side's message failed; quiet "one moment".
    case errorOther
    /// Conversation is wrapping up.
    case ending
}

/// One utterance in the conversation, in both languages.
struct TranscriptLine: Identifiable, Equatable {
    let id: UUID
    /// Who spoke.
    let speaker: Side
    /// What side 1 reads.
    let english: String
    /// What side 2 reads.
    let other: String

    init(id: UUID = UUID(), speaker: Side, english: String, other: String) {
        self.id = id
        self.speaker = speaker
        self.english = english
        self.other = other
    }

    func text(for side: Side) -> String {
        switch side {
        case .side1: return english
        case .side2: return other
        }
    }
}

/// The explicit conversation state machine. All transitions live in `next`, `retry` and `end`.
///
/// The loop runs until side 1 pauses it and taps END CONVO. Recording states end when that side taps
/// DONE (or hits the time cap); processing states end when the transcription + translation round trip
/// returns. `paused` freezes any running state; `resumeTarget` says where Play picks up.
enum ConversationState: String, CaseIterable, Identifiable {
    case idle
    case intro
    case recordingSide1
    case processingSide1
    case showingTranscriptSide1
    case recordingSide2
    case processingSide2
    case showingTranscriptSide2
    /// Side 1's message couldn't be transcribed or translated.
    case failedSide1
    /// Side 2's message couldn't be transcribed or translated.
    case failedSide2
    case ending
    /// Frozen by the Pause tile. Nothing runs; the faces keep showing the state that was paused under a
    /// glass layer. Play re-enters `resumeTarget`, End Conversation goes to `ending`.
    case paused

    var id: String { rawValue }

    // MARK: Transitions

    /// The normal forward transition. For a failed state this is the SKIP path: the turn passes to the other side.
    var next: ConversationState {
        switch self {
        case .idle: return .intro
        case .intro: return .recordingSide1
        case .recordingSide1: return .processingSide1
        case .processingSide1: return .showingTranscriptSide1
        case .showingTranscriptSide1: return .recordingSide2
        case .recordingSide2: return .processingSide2
        case .processingSide2: return .showingTranscriptSide2
        case .showingTranscriptSide2: return .recordingSide1
        case .failedSide1: return .recordingSide2
        case .failedSide2: return .recordingSide1
        case .ending: return .idle
        // Fallback only; `ConversationViewModel.resume()` uses the state that was paused.
        case .paused: return .recordingSide1
        }
    }

    /// Where Play picks up after pausing in this state. A turn that was interrupted (countdown,
    /// recording, processing, failed) restarts from its recording step; a translated line that was
    /// already up is in the history, so the conversation moves on to the next speaker.
    var resumeTarget: ConversationState? {
        switch self {
        case .idle, .ending, .paused: return nil
        case .intro, .recordingSide1, .processingSide1, .failedSide1: return .recordingSide1
        case .recordingSide2, .processingSide2, .failedSide2: return .recordingSide2
        case .showingTranscriptSide1, .showingTranscriptSide2: return next
        }
    }

    /// The RETRY path from a failed state: record the same side again. `nil` elsewhere.
    var retry: ConversationState? {
        switch self {
        case .failedSide1: return .recordingSide1
        case .failedSide2: return .recordingSide2
        default: return nil
        }
    }

    /// The failure transition from a processing state. `nil` elsewhere.
    var failed: ConversationState? {
        switch self {
        case .processingSide1: return .failedSide1
        case .processingSide2: return .failedSide2
        default: return nil
        }
    }

    // MARK: Timing

    /// Number of "3, 2, 1" ticks to run when entering this state, before `autoAdvanceDelay` starts.
    var countdownSeconds: Int {
        switch self {
        case .intro, .recordingSide2: return 3
        default: return 0
        }
    }

    /// How long the state lasts (after any countdown) before advancing on its own.
    /// `nil` means the state waits for user input.
    ///
    /// TODO(speech): recording normally ends on DONE; the 60 s value is only a safety cap. Consider
    /// silence detection so side 2 rarely has to find the button.
    /// Processing has no delay: it ends when the pipeline round trip returns (or fails).
    /// The intro is its countdown and nothing else: no hold after "1", or both faces would sit on a
    /// bare copy line that reads as a hang.
    var autoAdvanceDelay: Duration? {
        switch self {
        case .idle: return nil
        case .intro: return .zero
        case .recordingSide1, .recordingSide2: return .seconds(60)
        case .processingSide1, .processingSide2: return nil
        case .showingTranscriptSide1, .showingTranscriptSide2: return .seconds(5)
        case .failedSide1, .failedSide2: return nil
        case .ending: return .seconds(10)
        case .paused: return nil
        }
    }

    // MARK: Derived facts

    /// The side whose turn it is, if any.
    var activeSide: Side? {
        switch self {
        case .recordingSide1, .processingSide1, .showingTranscriptSide1, .failedSide1: return .side1
        case .recordingSide2, .processingSide2, .showingTranscriptSide2, .failedSide2: return .side2
        case .idle, .intro, .ending, .paused: return nil
        }
    }

    var isRecording: Bool {
        self == .recordingSide1 || self == .recordingSide2
    }

    var isProcessing: Bool {
        self == .processingSide1 || self == .processingSide2
    }

    var isShowingTranscript: Bool {
        self == .showingTranscriptSide1 || self == .showingTranscriptSide2
    }

    var isFailed: Bool {
        self == .failedSide1 || self == .failedSide2
    }

    var isPaused: Bool {
        self == .paused
    }

    /// A conversation exists (paused counts: it can still be ended).
    var isConversationRunning: Bool {
        self != .idle && self != .ending
    }

    /// What each face should render in this state.
    /// - Parameter isCountingDown: whether the entry countdown for this state is still running.
    func phase(for side: Side, isCountingDown: Bool) -> FacePhase {
        switch self {
        case .idle:
            return .idle
        case .intro:
            return .greeting
        case .recordingSide1:
            return side == .side1 ? .recording : .listening
        case .processingSide1:
            return side == .side1 ? .translating : .wait
        case .showingTranscriptSide1, .showingTranscriptSide2:
            return .transcript
        case .recordingSide2:
            if side == .side2 {
                return isCountingDown ? .countdown : .recording
            }
            return .listening
        case .processingSide2:
            return side == .side2 ? .translating : .wait
        case .failedSide1:
            return side == .side1 ? .error : .errorOther
        case .failedSide2:
            return side == .side2 ? .error : .errorOther
        case .ending:
            return .ending
        case .paused:
            // Paused faces freeze on whatever they showed; `ConversationViewModel.phase(for:)` renders
            // the paused-from state instead. This value is never shown.
            return .idle
        }
    }

    /// Short label for the debug controls.
    var debugLabel: String {
        switch self {
        case .idle: return "idle"
        case .intro: return "intro"
        case .recordingSide1: return "rec S1"
        case .processingSide1: return "proc S1"
        case .showingTranscriptSide1: return "show S1"
        case .recordingSide2: return "rec S2"
        case .processingSide2: return "proc S2"
        case .showingTranscriptSide2: return "show S2"
        case .failedSide1: return "fail S1"
        case .failedSide2: return "fail S2"
        case .ending: return "ending"
        case .paused: return "paused"
        }
    }
}
