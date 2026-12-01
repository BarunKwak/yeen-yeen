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
    /// This side is being recorded.
    case recording
    /// The other side is being recorded; show a quiet listening hint.
    case listening
    /// This side spoke and is waiting for the translation.
    case translating
    /// The other side spoke; big "WAIT ONE MOMENT" pulse.
    case wait
    /// Show the current transcript line.
    case transcript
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

/// The explicit conversation state machine. All transitions live in `next(hasMoreExchanges:)`.
enum ConversationState: String, CaseIterable, Identifiable {
    case idle
    case intro
    case recordingSide1
    case translatingSide1
    case showingTranscriptSide1
    case recordingSide2
    case translatingSide2
    case showingTranscriptSide2
    case ending

    var id: String { rawValue }

    // MARK: Transitions

    /// The single source of truth for state transitions.
    /// - Parameter hasMoreExchanges: whether another round of side 1 → side 2 should run before ending.
    func next(hasMoreExchanges: Bool) -> ConversationState {
        switch self {
        case .idle: return .intro
        case .intro: return .recordingSide1
        case .recordingSide1: return .translatingSide1
        case .translatingSide1: return .showingTranscriptSide1
        case .showingTranscriptSide1: return .recordingSide2
        case .recordingSide2: return .translatingSide2
        case .translatingSide2: return .showingTranscriptSide2
        case .showingTranscriptSide2: return hasMoreExchanges ? .recordingSide1 : .ending
        case .ending: return .idle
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
    /// For v0 these are fixed mock durations.
    /// TODO(speech): `recordingSide1` / `recordingSide2` should end on end-of-speech detection instead of a timer.
    /// TODO(translation): `translatingSide1` / `translatingSide2` should end when the translation request returns.
    var autoAdvanceDelay: Duration? {
        switch self {
        case .idle: return nil
        case .intro: return .milliseconds(600)
        case .recordingSide1, .recordingSide2: return .seconds(3)
        case .translatingSide1, .translatingSide2: return .milliseconds(1500)
        case .showingTranscriptSide1, .showingTranscriptSide2: return .seconds(3)
        case .ending: return .milliseconds(3500)
        }
    }

    // MARK: Derived facts

    /// The side whose turn it is, if any.
    var activeSide: Side? {
        switch self {
        case .recordingSide1, .translatingSide1, .showingTranscriptSide1: return .side1
        case .recordingSide2, .translatingSide2, .showingTranscriptSide2: return .side2
        case .idle, .intro, .ending: return nil
        }
    }

    var isRecording: Bool {
        self == .recordingSide1 || self == .recordingSide2
    }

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
        case .translatingSide1:
            return side == .side1 ? .translating : .wait
        case .showingTranscriptSide1:
            return .transcript
        case .recordingSide2:
            if side == .side2 {
                return isCountingDown ? .countdown : .recording
            }
            return .wait
        case .translatingSide2:
            return side == .side2 ? .translating : .wait
        case .showingTranscriptSide2:
            return .transcript
        case .ending:
            return .ending
        }
    }

    /// Short label for the debug controls.
    var debugLabel: String {
        switch self {
        case .idle: return "idle"
        case .intro: return "intro"
        case .recordingSide1: return "rec S1"
        case .translatingSide1: return "xlat S1"
        case .showingTranscriptSide1: return "show S1"
        case .recordingSide2: return "rec S2"
        case .translatingSide2: return "xlat S2"
        case .showingTranscriptSide2: return "show S2"
        case .ending: return "ending"
        }
    }
}
