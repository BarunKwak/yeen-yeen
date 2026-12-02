import AVFoundation
import Foundation

/// Plays short named cues. Missing files fail silently so the app runs before audio assets exist.
///
/// Expected bundled filenames (add them to the `yx` folder, e.g. `yx/Resources/Sounds/`, and they are
/// picked up automatically). Any of `.caf`, `.wav`, `.m4a`, `.mp3` works; the first match wins:
///
///   - shuffle.caf        mahjong tiles being shuffled: conversation start / end
///   - pong.caf           a tile being claimed: recording starts
///   - clack.caf          a tile placed on the table: transcript appears
///   - countdownBeep.caf  one tick of the "3, 2, 1" countdown
///
/// TODO(audio): drop the real files in. No code changes needed as long as the names match `Cue.rawValue`.
final class SoundPlayer {
    enum Cue: String, CaseIterable {
        case shuffle
        case pong
        case clack
        case countdownBeep

        var fileName: String { rawValue }
    }

    static let shared = SoundPlayer()

    /// Flip to `false` to mute every cue (e.g. in previews).
    var isEnabled = true

    private let bundle: Bundle
    private let fileExtensions = ["caf", "wav", "m4a", "mp3"]
    private var players: [Cue: AVAudioPlayer] = [:]
    /// Cues we already looked for and failed to find, so we don't hit the bundle again.
    private var missing: Set<Cue> = []

    init(bundle: Bundle = .main) {
        self.bundle = bundle
        // The audio session category is owned by `SpeechRecorder` (`.playAndRecord`); cues play through
        // whatever it set. Previews without a recorder fall back to the system default.
    }

    /// Load every cue up front so the first play isn't late.
    func preload() {
        Cue.allCases.forEach { _ = player(for: $0) }
    }

    func play(_ cue: Cue) {
        guard isEnabled, let player = player(for: cue) else { return }
        player.currentTime = 0
        player.play()
    }

    func stopAll() {
        players.values.forEach { $0.stop() }
    }

    // MARK: Private

    private func player(for cue: Cue) -> AVAudioPlayer? {
        if let cached = players[cue] { return cached }
        guard !missing.contains(cue), let url = url(for: cue) else {
            missing.insert(cue)
            return nil
        }
        guard let player = try? AVAudioPlayer(contentsOf: url) else {
            missing.insert(cue)
            return nil
        }
        player.prepareToPlay()
        players[cue] = player
        return player
    }

    private func url(for cue: Cue) -> URL? {
        for ext in fileExtensions {
            if let url = bundle.url(forResource: cue.fileName, withExtension: ext) {
                return url
            }
        }
        return nil
    }
}
