import SwiftUI

/// One of the two faces of the phone. Purely presentational: it renders a `FacePhase` and never
/// decides what comes next. The parent handles rotation so side 2 reads upright from across the table.
///
/// Every button that belongs to a face (Start, End, Done, Retry, Skip) is rendered here, anchored to
/// the face's bottom edge, so it rotates with the face and never jumps between phases. The parent
/// supplies the intents; a `nil` closure hides that button.
struct FaceView: View {
    let side: Side
    let phase: FacePhase
    /// Whether this side currently "holds the turn". Drives the matched-geometry turn token.
    var isActive: Bool = false
    var countdown: Int? = nil
    /// The line shown large during the transcript phase.
    var line: TranscriptLine? = nil
    /// The previous line, kept in a strip at the top while the next turn happens.
    var pinnedLine: TranscriptLine? = nil
    var onStart: (() -> Void)? = nil
    var onEnd: (() -> Void)? = nil
    var onDone: (() -> Void)? = nil
    var onRetry: (() -> Void)? = nil
    var onSkip: (() -> Void)? = nil
    let namespace: Namespace.ID

    private var copy: FaceCopy { FaceCopy.forSide(side) }
    private var colors: FaceColors { FaceColors.forSide(side) }

    /// Height reserved for the bottom action bar so content doesn't shift when buttons come and go.
    private let actionBarHeight: CGFloat = 64

