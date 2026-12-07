import Combine
import SwiftUI
import UIKit

/// The one screen in v0: two faces facing each other.
///
/// The interface orientation is locked to portrait (see build settings), and this view rotates its own
/// content from `UIDevice` orientation. That way side 1 always reads upright for the user, and side 2,
/// rotated a further 180°, always reads upright for the person across the table.
struct ConversationView: View {
    @State private var model: ConversationViewModel
    @State private var deviceRotation: Angle = .zero
    @State private var byePlatesShown = false
    /// How far each Bye plate moves from the middle of its face towards the hairline.
    private static let byeTowardSeam: CGFloat = 70
    /// How long before the ripple's last tile lands the Bye plates start popping in.
    private static let byeLead: TimeInterval = 0.35
    @Namespace private var namespace

    private let orientationChanges = NotificationCenter.default
        .publisher(for: UIDevice.orientationDidChangeNotification)

    // `ConversationViewModel` is main-actor isolated, and default-argument expressions are evaluated in
    // a nonisolated context under Swift 5 language mode, so the default is built inside the body instead.
    @MainActor
    init(model: ConversationViewModel? = nil) {
        _model = State(initialValue: model ?? ConversationViewModel.live())
    }

    var body: some View {
        // Two readers: the outer one respects the safe area, so it is the one that can report the
        // insets (a reader that ignores the safe area reports zeros). The inner one ignores it, so its
        // size is the whole screen and the faces paint edge to edge (the web equivalent of
        // viewport-fit=cover); `FaceInsets` then hands each face the room it must leave clear.
        GeometryReader { safe in
            GeometryReader { proxy in
                let quarterTurned = isQuarterTurn(deviceRotation)
                let faceSize = quarterTurned
                    ? CGSize(width: proxy.size.height, height: proxy.size.width)
                    : proxy.size
                let insets = FaceInsets(screen: safe.safeAreaInsets, rotation: deviceRotation)

                splitFaces(size: faceSize, insets: insets)
                    .frame(width: faceSize.width, height: faceSize.height)
                    .rotationEffect(deviceRotation)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .animation(.snappy(duration: 0.25), value: deviceRotation)
            }
            .ignoresSafeArea()
        }
        .background(Theme.cream.ignoresSafeArea())
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onDeviceTranslation()
        .onAppear {
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            updateRotation(for: UIDevice.current.orientation)
            model.prepareAudio()
            AppleTranslationService.shared.prepare()
        }
        .onReceive(orientationChanges) { _ in
            updateRotation(for: UIDevice.current.orientation)
        }
    }

    // MARK: Layout

