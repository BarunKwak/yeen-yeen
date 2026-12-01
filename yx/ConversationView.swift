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
    @Namespace private var namespace

    private let orientationChanges = NotificationCenter.default
        .publisher(for: UIDevice.orientationDidChangeNotification)

    @MainActor
    init(model: ConversationViewModel = ConversationViewModel()) {
        _model = State(initialValue: model)
    }

    var body: some View {
        GeometryReader { proxy in
            let quarterTurned = isQuarterTurn(deviceRotation)
            let faceSize = quarterTurned
                ? CGSize(width: proxy.size.height, height: proxy.size.width)
                : proxy.size

            splitFaces
                .frame(width: faceSize.width, height: faceSize.height)
                .rotationEffect(deviceRotation)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .animation(.snappy(duration: 0.4), value: deviceRotation)
        }
        .background(Theme.cream)
        .ignoresSafeArea()
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            updateRotation(for: UIDevice.current.orientation)
        }
        .onReceive(orientationChanges) { _ in
            updateRotation(for: UIDevice.current.orientation)
        }
    }

    // MARK: Layout

    /// Side 2 on top (flipped), side 1 on the bottom with the controls.
    private var splitFaces: some View {
        ZStack {
            VStack(spacing: 0) {
                face(.side2)
                    .rotationEffect(.degrees(180))

                Rectangle()
                    .fill(Theme.hairline)
                    .frame(height: 1)

                face(.side1)
                    .overlay(alignment: .bottom) {
                    controls
                        .padding(.horizontal, Theme.facePadding * 0.6)
                        .padding(.bottom, Theme.facePadding * 0.8)
                }
            }

            if model.state == .ending {
                LottieView(asset: .mahjongTileFall)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: model.state == .ending)
    }

    private func face(_ side: Side) -> some View {
        FaceView(
            side: side,
            phase: model.phase(for: side),
            isActive: model.state.activeSide == side,
            countdown: model.countdown,
            line: model.currentLine,
            pinnedLine: model.pinnedLine,
            onDone: { model.done() },
            onRetry: { model.retry() },
            onSkip: { model.skip() },
            namespace: namespace
        )
    }

    // MARK: Controls (side 1 only)

    private var controls: some View {
        HStack(spacing: 12) {
            debugAdvanceButton
            if model.state.isProcessing {
                debugFailButton
            }
            Spacer()
            primaryButton
        }
    }

    private var primaryButton: some View {
        Button {
            if model.state == .idle {
                model.start()
            } else {
                model.end()
            }
        } label: {
            Text(model.state == .idle ? "Start" : "End")
                .font(Theme.label(16))
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                .background(Capsule().fill(model.state == .idle ? Theme.green : Theme.red))
                .foregroundStyle(Theme.cream)
        }
        .disabled(model.state == .ending)
        .opacity(model.state == .ending ? 0.4 : 1)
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

// MARK: - Previews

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

#Preview("Ending") {
    ConversationView(model: .preview(.ending))
}

#Preview("Live loop") {
    ConversationView(model: ConversationViewModel(sounds: SoundPlayer(bundle: .main)))
}