    var body: some View {
        ZStack {
            colors.background

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                content
                    .padding(.horizontal, Theme.facePadding)
                    .transition(.flip)
                    .id(phase)
                Spacer(minLength: 0)
                actionBar
                    .frame(height: actionBarHeight)
                    .padding(.horizontal, Theme.facePadding * 0.6)
                    .padding(.bottom, Theme.facePadding * 0.5)
            }

            if let pinnedLine, phase.showsPinnedLine {
                pinnedStrip(pinnedLine)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, Theme.facePadding)
                    .padding(.horizontal, Theme.facePadding * 0.6)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if isActive {
                turnToken
                    .matchedGeometryEffect(id: "turnToken", in: namespace)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(Theme.facePadding * 0.6)
            }
        }
        .foregroundStyle(colors.foreground)
        .animation(.spring(duration: 0.45, bounce: 0.15), value: phase)
        .animation(.spring(duration: 0.6, bounce: 0.2), value: isActive)
        .animation(.easeOut(duration: 0.3), value: pinnedLine)
        .clipped()
    }

    // MARK: Phase content

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .idle:
            idleContent
        case .greeting:
            stacked(title: copy.greeting, subtitle: copy.greetingSecondary) {
                countdownDigit(countdown)
            }
        case .countdown:
            stacked(title: copy.ready, subtitle: copy.readySecondary) {
                countdownDigit(countdown)
            }
        case .recording:
            VStack(spacing: 18) {
                headline(copy.speakNow, secondary: copy.speakNowSecondary, size: 36)
                micIndicator
                if onDone != nil {
                    Text(copy.doneHint).font(Theme.body(15)).opacity(0.6)
                }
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
                Image(systemName: "exclamationmark.bubble")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(colors.accent)
                headline(copy.error, secondary: copy.errorSecondary, size: 36)
            }
        case .errorOther:
            headline(copy.oneMoment, secondary: nil, size: 36)
                .opacity(0.7)
        case .ending:
            headline(copy.thanks, secondary: copy.thanksSecondary, size: 44)
        }
    }

    // MARK: Bottom action bar

    /// Side 1: End sits bottom-left, the turn's call to action bottom-right (same spot as Start).
    /// Side 2: the call to action spans the far edge so a stranger can't miss it.
    @ViewBuilder
    private var actionBar: some View {
        switch side {
        case .side1:
            HStack(spacing: 12) {
                if let onEnd, phase != .idle, phase != .ending {
                    quietButton(copy.endButton, action: onEnd)
                }
                Spacer()
                primaryActions(fullWidth: false)
            }
        case .side2:
            primaryActions(fullWidth: true)
        }
    }

    @ViewBuilder
    private func primaryActions(fullWidth: Bool) -> some View {
        switch phase {
        case .idle:
            if let onStart {
                faceButton(copy.startButton, prominent: true, fullWidth: fullWidth, action: onStart)
            }
        case .recording:
            if let onDone {
                faceButton(copy.doneButton, prominent: true, fullWidth: fullWidth, action: onDone)
            }
        case .error:
            HStack(spacing: 12) {
                if let onSkip {
                    faceButton(copy.skipButton, prominent: false, fullWidth: fullWidth, action: onSkip)
                }
                if let onRetry {
                    faceButton(copy.retryButton, prominent: true, fullWidth: fullWidth, action: onRetry)
                }
            }
        default:
            EmptyView()
        }
    }

    private var idleContent: some View {
        VStack(spacing: 12) {
            Text("yx")
                .font(Theme.display(72))
                .tracking(-2)
            if let prompt = copy.idlePrompt {
                label(prompt).opacity(0.6)
            }
        }
    }

    private func stacked<Hero: View>(
        title: String,
        subtitle: String?,
        @ViewBuilder hero: () -> Hero
    ) -> some View {
        VStack(spacing: 18) {
            label(title)
            hero()
            if let subtitle {
                Text(subtitle).font(Theme.body(20)).opacity(0.75)
            }
        }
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
                    .font(Theme.body(15))
                    .opacity(0.55)
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(Theme.label(15))
            .tracking(3)
            .textCase(.uppercase)
    }

    private func faceButton(
        _ title: String,
        prominent: Bool,
        fullWidth: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.label(18))
                .padding(.horizontal, 36)
                .padding(.vertical, 16)
                .frame(minWidth: 140)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .background(Capsule().fill(prominent ? colors.buttonFill : colors.card))
                .foregroundStyle(prominent ? colors.buttonText : colors.foreground)
        }
        .buttonStyle(.plain)
    }

    /// Small, low-emphasis button (End).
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

    /// Big "3, 2, 1". Each new value pops via `PhaseAnimator`.
    @ViewBuilder
    private func countdownDigit(_ value: Int?) -> some View {
        PhaseAnimator(DigitPop.allCases, trigger: value) { pop in
            Text(value.map { String($0) } ?? "")
                .font(Theme.display(132))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .scaleEffect(pop.scale)
                .frame(height: 140)
        } animation: { pop in
            pop.animation
        }
    }

    private var micIndicator: some View {
        VStack(spacing: 12) {
            Image(systemName: "mic.fill")
                .font(.system(size: 56, weight: .bold))
                .foregroundStyle(colors.accent)
                .symbolEffect(.pulse, isActive: true)
            Image(systemName: "waveform")
                .font(.system(size: 24, weight: .semibold))
                .symbolEffect(.variableColor.iterative.reversing, isActive: true)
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

    /// Previous line, small, at the top of the face.
    private func pinnedStrip(_ pinned: TranscriptLine) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(speakerLabel(for: pinned))
                .font(Theme.label(11))
                .tracking(2)
                .textCase(.uppercase)
                .opacity(0.55)
            Text(pinned.text(for: side))
                .font(Theme.body(17))
                .lineLimit(2)
                .truncationMode(.tail)
                .opacity(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(colors.card))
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

// MARK: - Countdown pop phases

private enum DigitPop: CaseIterable {
    case rest
    case pop

    var scale: CGFloat {
        switch self {
        case .rest: return 1
        case .pop: return 1.22
        }
    }

    var animation: Animation {
        switch self {
        case .rest: return .spring(duration: 0.4, bounce: 0.35)
        case .pop: return .spring(duration: 0.16)
        }
    }
}

// MARK: - Flip transition (rotation3DEffect)

private struct FlipModifier: ViewModifier {
    var angle: Double

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            .opacity(max(0, 1 - abs(angle) / 90))
    }
}

extension AnyTransition {
    /// Content flips in over the top edge and out over the bottom edge.
    static var flip: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: FlipModifier(angle: -90), identity: FlipModifier(angle: 0)),
            removal: .modifier(active: FlipModifier(angle: 90), identity: FlipModifier(angle: 0))
        )
    }
}

// MARK: - Per-side copy & colors

