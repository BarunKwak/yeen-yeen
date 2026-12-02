import SwiftUI

/// The one control that lives on the seam between the two faces, styled like a small Hong Kong neon sign.
///
/// It is a single housing that changes job with the conversation:
/// - `idle`: a capsule reading **Begin Chat** (side 1 orientation).
/// - running: a wordless ring that drains over the current phase, readable from both seats. While a
///   translated line is on screen, side 1 also sees the seconds left inside the ring.
/// - tapped while running: **End chat?** with Cancel / End Chat, so one stray tap can't end things.
///
/// Every morph is 250 ms; only the optional breathing glow (`Theme.neonPulse`) is slower.
struct SeamButton: View {
    let state: ConversationState
    let timer: PhaseTimer?
    let onBegin: () -> Void
    let onEnd: () -> Void

    @State private var confirming = false
    @State private var revertTask: Task<Void, Never>?
    @Namespace private var housing

    private enum Mode: Equatable { case begin, ring, confirm }

    private var mode: Mode {
        if state == .idle { return .begin }
        return confirming ? .confirm : .ring
    }

    private let ringSize: CGFloat = 56
    private let tube: CGFloat = 3

    var body: some View {
        Pulsing { glow in
            switch mode {
            case .begin:
                beginCapsule(glow: glow)
            case .ring:
                ring(glow: glow)
            case .confirm:
                confirmCapsule(glow: glow)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: mode)
        .onChange(of: state) { _, newState in
            if !newState.isConversationRunning { setConfirming(false) }
        }
    }

    // MARK: Modes

    private func beginCapsule(glow: Double) -> some View {
        Button(action: onBegin) {
            Text("Begin Chat")
                .font(Theme.label(18))
                .tracking(1)
                .foregroundStyle(Theme.neon)
                .neonGlow(intensity: glow)
                .padding(.horizontal, 30)
                .padding(.vertical, 15)
                .background(neonHousing(Capsule(), glow: glow))
        }
        .buttonStyle(.plain)
        .transition(.opacity)
    }

    private func ring(glow: Double) -> some View {
        Button {
            setConfirming(true)
        } label: {
            TimelineView(.animation(paused: timer == nil)) { context in
                let remaining = timer.map { 1 - $0.progress(at: context.date) } ?? 1
                ZStack {
                    Circle()
                        .stroke(Theme.neonOff, lineWidth: tube)
                    Circle()
                        .trim(from: 0, to: remaining)
                        .stroke(Theme.neon, style: StrokeStyle(lineWidth: tube, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .neonGlow(intensity: glow)
                    if state.isShowingTranscript, let timer {
                        Text("\(timer.secondsRemaining(at: context.date))")
                            .font(Theme.label(16))
                            .monospacedDigit()
                            .foregroundStyle(Theme.neon)
                            .neonGlow(intensity: glow * 0.6)
                            .transition(.opacity)
                    }
                }
                .padding(tube)
            }
            .frame(width: ringSize, height: ringSize)
            .background(neonHousing(Circle(), glow: glow, bordered: false))
            .opacity(state.isFailed ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!state.isConversationRunning)
        .accessibilityLabel("End chat")
        .accessibilityHint("Shows how long this step lasts. Tap to end the conversation.")
        .transition(.opacity)
    }

    private func confirmCapsule(glow: Double) -> some View {
        HStack(spacing: 0) {
            Text("End chat?")
                .font(Theme.label(15))
                .foregroundStyle(Theme.cream.opacity(0.75))
                .padding(.leading, 18)
                .padding(.trailing, 12)
            Button("Cancel") { setConfirming(false) }
                .font(Theme.label(15))
                .foregroundStyle(Theme.cream.opacity(0.75))
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
            Button("End Chat") {
                setConfirming(false)
                onEnd()
            }
            .font(Theme.label(15))
            .tracking(0.5)
            .foregroundStyle(Theme.neon)
            .neonGlow(intensity: glow)
            .padding(.leading, 12)
            .padding(.trailing, 20)
            .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
        .background(neonHousing(Capsule(), glow: glow))
        .transition(.opacity)
    }

    // MARK: Pieces

    /// Dark housing with a glowing neon tube around its edge. Shared across modes so the shape morphs.
    /// The ring mode draws its own tube (the progress arc), so it skips the border.
    private func neonHousing<S: InsettableShape>(_ shape: S, glow: Double, bordered: Bool = true) -> some View {
        shape
            .fill(Theme.neonHousing)
            .overlay(shape.strokeBorder(Theme.neon, lineWidth: bordered ? 2 : 0).neonGlow(intensity: bordered ? glow : 0))
            .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
            .matchedGeometryEffect(id: "housing", in: housing)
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

/// Supplies a glow intensity that breathes slowly when `Theme.neonPulse` is on, or a constant 1.
private struct Pulsing<Content: View>: View {
    @ViewBuilder let content: (Double) -> Content

    var body: some View {
        if Theme.neonPulse {
            PhaseAnimator([1.0, 0.55]) { intensity in
                content(intensity)
            } animation: { _ in
                .easeInOut(duration: Theme.neonPulseDuration)
            }
        } else {
            content(1)
        }
    }
}

// MARK: - Previews

#Preview("Begin") {
    SeamButton(state: .idle, timer: nil, onBegin: {}, onEnd: {})
        .padding(40)
        .background(Theme.cream)
}

#Preview("Ring, transcript") {
    SeamButton(
        state: .showingTranscriptSide1,
        timer: PhaseTimer(start: .now, duration: 5),
        onBegin: {},
        onEnd: {}
    )
    .padding(40)
    .background(Theme.green)
}

#Preview("Ring, failed") {
    SeamButton(state: .failedSide2, timer: nil, onBegin: {}, onEnd: {})
        .padding(40)
        .background(Theme.cream)
}