    /// Side 2 on top (flipped), side 1 on the bottom. Each face owns its own buttons.
    ///
    /// Each face gets exactly half the height. Left flexible, a face whose content plus action bar
    /// outgrew half the screen would push the hairline towards the other face, and the seam tile
    /// (centred in the ZStack) would then sit off the seam and over that face's headline.
    private func splitFaces(size: CGSize, insets: FaceInsets) -> some View {
        let faceHeight = max(0, (size.height - 1) / 2)
        return ZStack {
            VStack(spacing: 0) {
                face(.side2, inset: insets.side2)
                    .frame(height: faceHeight)
                    .rotationEffect(.degrees(180))

                Rectangle()
                    .fill(Theme.hairline)
                    .frame(height: 1)

                face(.side1, inset: insets.side1)
                    .frame(height: faceHeight)
                    .overlay(alignment: .topLeading) {
                        debugControls
                            .padding(.top, Theme.facePadding * 0.6)
                            .padding(.leading, insets.side1.horizontal + Theme.facePadding * 0.6)
                    }
            }

            // Ending: the floor tiles ripple in from the top-left and stay, and a Bye plate lands on
            // each face; tapping either plate goes back to idle (the 10 s timer does the same).
            if model.state == .ending {
                TileRipple()
                    .transition(.opacity)
                byePlates(faceHeight: faceHeight, insets: insets, screen: size)
                    .transition(.opacity)
            }

            // Paused: the faces freeze on what they were showing and a glass layer sits over them.
            // The filled rectangle also swallows taps, so Done / Skip underneath can't be hit.
            if model.state == .paused {
                glass
                    .transition(.opacity)
            }

            // Centred in the ZStack, which puts it exactly on the hairline: half on each face.
            SeamButton(
                state: model.state,
                timer: model.phaseTimer,
                onBegin: { model.start() },
                onPause: { model.pause() },
                onResume: { model.resume() }
            )

            // Also centred, then pushed down past the tile so the two never overlap and the Play
            // tile keeps its whole hit area.
            if model.state == .paused {
                endConversationButton
                    .offset(y: endButtonOffset)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.state == .ending)
        .animation(.easeInOut(duration: 0.25), value: model.state == .paused)
    }

    /// One Bye plate per face, rotated with its face for side 2. Each sits `byeTowardSeam` closer to
    /// the hairline than the middle of its half, so the pair reads as one farewell rather than two
    /// far-apart labels. Each pops in from its own centre just before the last floor tile lands.
    private func byePlates(faceHeight: CGFloat, insets: FaceInsets, screen: CGSize) -> some View {
        // In each face's own (upright) space the seam is at the top, so a bottom padding of twice the
        // shift moves the centred plate up by the shift.
        let towardSeam = 2 * Self.byeTowardSeam
        // The pop starts `byeLead` before the ripple's last tile lands and takes about that long, so
        // the plates settle as the floor does.
        let popAt = max(0.2, TileRipple.settleTime(for: screen) - Self.byeLead)
        return VStack(spacing: 0) {
            ByeTile(text: FaceCopy.forSide(.side2).bye, firstRock: popAt + 1.0) { model.reset() }
                .modifier(PopIn(shown: byePlatesShown, delay: popAt))
                .padding(.horizontal, Theme.facePadding + insets.side2.horizontal)
                .padding(.bottom, towardSeam)
                .frame(height: faceHeight)
                .rotationEffect(.degrees(180))
            Color.clear.frame(height: 1)
            ByeTile(text: FaceCopy.forSide(.side1).bye, firstRock: popAt + 1.0) { model.reset() }
                .modifier(PopIn(shown: byePlatesShown, delay: popAt))
                .padding(.horizontal, Theme.facePadding + insets.side1.horizontal)
                .padding(.bottom, towardSeam)
                .frame(height: faceHeight)
        }
        .onAppear { byePlatesShown = true }
        .onDisappear { byePlatesShown = false }
    }

    /// Frosted layer over both faces while paused: a dim under the blur so the cream half stops glaring,
    /// the blur itself, a cool white sheen that fades towards the seam, and a faint edge light, so it
    /// reads as a pane of glass rather than fog.
    private var glass: some View {
        ZStack {
            Color.black.opacity(0.22)
            Rectangle().fill(.thinMaterial)
        }
        .overlay {
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(0.16), location: 0),
                    .init(color: .white.opacity(0.03), location: 0.5),
                    .init(color: .white.opacity(0.12), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .overlay {
            Rectangle().strokeBorder(.white.opacity(0.35), lineWidth: 1)
        }
    }

    /// Half the 100 pt tile, a 20 pt gap, then half the button's own height.
    private var endButtonOffset: CGFloat { 50 + 20 + endButtonHeight / 2 }
    private let endButtonHeight: CGFloat = 54

    /// Hangs a little below the Play tile on side 1's half; the only way out of a paused conversation
    /// besides Play. Ink on cream, 20 pt corners, one line, always.
    private var endConversationButton: some View {
        Button {
            model.end()
        } label: {
            Text("End Conversation")
                .textStyle(.button)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 28)
                .frame(height: endButtonHeight)
                .background {
                    // The tiles' two Figma shadows (0/4/4/−4 at 5%, 0/16/16/−8 at 10%); negative
                    // spreads are cast from inset copies, as in `SeamTile` / `GoTile`.
                    let shape = RoundedRectangle(cornerRadius: Theme.buttonCornerRadius, style: .continuous)
                    ZStack {
                        shape.inset(by: 8)
                            .fill(Theme.ink)
                            .shadow(color: .black.opacity(0.10), radius: 8, y: 16)
                        shape.inset(by: 4)
                            .fill(Theme.ink)
                            .shadow(color: .black.opacity(0.05), radius: 2, y: 4)
                        shape.fill(Theme.ink)
                    }
                }
                .foregroundStyle(Theme.cream)
                .tilePressShade(RoundedRectangle(cornerRadius: Theme.buttonCornerRadius, style: .continuous))
        }
        .buttonStyle(TilePressStyle(clacks: false))
        .accessibilityHint("Ends the conversation")
    }

    private func face(_ side: Side, inset: FaceInsets.Edge) -> some View {
        FaceView(
            side: side,
            phase: model.phase(for: side),
            isActive: model.displayState.activeSide == side,
            countdown: model.countdown,
            line: model.currentLine,
            failure: model.lastFailure,
            inputLevel: model.inputLevel,
            inset: inset,
            onDone: { model.done() },
            onRetry: { model.retry() },
            onSkip: { model.skip() },
            onSkipTranscript: side == .side1 ? { model.skipTranscript() } : nil,
            namespace: namespace
        )
    }

    // MARK: Debug controls (Debug builds only; top-left of side 1, under the seam)

    @ViewBuilder
    private var debugControls: some View {
        #if DEBUG
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                debugAdvanceButton
                if model.state.isProcessing {
                    debugFailButton
                }
                if !ConversationViewModel.isLivePipelineConfigured {
                    Text("mock").monospaced().font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.inkMuted)
                }
            }
            if model.state.isFailed, let error = model.lastError {
                Text(error)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.red)
                    .lineLimit(3)
                    .frame(maxWidth: 260, alignment: .leading)
            }
        }
        .opacity(0.6)
        #else
        EmptyView()
        #endif
    }

    /// Debug: skip the timers and jump to the next state.
    private var debugAdvanceButton: some View {
        Button {
            model.advance()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "forward.frame.fill")
                Text(model.state.debugLabel)
                    .monospaced()
            }
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().stroke(Theme.ink.opacity(0.25), lineWidth: 1))
            .foregroundStyle(Theme.inkMuted)
        }
        .accessibilityLabel("Debug: advance state")
    }

    /// Debug: pretend the current processing step failed, to exercise the error state.
    private var debugFailButton: some View {
        Button {
            model.failCurrentTurn()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle")
                Text("fail").monospaced()
            }
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().stroke(Theme.red.opacity(0.4), lineWidth: 1))
            .foregroundStyle(Theme.red)
        }
        .accessibilityLabel("Debug: fail current turn")
    }

    // MARK: Orientation

    private func isQuarterTurn(_ angle: Angle) -> Bool {
        let degrees = abs(angle.degrees.truncatingRemainder(dividingBy: 180))
        return abs(degrees - 90) < 1
    }

    /// Rotation that makes content upright for a user facing the device's physical "bottom".
    /// Face up / face down / unknown keep the last known rotation.
    /// TODO(orientation): when flat on the table (`faceUp`) the device can't tell which way is "toward
    /// the user"; consider CoreMotion heading or a manual swap gesture.
    private func updateRotation(for orientation: UIDeviceOrientation) {
        switch orientation {
        case .portrait:
            deviceRotation = .zero
        case .portraitUpsideDown:
            deviceRotation = .degrees(180)
        case .landscapeLeft:
            // Device top points left; content must turn clockwise to read upright.
            deviceRotation = .degrees(90)
        case .landscapeRight:
            deviceRotation = .degrees(-90)
        case .faceUp, .faceDown, .unknown:
            break
        @unknown default:
            break
        }
    }
}