/// Strings per face, in that face's language. Vocabulary follows iOS system strings
/// (English and Apple's Hong Kong Chinese localization) so the words are ones people already know.
/// Side 2 is standard written Chinese (書面語), Traditional characters, Hong Kong usage.
/// TODO(localization): move to a string catalog once there is more than one language pair.
private struct FaceCopy {
    let idlePrompt: String?
    let greeting: String
    let greetingSecondary: String?
    let ready: String
    let readySecondary: String?
    let speakNow: String
    let speakNowSecondary: String?
    let startButton: String
    let endButton: String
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
    let retryButton: String
    let skipButton: String
    let you: String
    let them: String
    let turn: String
    let thanks: String
    let thanksSecondary: String?

    static func forSide(_ side: Side) -> FaceCopy {
        switch side {
        case .side1:
            return FaceCopy(
                idlePrompt: "Tap Start to begin",
                greeting: "Hello",
                greetingSecondary: "You go first",
                ready: "Ready",
                readySecondary: nil,
                speakNow: "Speak now",
                speakNowSecondary: nil,
                startButton: "Start",
                endButton: "End",
                doneButton: "Done",
                doneHint: "Tap Done when you've finished",
                listening: "Listening…",
                listeningSecondary: "They're speaking",
                translating: "Translating…",
                wait: "Translating…",
                waitSecondary: "One moment",
                oneMoment: "One moment…",
                error: "Couldn't hear that",
                errorSecondary: nil,
                retryButton: "Retry",
                skipButton: "Skip",
                you: "You",
                them: "Them",
                turn: "Turn",
                thanks: "Thank you",
                thanksSecondary: nil
            )
        case .side2:
            return FaceCopy(
                idlePrompt: nil,
                greeting: "你好",
                greetingSecondary: "Hello",
                ready: "準備",
                readySecondary: "Ready",
                speakNow: "請說話",
                speakNowSecondary: "Speak now",
                startButton: "開始",
                endButton: "結束",
                doneButton: "完成",
                doneHint: "說完請按「完成」",
                listening: "對方正在說話…",
                listeningSecondary: "They're speaking",
                translating: "正在翻譯…",
                wait: "正在翻譯…",
                waitSecondary: "請稍候",
                oneMoment: "請稍候…",
                error: "聽不清楚",
                errorSecondary: "Couldn't hear that",
                retryButton: "重試",
                skipButton: "略過",
                you: "你",
                them: "對方",
                turn: "輪到你",
                thanks: "謝謝",
                thanksSecondary: "Thank you"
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
    var pinned = false
    @Namespace private var namespace

    var body: some View {
        FaceView(
            side: side,
            phase: phase,
            isActive: isActive,
            countdown: countdown,
            line: MockExchange.sample[0].side1,
            pinnedLine: pinned ? MockExchange.sample[0].side2 : nil,
            onStart: side == .side1 ? {} : nil,
            onEnd: side == .side1 ? {} : nil,
            onDone: {},
            onRetry: {},
            onSkip: {},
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
            FacePreview(side: .side1, phase: .translating, isActive: true, pinned: true)
            FacePreview(side: .side1, phase: .transcript, isActive: true)
            FacePreview(side: .side1, phase: .listening, pinned: true)
            FacePreview(side: .side1, phase: .wait, pinned: true)
            FacePreview(side: .side1, phase: .error, isActive: true, pinned: true)
            FacePreview(side: .side1, phase: .ending)
        }
    }
}

#Preview("Side 2 phases") {
    ScrollView {
        VStack(spacing: 1) {
            FacePreview(side: .side2, phase: .idle)
            FacePreview(side: .side2, phase: .greeting, countdown: 2)
            FacePreview(side: .side2, phase: .listening)
            FacePreview(side: .side2, phase: .wait, pinned: true)
            FacePreview(side: .side2, phase: .countdown, isActive: true, countdown: 1, pinned: true)
            FacePreview(side: .side2, phase: .recording, isActive: true, pinned: true)
            FacePreview(side: .side2, phase: .transcript, isActive: true)
            FacePreview(side: .side2, phase: .error, isActive: true, pinned: true)
            FacePreview(side: .side2, phase: .errorOther)
            FacePreview(side: .side2, phase: .ending)
        }
    }
}
