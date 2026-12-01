import SwiftUI

/// One of the two faces of the phone. Purely presentational: it renders a `FacePhase` and never
/// decides what comes next. The parent handles rotation so side 2 reads upright from across the table.
struct FaceView: View {
    let side: Side
    let phase: FacePhase
    /// Whether this side currently "holds the turn". Drives the matched-geometry turn token.
    var isActive: Bool = false
    var countdown: Int? = nil
    var line: TranscriptLine? = nil
    let namespace: Namespace.ID

    private var copy: FaceCopy { FaceCopy.forSide(side) }
    private var colors: FaceColors { FaceColors.forSide(side) }

    var body: some View {
        ZStack {
            colors.background

            content
                .padding(Theme.facePadding)
                .transition(.flip)
                .id(phase)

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
            stacked(title: copy.recording, subtitle: copy.recordingSecondary) {
                micIndicator
            }
        case .listening:
            VStack(spacing: 14) {
                Image(systemName: "ear")
                    .font(.system(size: 36, weight: .semibold))
                    .symbolEffect(.pulse, isActive: true)
                label(copy.listening)
                if let secondary = copy.listeningSecondary {
                    Text(secondary).font(Theme.body(18)).opacity(0.7)
                }
            }
        case .translating:
            VStack(spacing: 14) {
                Image(systemName: "ellipsis.bubble.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .symbolEffect(.variableColor.iterative, isActive: true)
                label(copy.translating)
            }
        case .wait:
            waitPulse
        case .transcript:
            transcriptCard
        case .ending:
            VStack(spacing: 10) {
                Text(copy.thanks).font(Theme.display(44))
                if let secondary = copy.thanksSecondary {
                    Text(secondary).font(Theme.body(22)).opacity(0.75)
                }
            }
        }
    }

    private var idleContent: some View {
        VStack(spacing: 12) {
            Text("yx")
                .font(Theme.display(72))
                .tracking(-2)
            if side == .side1 {
                label("TAP START TO BEGIN")
                    .opacity(0.6)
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

    private func label(_ text: String) -> some View {
        Text(text)
            .font(Theme.label(15))
            .tracking(3)
            .textCase(.uppercase)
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
                .font(.system(size: 64, weight: .bold))
                .foregroundStyle(colors.accent)
                .symbolEffect(.pulse, isActive: true)
            Image(systemName: "waveform")
                .font(.system(size: 28, weight: .semibold))
                .symbolEffect(.variableColor.iterative.reversing, isActive: true)
        }
        .padding(28)
        .background(card)
    }

    private var waitPulse: some View {
        PhaseAnimator([false, true]) { pulsing in
            VStack(spacing: 10) {
                Text(copy.wait)
                    .font(Theme.display(34))
                    .multilineTextAlignment(.center)
                if let secondary = copy.waitSecondary {
                    Text(secondary).font(Theme.body(22))
                }
            }
            .scaleEffect(pulsing ? 1.05 : 1)
            .opacity(pulsing ? 1 : 0.55)
        } animation: { _ in
            .easeInOut(duration: 0.75)
        }
    }

    private var transcriptCard: some View {
        VStack(spacing: 10) {
            label(line?.speaker == side ? copy.youSaid : copy.theySaid)
                .opacity(0.6)
            Text(line?.text(for: side) ?? "")
                .font(Theme.body(26))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(card)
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
            Text("TURN").font(Theme.label(11)).tracking(2)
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

/// Strings per face. Side 2 gets a secondary line in the other person's language.
/// TODO(localization): source side-2 strings from the selected language instead of hard-coding.
private struct FaceCopy {
    let greeting: String
    let greetingSecondary: String?
    let ready: String
    let readySecondary: String?
    let recording: String
    let recordingSecondary: String?
    let listening: String
    let listeningSecondary: String?
    let translating: String
    let wait: String
    let waitSecondary: String?
    let youSaid: String
    let theySaid: String
    let thanks: String
    let thanksSecondary: String?

    static func forSide(_ side: Side) -> FaceCopy {
        switch side {
        case .side1:
            return FaceCopy(
                greeting: "HELLO",
                greetingSecondary: "You go first",
                ready: "READY",
                readySecondary: nil,
                recording: "RECORDING",
                recordingSecondary: "Speak in English",
                listening: "LISTENING",
                listeningSecondary: nil,
                translating: "TRANSLATING",
                wait: "WAIT…",
                waitSecondary: nil,
                youSaid: "YOU SAID",
                theySaid: "THEY SAID",
                thanks: "Thank you",
                thanksSecondary: nil
            )
        case .side2:
            return FaceCopy(
                greeting: "HELLO",
                greetingSecondary: "你好",
                ready: "READY",
                readySecondary: "準備",
                recording: "RECORDING",
                recordingSecondary: "請講嘢",
                listening: "LISTENING",
                listeningSecondary: "聆聽中",
                translating: "TRANSLATING",
                wait: "WAIT ONE MOMENT",
                waitSecondary: "請稍等",
                youSaid: "你講咗",
                theySaid: "佢講咗",
                thanks: "多謝",
                thanksSecondary: "Thank you"
            )
        }
    }
}

private struct FaceColors {
    let background: Color
    let foreground: Color
    let accent: Color
    let card: Color

    static func forSide(_ side: Side) -> FaceColors {
        switch side {
        case .side1:
            return FaceColors(
                background: Theme.cream,
                foreground: Theme.ink,
                accent: Theme.red,
                card: Theme.green.opacity(0.08)
            )
        case .side2:
            return FaceColors(
                background: Theme.green,
                foreground: Theme.onGreen,
                accent: Theme.red,
                card: Theme.cream.opacity(0.12)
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
            namespace: namespace
        )
        .frame(height: 300)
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
            FacePreview(side: .side1, phase: .wait)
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
            FacePreview(side: .side2, phase: .wait)
            FacePreview(side: .side2, phase: .countdown, isActive: true, countdown: 1)
            FacePreview(side: .side2, phase: .recording, isActive: true)
            FacePreview(side: .side2, phase: .transcript, isActive: true)
            FacePreview(side: .side2, phase: .ending)
        }
    }
}