// MARK: - Safe-area insets per face

/// The screen's safe-area insets, re-expressed for each face after `ConversationView` rotates the split.
///
/// Side 1 is always the half nearest the user; its "outer" edge is whichever physical screen edge that
/// half touches (the bottom in portrait, left or right in landscape). Side 2's outer edge is the opposite
/// one. Each face pads its action bar by its own outer inset, and both pad horizontally by the larger
/// of the two remaining insets.
struct FaceInsets: Equatable {
    struct Edge: Equatable {
        /// Inset on the face's far edge (away from the seam).
        var outer: CGFloat
        /// Inset to apply on both long edges of the face.
        var horizontal: CGFloat

        static let zero = Edge(outer: 0, horizontal: 0)
    }

    var side1: Edge
    var side2: Edge

    init(side1: Edge, side2: Edge) {
        self.side1 = side1
        self.side2 = side2
    }

    init(screen: EdgeInsets, rotation: Angle) {
        let turns = Int((rotation.degrees / 90).rounded()) & 3
        // Physical screen edges touched by side 1's outer edge / side 2's outer edge, and the two
        // edges running alongside the split, for each quarter turn of the content.
        let (outer1, outer2, sideA, sideB): (CGFloat, CGFloat, CGFloat, CGFloat)
        switch turns {
        case 1:  // content rotated 90° clockwise: side 1's bottom is the screen's left edge
            (outer1, outer2, sideA, sideB) = (screen.leading, screen.trailing, screen.top, screen.bottom)
        case 2:  // upside down
            (outer1, outer2, sideA, sideB) = (screen.top, screen.bottom, screen.leading, screen.trailing)
        case 3:  // rotated 90° counter-clockwise
            (outer1, outer2, sideA, sideB) = (screen.trailing, screen.leading, screen.top, screen.bottom)
        default: // portrait
            (outer1, outer2, sideA, sideB) = (screen.bottom, screen.top, screen.leading, screen.trailing)
        }
        let horizontal = max(sideA, sideB)
        // Each face clears its own hardware (the island above side 2, the home indicator below side 1)
        // and then adds the same margin, so the two bars mirror in clearance rather than in distance
        // from the glass.
        side1 = Edge(outer: outer1, horizontal: horizontal)
        side2 = Edge(outer: outer2, horizontal: horizontal)
    }
}

