import SwiftUI

/// One of the two faces of the phone. Purely presentational: it renders a `FacePhase` and never
/// decides what comes next. The parent handles rotation so side 2 reads upright from across the table.
///
/// Every button that belongs to a face (Done, Retry, Skip, End Convo) is rendered here, anchored to the
/// face's bottom edge, so it rotates with the face and never jumps between phases. The parent supplies
/// the intents; a `nil` closure hides that button. GO and Pause / Play live on the seam (`SeamButton`).
///
/// Only the current utterance is ever shown; there is no history list.
struct FaceView: View {
    let side: Side
    let phase: FacePhase
    /// Whether this side currently "holds the turn". Drives the matched-geometry turn token.
    var isActive: Bool = false
    var countdown: Int? = nil
    /// The line shown large during the transcript phase.
    var line: TranscriptLine? = nil
    /// What to say in the error phase.
    var failure: TurnFailure = .noSpeech
    /// Live microphone level, 0…1, for the meter under the mic while recording.
    var inputLevel: Double = 0
    /// Safe-area room this face must leave on its outer and long edges.
    var inset: FaceInsets.Edge = .zero
    var onDone: (() -> Void)? = nil
    var onRetry: (() -> Void)? = nil
    var onSkip: (() -> Void)? = nil
    /// Side 1 only: dismiss the translated line early.
    var onSkipTranscript: (() -> Void)? = nil
    /// Side 1 only: end the conversation while it is paused.
    var onEndConversation: (() -> Void)? = nil
    let namespace: Namespace.ID

    private var copy: FaceCopy { FaceCopy.forSide(side) }
    private var colors: FaceColors { FaceColors.forSide(side) }

    /// Height reserved for the bottom action bar so content doesn't shift when buttons come and go.
    private let actionBarHeight: CGFloat = 64
    /// Room kept clear around the seam so content never sits under the seam button or the start tiles.
    private let seamClearance: CGFloat = 72

