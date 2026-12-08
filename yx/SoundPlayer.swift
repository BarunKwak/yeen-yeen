import AVFoundation
import Foundation
import SwiftUI

/// Plays short named cues. When no file is bundled for a cue, a small synthesized stand-in plays
/// instead, so the app has feedback before designed sounds exist.
///
/// Bundled cues live in `yx/` (any of `.caf`, `.wav`, `.m4a`, `.mp3` works; the first match wins):
///
///   - clack.caf          one mahjong tile placed: every button press (`ButtonPressSound`)
///   - shuffle.caf        tiles being shuffled: loops for as long as the end screen is up
///   - pong.caf           a tile being claimed: recording starts
///   - countdownBeep.caf  one tick of the "3, 2, 1" countdown
///   - tick.caf           soft click, once per face while the seam tile counts 5, 4, 3, 2, 1
///
/// `clack` and `shuffle` are cut from real recordings by `tools/process_sounds.py` (the raw mp3s are in
/// `tools/sound-source/`); the others are still synthesized stand-ins.
final class SoundPlayer {
    enum Cue: String, CaseIterable {
        case shuffle
        case pong
        case clack
        case countdownBeep
        case tick

        var fileName: String { rawValue }

        /// Plays until stopped; the shuffle file is cross-faded to loop with no seam.
        var loops: Bool { self == .shuffle }
    }

    static let shared = SoundPlayer()

    /// Flip to `false` to mute every cue (e.g. in previews).
    var isEnabled = true

    private let bundle: Bundle
    private let fileExtensions = ["caf", "wav", "m4a", "mp3"]
    private var players: [Cue: AVAudioPlayer] = [:]
    private var playGeneration: [Cue: Int] = [:]

    init(bundle: Bundle = .main) {
        self.bundle = bundle
        // The audio session category is owned by `SpeechRecorder` (`.playAndRecord`); cues play through
        // whatever it set. Previews without a recorder fall back to the system default.
    }

    /// Load every cue up front so the first play isn't late.
    func preload() {
        Cue.allCases.forEach { _ = player(for: $0) }
    }

    /// - Parameter fadeIn: seconds to ramp the volume up from silence; a looping cue starts mid-texture,
    ///   so it eases in rather than starting abruptly.
    func play(_ cue: Cue, fadeIn: TimeInterval = 0) {
        guard isEnabled, let player = player(for: cue) else { return }
        playGeneration[cue, default: 0] += 1
        player.numberOfLoops = cue.loops ? -1 : 0
        player.currentTime = 0
        if fadeIn > 0 {
            player.volume = 0
            player.play()
            player.setVolume(1, fadeDuration: fadeIn)
        } else {
            player.volume = 1
            player.play()
        }
    }

    /// Stops a cue, optionally fading out first so a looping cue doesn't cut off.
    func stop(_ cue: Cue, fadeOut: TimeInterval = 0) {
        guard let player = players[cue], player.isPlaying else { return }
        playGeneration[cue, default: 0] += 1
        guard fadeOut > 0 else {
            player.stop()
            return
        }
        let generation = playGeneration[cue]
        player.setVolume(0, fadeDuration: fadeOut)
        DispatchQueue.main.asyncAfter(deadline: .now() + fadeOut) { [weak self, weak player] in
            // A newer play() or stop() owns the player now; leave it alone.
            guard self?.playGeneration[cue] == generation else { return }
            player?.stop()
        }
    }

    func stopAll() {
        players.values.forEach { $0.stop() }
    }

    // MARK: Private

    private func player(for cue: Cue) -> AVAudioPlayer? {
        if let cached = players[cue] { return cached }
        let player: AVAudioPlayer?
        if let url = url(for: cue) {
            player = try? AVAudioPlayer(contentsOf: url)
        } else {
            player = try? AVAudioPlayer(data: CueSynth.wav(for: cue))
        }
        guard let player else { return nil }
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

// MARK: - Synthesized stand-ins

/// Renders each cue as 16-bit mono PCM in a WAV container. Deliberately plain: short sines with a
/// fast decay for ticks and beeps, bursts of noise for the tile sounds.
enum CueSynth {
    static let sampleRate = 22_050.0

    static func wav(for cue: SoundPlayer.Cue) -> Data {
        let samples: [Float]
        switch cue {
        case .countdownBeep:
            samples = tone(frequency: 880, duration: 0.09, gain: 0.55, decay: 18)
        case .tick:
            samples = tone(frequency: 1_320, duration: 0.035, gain: 0.22, decay: 60)
        case .pong:
            samples = tone(frequency: 660, duration: 0.07, gain: 0.45, decay: 20)
                + tone(frequency: 990, duration: 0.12, gain: 0.45, decay: 14)
        case .clack:
            samples = noise(duration: 0.03, gain: 0.5, decay: 90)
        case .shuffle:
            var mix: [Float] = []
            for i in 0..<6 {
                mix += noise(duration: 0.05, gain: 0.35 - Float(i) * 0.04, decay: 50)
                mix += silence(0.02)
            }
            samples = mix
        }
        return encode(samples)
    }

    private static func tone(frequency: Double, duration: Double, gain: Float, decay: Double) -> [Float] {
        let count = Int(duration * sampleRate)
        let attack = Int(0.004 * sampleRate)
        return (0..<count).map { i in
            let t = Double(i) / sampleRate
            let envelope = Float(exp(-decay * t)) * (i < attack ? Float(i) / Float(attack) : 1)
            return Float(sin(2 * .pi * frequency * t)) * envelope * gain
        }
    }

    private static func noise(duration: Double, gain: Float, decay: Double) -> [Float] {
        let count = Int(duration * sampleRate)
        var state: UInt32 = 0x9E37_79B9
        return (0..<count).map { i in
            // Tiny xorshift so the burst is deterministic.
            state ^= state << 13; state ^= state >> 17; state ^= state << 5
            let random = Float(state % 20_001) / 10_000 - 1
            let t = Double(i) / sampleRate
            return random * Float(exp(-decay * t)) * gain
        }
    }

    private static func silence(_ duration: Double) -> [Float] {
        [Float](repeating: 0, count: Int(duration * sampleRate))
    }

    private static func encode(_ samples: [Float]) -> Data {
        var pcm = Data(capacity: samples.count * 2)
        for sample in samples {
            var value = Int16(max(-1, min(1, sample)) * Float(Int16.max))
            withUnsafeBytes(of: &value) { pcm.append(contentsOf: $0) }
        }
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36 + pcm.count))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        append(UInt32(16))           // PCM header size
        append(UInt16(1))            // linear PCM
        append(UInt16(1))            // mono
        append(UInt32(sampleRate))
        append(UInt32(sampleRate) * 2)
        append(UInt16(2))            // block align
        append(UInt16(16))           // bits per sample
        data.append(contentsOf: Array("data".utf8))
        append(UInt32(pcm.count))
        data.append(pcm)
        return data
    }
}

/// The press sound shared by every button style: one clack the moment a finger lands, so it lines up
/// with the tile sinking. Driven by `isPressed` like the visual press.
private struct ButtonPressSound: ViewModifier {
    let isPressed: Bool

    func body(content: Content) -> some View {
        content.onChange(of: isPressed) { _, pressed in
            if pressed { SoundPlayer.shared.play(.clack) }
        }
    }
}

extension View {
    /// Plays the clack when `isPressed` turns true.
    func pressSound(isPressed: Bool) -> some View {
        modifier(ButtonPressSound(isPressed: isPressed))
    }
}