// MARK: - Previews

// `ConversationViewModel.preview` is DEBUG-only, so these must be too or Release (Archive) fails.
#if DEBUG
#Preview("Idle") {
    ConversationView(model: .preview(.idle))
}

#Preview("Intro countdown") {
    ConversationView(model: .preview(.intro, countdown: 3))
}

#Preview("Recording side 1") {
    ConversationView(model: .preview(.recordingSide1))
}

#Preview("Processing side 1 (one moment on side 2)") {
    ConversationView(model: .preview(.processingSide1))
}

#Preview("Transcript side 1") {
    ConversationView(model: .preview(.showingTranscriptSide1))
}

#Preview("Recording side 2 countdown") {
    ConversationView(model: .preview(.recordingSide2, countdown: 2))
}

#Preview("Recording side 2 (Done on side 2)") {
    ConversationView(model: .preview(.recordingSide2))
}

#Preview("Transcript side 2") {
    ConversationView(model: .preview(.showingTranscriptSide2))
}

#Preview("Failed side 2 (Retry / Skip on side 2)") {
    ConversationView(model: .preview(.failedSide2))
}

#Preview("Paused (frozen under glass, Play and End Conversation on the seam)") {
    ConversationView(model: .preview(.paused))
}

#Preview("Ending") {
    ConversationView(model: .preview(.ending))
}

#Preview("Live loop (scripted)") {
    ConversationView(model: ConversationViewModel(sounds: SoundPlayer(bundle: .main), recorder: NoopRecorder()))
}
#endif

/// Pops a view in from its own centre: a quick fade over a springy scale from a third of its size,
/// overshooting a touch before settling. Opacity and scale run on their own curves (the fade is short
/// so the spring's overshoot never shows as a flash), both after `delay`.
private struct PopIn: ViewModifier {
    let shown: Bool
    let delay: TimeInterval

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown ? 1 : 0.3)
            .animation(.spring(response: 0.42, dampingFraction: 0.6).delay(delay), value: shown)
            .opacity(shown ? 1 : 0)
            .animation(.easeOut(duration: 0.16).delay(delay), value: shown)
    }
}