    var body: some View {
        ZStack {
            colors.background

            VStack(spacing: 0) {
                Spacer(minLength: seamClearance)
                content
                    .padding(.horizontal, Theme.facePadding + inset.horizontal)
                    .transition(.flip)
                    .id(phase)
                Spacer(minLength: 0)
                actionBar
                    .frame(height: actionBarHeight)
                    .padding(.horizontal, Theme.facePadding * 0.6 + inset.horizontal)
                    .padding(.bottom, Theme.facePadding * 0.5 + inset.outer)
            }

            if isActive {
                turnToken
                    .matchedGeometryEffect(id: "turnToken", in: namespace)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.top, Theme.facePadding * 0.6)
                    .padding(.trailing, Theme.facePadding * 0.6 + inset.horizontal)
            }
        }
        .foregroundStyle(colors.foreground)
        .animation(.easeInOut(duration: 0.28), value: phase)
        .animation(.easeInOut(duration: 0.28), value: isActive)
        .clipped()
    }

    // MARK: Phase content

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .idle:
            Text(copy.hello)
                .font(Theme.display(88))
                .tracking(-1)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
        case .greeting:
            VStack(spacing: 18) {
                countdownDigit(countdown)
                copyBlock(copy.greeting, secondary: copy.greetingSecondary)
            }
        case .countdown:
            VStack(spacing: 18) {
                countdownDigit(countdown)
                copyBlock(copy.ready, secondary: copy.readySecondary)
            }
        case .recording:
            VStack(spacing: 24) {
                VStack(spacing: 8) {
                    headline(copy.speakNow, secondary: copy.speakNowSecondary, size: 36)
                    if onDone != nil {
                        Text(copy.doneHint)
                            .font(Theme.body(secondarySize))
                            .multilineTextAlignment(.center)
                            .opacity(0.6)
                    }
                }
                micIndicator
            }
        case .listening:
            VStack(spacing: 14) {
                Image(systemName: "ear")
                    .font(.system(size: 36, weight: .semibold))
                    .symbolEffect(.pulse, isActive: true)
                headline(copy.listening, secondary: copy.listeningSecondary, size: 36)
            }
        case .translating:
            VStack(spacing: 14) {
                Image(systemName: "ellipsis.bubble.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .symbolEffect(.variableColor.iterative, isActive: true)
                headline(copy.translating, secondary: nil, size: 36)
            }
        case .wait:
            waitPulse
        case .transcript:
            transcriptCard
        case .error:
            VStack(spacing: 18) {
                Image(systemName: failure == .service ? "wifi.exclamationmark" : "exclamationmark.bubble")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(colors.accent)
                switch failure {
                case .noSpeech:
                    headline(copy.error, secondary: copy.errorSecondary, size: 36)
                case .service:
                    headline(copy.serviceError, secondary: copy.serviceErrorSecondary, size: 36)
                }
            }
        case .errorOther:
            headline(copy.oneMoment, secondary: nil, size: 36)
                .opacity(0.7)
        case .ending:
            headline(copy.thanks, secondary: copy.thanksSecondary, size: 44)
        case .paused:
            VStack(spacing: 18) {
                Image(systemName: "pause.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(colors.accent)
                headline(copy.paused, secondary: copy.pausedSecondary, size: 36)
            }
        }
    }

    // MARK: Bottom action bar

    /// The turn's call to action spans the face's far edge, nearest that person's hand.
    /// Done is the only primary button; Skip and Retry split the width; Skip (transcript) is quiet.
    @ViewBuilder
    private var actionBar: some View {
        switch phase {
        case .recording:
            if let onDone {
                faceButton(copy.doneButton, prominent: true, action: onDone)
            }
        case .error:
            HStack(spacing: 12) {
                if let onSkip {
                    faceButton(copy.skipButton, prominent: false, action: onSkip)
                }
                if let onRetry {
                    faceButton(copy.retryButton, prominent: true, action: onRetry)
                }
            }
        case .transcript:
            if let onSkipTranscript {
                HStack {
                    Spacer()
                    quietButton(copy.skipButton, action: onSkipTranscript)
                }
            }
        case .paused:
            if let onEndConversation {
                faceButton(copy.endButton, prominent: true, action: onEndConversation)
            }
        default:
            EmptyView()
        }
    }

    /// Primary line with its translation directly beneath, both centred on the same axis.
    private func copyBlock(_ text: String, secondary: String?) -> some View {
        VStack(spacing: 6) {
            Text(text)
                .font(Theme.body(copySize))
                .multilineTextAlignment(.center)
            if let secondary {
                Text(secondary)
                    .font(Theme.body(secondarySize))
                    .multilineTextAlignment(.center)
                    .opacity(0.55)
            }
        }
        .frame(maxWidth: 300)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Pieces

    /// Primary message in this face's language, with an optional small line in the other language.
    private func headline(_ text: String, secondary: String?, size: CGFloat = 30) -> some View {
        VStack(spacing: 8) {
            Text(text)
                .font(Theme.display(size))
                .multilineTextAlignment(.center)
            if let secondary {
                Text(secondary)
                    .font(Theme.body(secondarySize))
                    .multilineTextAlignment(.center)
                    .opacity(0.55)
            }
        }
    }

    /// Side 2 carries no English, so its lines get the room the translation used to take.
    private var copySize: CGFloat { side == .side2 ? 26 : 22 }
    private var secondarySize: CGFloat { side == .side2 ? 18 : 15 }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(Theme.label(15))
            .tracking(3)
            .textCase(.uppercase)
    }

    /// Full-width capsule; two of them in an `HStack` split the width evenly.
    private func faceButton(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.label(18))
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
                .background(Capsule().fill(prominent ? colors.buttonFill : colors.card))
                .foregroundStyle(prominent ? colors.buttonText : colors.foreground)
        }
        .buttonStyle(.plain)
    }

    /// Small, low-emphasis button (Skip on the translated line).
    private func quietButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.label(14))
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(Capsule().stroke(colors.foreground.opacity(0.3), lineWidth: 1))
                .foregroundStyle(colors.foreground.opacity(0.7))
        }
        .buttonStyle(.plain)
    }

    /// Big "3, 2, 1". Each digit fades out exactly where it stood (no slide); the next fades in with a
    /// slight settle. The fixed frame keeps every digit on the same centre.
    private func countdownDigit(_ value: Int?) -> some View {
        ZStack {
            if let value {
                Text(String(value))
                    .font(Theme.display(132))
                    .monospacedDigit()
                    .id(value)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.92)),
                        removal: .opacity
                    ))
            }
        }
        .frame(width: 160, height: 140)
        .animation(.easeOut(duration: 0.25), value: value)
    }

    private var micIndicator: some View {
        VStack(spacing: 12) {
            Image(systemName: "mic.fill")
                .font(.system(size: 56, weight: .bold))
                .foregroundStyle(colors.accent)
                .symbolEffect(.pulse, isActive: true)
            LevelBars(level: inputLevel, color: colors.foreground)
                .frame(height: 28)
        }
        .padding(24)
        .background(card)
    }

    private var waitPulse: some View {
        PhaseAnimator([false, true]) { pulsing in
            headline(copy.wait, secondary: copy.waitSecondary, size: 34)
                .scaleEffect(pulsing ? 1.05 : 1)
                .opacity(pulsing ? 1 : 0.55)
        } animation: { _ in
            .easeInOut(duration: 0.75)
        }
    }

    private var transcriptCard: some View {
        VStack(spacing: 10) {
            label(speakerLabel(for: line))
                .opacity(0.6)
            Text(line?.text(for: side) ?? "")
                .font(Theme.body(28))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(card)
    }

    private func speakerLabel(for line: TranscriptLine?) -> String {
        line?.speaker == side ? copy.you : copy.them
    }

    /// Shared card background; morphs between the mic bubble and the transcript card.
    private var card: some View {
        RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
            .fill(colors.card)
            .matchedGeometryEffect(id: "card-\(side.rawValue)", in: namespace)
    }

    private var turnToken: some View {
        HStack(spacing: 6) {
            Circle().fill(Theme.red).frame(width: 8, height: 8)
            Text(copy.turn).font(Theme.label(11)).tracking(2)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(colors.card))
    }
}

