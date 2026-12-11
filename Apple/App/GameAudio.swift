import AVFoundation

/// Small, generated, original cues. No codec downloads, asset loading, or
/// microphone access. Ambient playback honors the hardware silent switch.
@MainActor
final class GameAudio {
    enum Cue: Hashable { case jump, completed, finished, pickup, fire }
    static let shared = GameAudio()
    private let key = "game.settings.soundOn.v1"
    private var clips: [Cue: AVAudioPlayer] = [:]
    private var configured = false

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: key)
            if !newValue { stop() }
        }
    }

    func stop() {
        for clip in clips.values {
            clip.stop()
            clip.currentTime = 0
        }
    }

    func play(_ cue: Cue) {
        guard enabled else { return }
        if !configured {
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
            configured = true
        }
        if clips[cue] == nil {
            let tones: [(Double, Double)] = {
                switch cue {
                case .jump: return [(480, 0.045), (670, 0.065)]
                case .pickup: return [(690, 0.035), (920, 0.06)]
                case .fire: return [(170, 0.045), (130, 0.065)]
                case .completed: return [(500, 0.065), (630, 0.065), (800, 0.14)]
                case .finished: return [(580, 0.06), (450, 0.10)]
                }
            }()
            clips[cue] = try? AVAudioPlayer(data: Self.wave(tones))
            clips[cue]?.prepareToPlay()
        }
        clips[cue]?.currentTime = 0
        clips[cue]?.play()
    }

    private static func wave(_ tones: [(Double, Double)]) -> Data {
        let rate: UInt32 = 22_050
        var pcm = Data()
        for (frequency, duration) in tones {
            let frames = Int(duration * Double(rate))
            for frame in 0..<frames {
                let t = Double(frame) / Double(rate)
                let attack = min(1, t / 0.008)
                let decay = min(1, (duration - t) / 0.035)
                let amplitude = sin(2 * .pi * frequency * t) * attack * decay * 3_400
                append(Int16(amplitude), to: &pcm)
            }
        }
        var wave = Data("RIFF".utf8)
        append(UInt32(36 + pcm.count), to: &wave)
        wave.append(Data("WAVEfmt ".utf8))
        append(UInt32(16), to: &wave)
        append(UInt16(1), to: &wave)
        append(UInt16(1), to: &wave)
        append(rate, to: &wave)
        append(rate * 2, to: &wave)
        append(UInt16(2), to: &wave)
        append(UInt16(16), to: &wave)
        wave.append(Data("data".utf8))
        append(UInt32(pcm.count), to: &wave)
        wave.append(pcm)
        return wave
    }

    private static func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
}
