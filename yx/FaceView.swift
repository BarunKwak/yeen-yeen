import SwiftUI

/// One of the two faces of the phone. Purely presentational: it renders a `FacePhase` and never
/// decides what comes next. The parent handles rotation so side 2 reads upright from across the table.
///
/// Every button that belongs to a face (Done, Retry, Skip, More time) is rendered here, anchored to the face's
/// bottom edge, so it rotates with the face and never jumps between phases. The parent supplies the
/// intents; a `nil` closure hides that button. GO, Pause / Play and End Conversation live on the seam.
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
    /// Side 1 only: keep the translated line up longer.
    var onMoreTime: (() -> Void)? = nil
    let namespace: Namespace.ID

    @State private var transcriptLabelHeight: CGFloat = 0
    /// Wrapped height of the current line at each size on the ladder (and the smallest), as measured.
    @State private var transcriptHeights: [CGFloat: CGFloat] = [:]

    private var copy: FaceCopy { FaceCopy.forSide(side) }
    private var colors: FaceColors { FaceColors.forSide(side) }

    /// Height of the bottom action bar. Only reserved while a button is actually there: the content
    /// top is fixed, so nothing shifts when the bar comes and goes, and a face without a button
    /// (side 2 under a translated line) can use that room for the card.
    private let actionBarHeight: CGFloat = 58
    /// Content keeps at least this much clear of the action bar.
    private let contentGutter: CGFloat = 20
    /// Where the content starts on every running phase, measured from the hairline: 50 pt of seam
    /// tile plus 50 pt of air. Fixed, so headlines, cards and digits all begin on the same line on
    /// both faces instead of settling wherever centring puts them.
    private let contentTop: CGFloat = 100
    /// Idle and ending have no seam tile to line up with (the GO tile is taller) and no buttons, so
    /// their single headline is centred in the whole face instead: each face is exactly half the
    /// screen, so Hello! and 你好! mirror each other across the hairline, whatever the insets.
    private var anchorsContentToTop: Bool { phase != .idle && phase != .ending }
    /// Each face is exactly half the screen, so recording (the tallest phase) is budgeted to fit under
    /// the island inset: top 100 + headline ~50 + 16 + mic card ~114 + gutter 20 + bar 58 + 12 + 59 ≈ 429.

    var body: some View {
        ZStack {
            colors.background

            VStack(spacing: 0) {
                if anchorsContentToTop {
                    Color.clear.frame(height: contentTop)
                    // The reader is greedy, so its height is exactly the room between the content top
                    // and whatever sits below (gutter + button, or just the outer margin). That is the
                    // most a card may grow to, on any phone, in any orientation.
                    GeometryReader { slot in
                        phaseContent(room: slot.size.height)
                            .frame(maxWidth: .infinity, alignment: .top)
                    }
                } else {
                    phaseContent(room: nil)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if hasActionButton {
                    Color.clear.frame(height: contentGutter)
                    actionBar
                        .frame(height: actionBarHeight)
                        .padding(.horizontal, Theme.buttonMargin + inset.horizontal)
                }
            }
            // The outer margin keeps buttons off the island / home indicator; a centred headline has
            // none, and padding it would pull the headline off the face's centre.
            .padding(.bottom, anchorsContentToTop ? Theme.buttonOuterMargin + inset.outer : 0)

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

    private func phaseContent(room: CGFloat?) -> some View {
        content(room: room)
            .padding(.horizontal, Theme.facePadding + inset.horizontal)
            .transition(.flip)
            .id(phase)
    }

    /// `room` is the height available to the content on a top-anchored face (nil when centred).
    @ViewBuilder
    private func content(room: CGFloat?) -> some View {
        switch phase {
        case .idle:
            bigHeadline(copy.hello)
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
            VStack(spacing: 16) {
                headline(copy.speakNow, secondary: copy.speakNowSecondary)
                micIndicator
            }
        case .listening:
            VStack(spacing: 18) {
                Image(systemName: "ear")
                    .font(.system(size: 56, weight: .semibold))
                    .symbolEffect(.pulse, isActive: true)
                headline(copy.listening, secondary: copy.listeningSecondary)
            }
        case .translating:
            VStack(spacing: 14) {
                Image(systemName: "ellipsis.bubble.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .symbolEffect(.variableColor.iterative, isActive: true)
                headline(copy.translating, secondary: nil)
            }
        case .wait:
            waitPulse
        case .transcript:
            transcriptCard(room: room)
        case .error:
            VStack(spacing: 18) {
                Image(systemName: failure == .service ? "wifi.exclamationmark" : "exclamationmark.bubble")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(colors.accent)
                switch failure {
                case .noSpeech:
                    headline(copy.error, secondary: copy.errorSecondary)
                case .service:
                    headline(copy.serviceError, secondary: copy.serviceErrorSecondary)
                }
            }
        case .errorOther:
            headline(copy.oneMoment, secondary: nil)
                .opacity(0.7)
        case .ending:
            // The Bye plates are drawn by `ConversationView` over the tile ripple (`ByeTile`), so
            // they sit above the floor rather than under it; the face itself shows nothing.
            Color.clear
        }
    }

    /// The idle greeting (Hello! / 你好!): the `display` level, one line, shrinking to fit the width if a
    /// longer word needs it. `ByeTile` sets the farewell the same way.
    private func bigHeadline(_ text: String) -> some View {
        Text(text)
            .textStyle(.display)
            .minimumScaleFactor(0.5)
            .lineLimit(1)
    }

    // MARK: Bottom action bar

    /// Whether this phase puts a button in the bar on this face (the parent hides a button by passing
    /// a nil intent, e.g. Skip on side 2 during a translated line).
    private var hasActionButton: Bool {
        switch phase {
        case .recording: return onDone != nil
        case .error: return onSkip != nil || onRetry != nil
        case .transcript: return onSkipTranscript != nil
        default: return false
        }
    }

    /// The turn's call to action spans the face's far edge, nearest that person's hand.
    /// Done and Retry are primary; Skip and More time are secondary. Skip and Retry split the width
    /// on an error, More time and Skip split it under a translated line, and every other button
    /// runs the full width.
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
            HStack(spacing: 12) {
                if let onMoreTime {
                    faceButton(copy.moreTimeButton, prominent: false, action: onMoreTime)
                }
                if let onSkipTranscript {
                    faceButton(copy.skipButton, prominent: false, action: onSkipTranscript)
                }
            }
        default:
            EmptyView()
        }
    }

    /// Primary line with its translation directly beneath, both centred on the same axis.
    private func copyBlock(_ text: String, secondary: String?) -> some View {
        VStack(spacing: 6) {
            Text(text)
                .textStyle(.body, side: side)
                .multilineTextAlignment(.center)
            if let secondary {
                Text(secondary)
                    .textStyle(.body, side: side)
                    .multilineTextAlignment(.center)
                    .opacity(0.55)
            }
        }
        .frame(maxWidth: 300)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Pieces

    /// Primary message at the `headline` level, with an optional dimmed `body` line beneath.
    private func headline(_ text: String, secondary: String?) -> some View {
        VStack(spacing: 8) {
            Text(text)
                .textStyle(.headline)
                .multilineTextAlignment(.center)
            if let secondary {
                Text(secondary)
                    .textStyle(.body, side: side)
                    .multilineTextAlignment(.center)
                    .opacity(0.55)
            }
        }
    }


    private func label(_ text: String) -> some View {
        Text(text)
            .textStyle(.label)
            .textCase(.uppercase)
    }

    /// Full-width button, the `button` level (Nunito Bold 18), 20 pt corners; two of them in an
    /// `HStack` split the width evenly. Primary is the foundation green on cream / cream on green; secondary is the Figma
    /// `Button` sheet's tint (see `FaceColors`). Pressing darkens the fill ~11% and shrinks the button
    /// to 98% (`FaceButtonStyle`), so a held button reads as pushed, not disabled.
    private func faceButton(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .textStyle(.button)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .buttonStyle(FaceButtonStyle(
            fill: prominent ? colors.buttonFill : colors.card,
            pressedFill: prominent ? colors.buttonFillPressed : colors.cardPressed,
            foreground: prominent ? colors.buttonText : colors.foreground
        ))
    }

    /// Big "3, 2, 1". Each digit fades out exactly where it stood (no slide); the next fades in with a
    /// slight settle. The fixed frame keeps every digit on the same centre.
    private func countdownDigit(_ value: Int?) -> some View {
        ZStack {
            if let value {
                Text(String(value))
                    .textStyle(.hero)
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
        // The mic itself stays still and solid; the level bars underneath are the live part.
        VStack(spacing: 10) {
            Image(systemName: "mic.fill")
                .font(.system(size: 42, weight: .bold))
                .foregroundStyle(colors.micIcon)
            LevelBars(level: inputLevel, color: colors.micIcon)
                .frame(height: 24)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(card(fill: colors.micCard))
    }

    private var waitPulse: some View {
        PhaseAnimator([false, true]) { pulsing in
            headline(copy.wait, secondary: copy.waitSecondary)
                .scaleEffect(pulsing ? 1.05 : 1)
                .opacity(pulsing ? 1 : 0.55)
        } animation: { _ in
            .easeInOut(duration: 0.75)
        }
    }

    /// The translated line on a card of one standard size: it always fills the room the grid leaves
    /// for it, so it never changes height between lines. The speaker label sits pinned at the top and
    /// the line starts right under it, top-aligned, whatever its length.
    ///
    /// The type cascades with the length of the line. A word or two is set big (the first size in
    /// `transcriptSizes`) so it fills the card rather than sitting small in an empty box; each step
    /// down the ladder is used as soon as the step above would no longer fit the room. Past the last
    /// step the text may shrink a little further (`transcriptMinimumScale`), and only when even that
    /// doesn't fit does it scroll inside the card, with a fade at the bottom edge.
    ///
    /// Every step is measured, not guessed: hidden copies of the line at each size report their
    /// wrapped heights, as does the label. The chosen text is then given an explicit height (its
    /// natural one, or the room when shrinking or scrolling) because a shrinkable `Text` takes all the
    /// height it is offered and centres itself in it, which would float short lines mid-card. So the
    /// decision uses the real room on this phone, in this orientation, with or without a button under
    /// the card.
    private func transcriptCard(room: CGFloat?) -> some View {
        VStack(spacing: transcriptLabelGap) {
            label(speakerLabel(for: line))
                .opacity(0.6)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { transcriptLabelHeight = $0 }
            switch transcriptStage(in: room) {
            case .natural(let size):
                transcriptText(size: size)
                    .fixedSize(horizontal: false, vertical: true)
            case .shrunk(let height):
                transcriptText(size: transcriptBaseSize)
                    .minimumScaleFactor(transcriptMinimumScale)
                    .frame(height: height)
            case .scrolling(let height):
                ScrollView(.vertical) {
                    transcriptText(size: transcriptSmallestSize)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, transcriptFade)
                }
                .scrollIndicators(.visible)
                .mask {
                    VStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: transcriptFade)
                    }
                }
                .frame(height: height)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: room == nil ? nil : .infinity, alignment: .top)
        .background(alignment: .top) {
            // Measurement only: the line at every size on the ladder, wrapped at the card's text width.
            ZStack(alignment: .top) {
                ForEach(transcriptSizes + [transcriptSmallestSize], id: \.self) { size in
                    transcriptText(size: size)
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { transcriptHeights[size] = $0 }
                }
            }
            .hidden()
        }
        .onChange(of: line?.text(for: side)) { transcriptHeights = [:] }
        .padding(transcriptPadding)
        .background(card(fill: colors.card))
    }

    private func transcriptText(size: CGFloat) -> some View {
        Text(line?.text(for: side) ?? "")
            .font(Theme.transcript(size))
            .multilineTextAlignment(.center)
    }

    private enum TranscriptStage {
        case natural(size: CGFloat)
        case shrunk(height: CGFloat)
        case scrolling(height: CGFloat)
    }

    /// The largest size on the ladder at which the line fits the room; then shrunk; then scrolling.
    /// The base size until the measurements are in.
    private func transcriptStage(in room: CGFloat?) -> TranscriptStage {
        guard let room else { return .natural(size: transcriptBaseSize) }
        let textRoom = max(0, room - transcriptPadding * 2 - transcriptLabelHeight - transcriptLabelGap)
        for size in transcriptSizes {
            if let height = transcriptHeights[size], height <= textRoom + 0.5 { return .natural(size: size) }
        }
        guard transcriptHeights[transcriptBaseSize] != nil,
              let smallest = transcriptHeights[transcriptSmallestSize] else { return .natural(size: transcriptBaseSize) }
        return smallest <= textRoom + 0.5 ? .shrunk(height: textRoom) : .scrolling(height: textRoom)
    }

    /// The ramp's transcript ladder, largest first; the last is the base size longer lines settle at.
    private var transcriptSizes: [CGFloat] { Theme.transcriptLadder }
    private var transcriptBaseSize: CGFloat { transcriptSizes[transcriptSizes.count - 1] }
    /// The base size may shrink this far (≈22 pt) before the line scrolls instead.
    private var transcriptMinimumScale: CGFloat { Theme.transcriptMinimumScale }
    private var transcriptSmallestSize: CGFloat { transcriptBaseSize * transcriptMinimumScale }
    private let transcriptPadding: CGFloat = 24
    private let transcriptLabelGap: CGFloat = 10
    /// Height of the "more below" fade on a scrolling transcript.
    private let transcriptFade: CGFloat = 24

    private func speakerLabel(for line: TranscriptLine?) -> String {
        line?.speaker == side ? copy.you : copy.them
    }

    /// Shared card background; morphs between the mic bubble and the transcript card.
    private func card(fill: Color) -> some View {
        RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
            .fill(fill)
            .matchedGeometryEffect(id: "card-\(side.rawValue)", in: namespace)
    }

    private var turnToken: some View {
        HStack(spacing: 7) {
            Circle().fill(Theme.red).frame(width: 9, height: 9)
            Text(copy.turn).textStyle(.token)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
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
    private let maxHeight: CGFloat = 24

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
struct FaceCopy {
    let hello: String
    let greeting: String
    let greetingSecondary: String?
    let ready: String
    let readySecondary: String?
    let speakNow: String
    let speakNowSecondary: String?
    let doneButton: String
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
    let moreTimeButton: String
    let you: String
    let them: String
    let turn: String
    /// The farewell on the Bye plate at the end (`ByeTile`).
    let bye: String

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
                moreTimeButton: "More time",
                you: "You",
                them: "Them",
                turn: "Turn",
                bye: "Bye!"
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
                moreTimeButton: "多一點時間",
                you: "你",
                them: "對方",
                turn: "輪到你",
                bye: "拜拜!"
            )
        }
    }
}

/// Red only ever sits on cream: on the green face it has too little contrast, so side 2's
/// icons and buttons use cream instead. The mic card is the one solid block on each face: green-tinted
/// with an ink mic on cream, solid cream with a green mic on green.
private struct FaceColors {
    let background: Color
    let foreground: Color
    /// Icon emphasis (alert).
    let accent: Color
    /// Transcript card tint.
    let card: Color
    /// The mic card while speaking, and the mic and level bars on it.
    let micCard: Color
    let micIcon: Color
    let buttonFill: Color
    let buttonText: Color
    /// Pressed fills, about 11% darker than `buttonFill` / `card` (see `FaceButtonStyle`). On green,
    /// darker means *less* cream over the face, so the secondary tint drops rather than rises.
    let buttonFillPressed: Color
    let cardPressed: Color

    static func forSide(_ side: Side) -> FaceColors {
        switch side {
        case .side1:
            return FaceColors(
                background: Theme.cream,
                foreground: Theme.ink,
                accent: Theme.red,
                card: Theme.green.opacity(0.08),
                micCard: Theme.green.opacity(0.08),
                micIcon: Theme.ink,
                buttonFill: Theme.green,
                buttonText: Theme.cream,
                buttonFillPressed: Theme.greenPressed,
                cardPressed: Theme.green.opacity(0.18)
            )
        case .side2:
            return FaceColors(
                background: Theme.green,
                foreground: Theme.onGreen,
                accent: Theme.onGreen,
                card: Theme.cream.opacity(0.12),
                micCard: Theme.cream,
                micIcon: Theme.green,
                buttonFill: Theme.cream,
                buttonText: Theme.green,
                buttonFillPressed: Theme.creamPressed,
                cardPressed: Theme.cream.opacity(0.06)
            )
        }
    }
}

/// The face buttons' plate and press. Finger down: the fill goes to `pressedFill` (~11% darker) and
/// the button shrinks to 98%, both over 100 ms, and back on release; the text keeps its colour. Driven
/// by `isPressed`, so it works the same under a thumb as a pointer. (`.plain` faded the whole button on
/// press, which is what a disabled control looks like.)
private struct FaceButtonStyle: ButtonStyle {
    let fill: Color
    let pressedFill: Color
    let foreground: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Theme.buttonCornerRadius, style: .continuous)
                    .fill(configuration.isPressed ? pressedFill : fill)
            )
            .foregroundStyle(foreground)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
            .pressSound(isPressed: configuration.isPressed)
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
            onMoreTime: side == .side1 ? {} : nil,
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
        }
    }
}