// MARK: - Live input meter

/// Seven bars that follow the microphone level. The middle bars react most, so a steady voice reads
/// as a peak and silence as a flat row of dots. Each change eases over 80 ms: live, not jittery.
private struct LevelBars: View {
    let level: Double
    let color: Color

    private let weights: [Double] = [0.45, 0.7, 0.9, 1, 0.9, 0.7, 0.45]
    private let minHeight: CGFloat = 5
    private let maxHeight: CGFloat = 28

    var body: some View {
        HStack(spacing: 5) {
            ForEach(weights.indices, id: \.self) { index in
                Capsule()
                    .fill(color.opacity(0.85))
                    .frame(width: 4, height: height(at: index))
            }
        }
        .frame(height: maxHeight)
        .animation(.easeOut(duration: 0.08), value: level)
        .accessibilityHidden(true)
    }

    private func height(at index: Int) -> CGFloat {
        let shaped = pow(min(1, max(0, level)), 0.7) * weights[index]
        return minHeight + (maxHeight - minHeight) * CGFloat(shaped)
    }
}

// MARK: - Flip transition (rotation3DEffect)

private struct FlipModifier: ViewModifier {
    var angle: Double

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            .opacity(max(0, 1 - abs(angle) / FlipModifier.edgeOn))
    }

    /// Stop just short of edge-on: at exactly 90° the perspective projection is singular and Core
    /// Animation logs "ignoring singular matrix" for every flip. The content is invisible by then anyway.
    static let edgeOn: Double = 89
}

extension AnyTransition {
    /// Content flips in over the top edge and out over the bottom edge.
    static var flip: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: FlipModifier(angle: -FlipModifier.edgeOn), identity: FlipModifier(angle: 0)),
            removal: .modifier(active: FlipModifier(angle: FlipModifier.edgeOn), identity: FlipModifier(angle: 0))
        )
    }
}

// MARK: - Per-side copy & colors

/// Strings per face, in that face's language. Vocabulary follows iOS system strings
/// (English and Apple's Hong Kong Chinese localization) so the words are ones people already know.
/// Side 2 is standard written Chinese (書面語), Traditional characters, Hong Kong usage, and carries
/// no English: the person across the table does not need it.
/// TODO(localization): move to a string catalog once there is more than one language pair.
private struct FaceCopy {
    let hello: String
    let greeting: String
    let greetingSecondary: String?
    let ready: String
    let readySecondary: String?
    let speakNow: String
    let speakNowSecondary: String?
    let doneButton: String
    let doneHint: String
    let listening: String
    let listeningSecondary: String?
    let translating: String
    let wait: String
    let waitSecondary: String?
    let oneMoment: String
    let error: String
    let errorSecondary: String?
    let serviceError: String
    let serviceErrorSecondary: String?
    let retryButton: String
    let skipButton: String
    let you: String
    let them: String
    let turn: String
    let thanks: String
    let thanksSecondary: String?
    let paused: String
    let pausedSecondary: String?
    let endButton: String

    static func forSide(_ side: Side) -> FaceCopy {
        switch side {
        case .side1:
            return FaceCopy(
                hello: "Hello!",
                greeting: "You will be speaking first",
                greetingSecondary: nil,
                ready: "Ready",
                readySecondary: nil,
                speakNow: "Speak now",
                speakNowSecondary: nil,
                doneButton: "Done",
                doneHint: "Tap Done when you've finished.",
                listening: "Listening…",
                listeningSecondary: "They're speaking",
                translating: "Translating…",
                wait: "Translating…",
                waitSecondary: "One moment",
                oneMoment: "One moment…",
                error: "Couldn't hear that",
                errorSecondary: nil,
                serviceError: "Couldn't translate that",
                serviceErrorSecondary: "Check the connection and try again",
                retryButton: "Retry",
                skipButton: "Skip",
                you: "You",
                them: "Them",
                turn: "Turn",
                thanks: "Thank you",
                thanksSecondary: nil,
                paused: "Paused",
                pausedSecondary: "Tap play to continue",
                endButton: "End Convo"
            )
        case .side2:
            return FaceCopy(
                hello: "你好!",
                greeting: "請稍候，稍後輪到你",
                greetingSecondary: nil,
                ready: "準備",
                readySecondary: nil,
                speakNow: "請說話",
                speakNowSecondary: nil,
                doneButton: "完成",
                doneHint: "說完請按「完成」",
                listening: "對方正在說話…",
                listeningSecondary: nil,
                translating: "正在翻譯…",
                wait: "正在翻譯…",
                waitSecondary: "請稍候",
                oneMoment: "請稍候…",
                error: "聽不清楚",
                errorSecondary: nil,
                serviceError: "未能翻譯",
                serviceErrorSecondary: "請檢查網絡連線後重試",
                retryButton: "重試",
                skipButton: "略過",
                you: "你",
                them: "對方",
                turn: "輪到你",
                thanks: "謝謝",
                thanksSecondary: nil,
                paused: "已暫停",
                pausedSecondary: "請稍候",
                endButton: "結束對話"
            )
        }
    }
}

/// Red only ever sits on cream: on the green face it has too little contrast, so side 2's
/// icons and buttons use cream instead.
private struct FaceColors {
    let background: Color
    let foreground: Color
    /// Icon emphasis (mic, alert).
    let accent: Color
    let card: Color
    let buttonFill: Color
    let buttonText: Color

    static func forSide(_ side: Side) -> FaceColors {
        switch side {
        case .side1:
            return FaceColors(
                background: Theme.cream,
                foreground: Theme.ink,
                accent: Theme.red,
                card: Theme.green.opacity(0.08),
                buttonFill: Theme.green,
                buttonText: Theme.cream
            )
        case .side2:
            return FaceColors(
                background: Theme.green,
                foreground: Theme.onGreen,
                accent: Theme.onGreen,
                card: Theme.cream.opacity(0.12),
                buttonFill: Theme.cream,
                buttonText: Theme.green
            )
        }
    }
}

// MARK: - Previews

private struct FacePreview: View {
    let side: Side
    let phase: FacePhase
    var isActive = false
    var countdown: Int? = nil
    @Namespace private var namespace

    var body: some View {
        FaceView(
            side: side,
            phase: phase,
            isActive: isActive,
            countdown: countdown,
            line: MockExchange.sample[0].side1,
            onDone: {},
            onRetry: {},
            onSkip: {},
            onSkipTranscript: side == .side1 ? {} : nil,
            onEndConversation: side == .side1 ? {} : nil,
            namespace: namespace
        )
        .frame(height: 340)
    }
}

#Preview("Side 1 phases") {
    ScrollView {
        VStack(spacing: 1) {
            FacePreview(side: .side1, phase: .idle)
            FacePreview(side: .side1, phase: .greeting, countdown: 3)
            FacePreview(side: .side1, phase: .recording, isActive: true)
            FacePreview(side: .side1, phase: .translating, isActive: true)
            FacePreview(side: .side1, phase: .transcript, isActive: true)
            FacePreview(side: .side1, phase: .listening)
            FacePreview(side: .side1, phase: .wait)
            FacePreview(side: .side1, phase: .error, isActive: true)
            FacePreview(side: .side1, phase: .ending)
            FacePreview(side: .side1, phase: .paused)
        }
    }
}

#Preview("Side 2 phases") {
    ScrollView {
        VStack(spacing: 1) {
            FacePreview(side: .side2, phase: .idle)
            FacePreview(side: .side2, phase: .greeting, countdown: 2)
            FacePreview(side: .side2, phase: .listening)
            FacePreview(side: .side2, phase: .wait)
            FacePreview(side: .side2, phase: .countdown, isActive: true, countdown: 1)
            FacePreview(side: .side2, phase: .recording, isActive: true)
            FacePreview(side: .side2, phase: .transcript, isActive: true)
            FacePreview(side: .side2, phase: .error, isActive: true)
            FacePreview(side: .side2, phase: .errorOther)
            FacePreview(side: .side2, phase: .ending)
            FacePreview(side: .side2, phase: .paused)
        }
    }
}
