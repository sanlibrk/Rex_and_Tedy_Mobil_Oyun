import Foundation

/// Original synthesized brand audio with no external recordings, assets,
/// licensing dependencies or platform APIs. The deterministic PCM can be
/// verified by the portable game-core test suite before native playback.
public enum BrandAudio {
    /// Original two-character welcome motif. The lower notes answer the
    /// brighter bell notes as the two characters meet. Less than one second.
    public static func startupWave() -> Data {
        let rate: UInt32 = 22_050
        let notes: [(Double, Double, Double, Double)] = [
            (0.00, 392, 0.30, 1_400), (0.10, 587.33, 0.28, 2_000),
            (0.24, 440, 0.28, 1_400), (0.34, 659.25, 0.34, 2_300),
            (0.52, 523.25, 0.36, 1_400), (0.52, 783.99, 0.42, 2_200),
            (0.52, 1046.50, 0.35, 700)
        ]
        let duration = 0.96
        var pcm = Data()
        for frame in 0..<Int(Double(rate) * duration) {
            let t = Double(frame) / Double(rate)
            var sample = 0.0
            for (start, frequency, length, gain) in notes {
                let local = t - start
                guard local >= 0, local < length else { continue }
                let envelope = min(1, local / 0.018) * exp(-local * 4.4) *
                    min(1, max(0, (length - local) / 0.075))
                let phase = 2 * Double.pi * frequency * local
                sample += (sin(phase) + 0.23 * sin(phase * 2.01) + 0.06 * sin(phase * 3)) * envelope * gain
            }
            append(Int16(clamping: Int(sample)), to: &pcm)
        }
        return wave(pcm, rate: rate)
    }

    /// A slower, spacious original 24-beat main-menu theme (88 BPM).
    /// Unlike the brisk gameplay loop, this uses a gentle music-box line,
    /// warm sustained chords and a soft 3-beat rocking bass. Seamless
    /// loop boundaries and note envelopes avoid abrupt clicks.
    public static func menuWave() -> Data {
        let rate: UInt32 = 22_050
        let beat = 60.0 / 88.0
        let step = beat / 2
        let duration = beat * 24
        let melody = [
            67, -1, 71, 74, 76, -1, 74, 71, 69, -1, 67, -1,
            66, -1, 69, 74, 76, -1, 74, 69, 67, 66, 64, -1,
            72, -1, 76, 79, 81, -1, 79, 76, 74, -1, 72, -1,
            71, -1, 74, 76, 67, -1, 69, 71, 74, -1, 67, -1
        ]
        let roots = [43, 43, 47, 50, 48, 48, 50, 43]
        let harmony = [[0,4,7], [0,4,9], [0,3,7], [0,4,7],
                       [0,4,7], [0,4,9], [0,4,7], [0,4,7]]
        func hz(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }
        let lead = melody.map { $0 < 0 ? 0 : hz($0) }
        let bass = roots.map(hz)
        let chords = roots.enumerated().map { i, root in harmony[i].map { hz(root + 12 + $0) } }
        let count = Int(duration * Double(rate))
        var pcm = Data()
        pcm.reserveCapacity(count * 2)
        for n in 0..<count {
            let t = Double(n) / Double(rate)
            let index = min(lead.count - 1, Int(t / step))
            let bar = min(roots.count - 1, Int(t / (beat * 3)))
            let local = t - Double(index) * step
            let barTime = t - Double(bar) * beat * 3
            let beatTime = t.truncatingRemainder(dividingBy: beat)
            let leadEnvelope = min(1, local / 0.018) * exp(-local * 5.8) *
                min(1, max(0, (step - local) / 0.045))
            let phase = 2 * Double.pi * lead[index] * local
            var sample = (sin(phase) + 0.26 * sin(phase * 2.01) + 0.09 * sin(phase * 3)) * leadEnvelope * 1_900
            let bassEnvelope = min(1, beatTime / 0.035) * exp(-beatTime * 3.7) *
                min(1, max(0, (beat - beatTime) / 0.090))
            sample += sin(2 * Double.pi * bass[bar] * beatTime) * bassEnvelope * 1_000
            let chordEnvelope = min(1, barTime / 0.22) *
                min(1, max(0, (beat * 3 - barTime) / 0.25))
            for f in chords[bar] {
                let angle = 2 * Double.pi * f * barTime
                sample += (sin(angle) + 0.14 * sin(angle * 2)) * chordEnvelope * 360
            }
            let boundary = min(1, t / 0.07) * min(1, max(0, (duration - t) / 0.07))
            append(Int16(clamping: Int(sample * boundary)), to: &pcm)
        }
        return wave(pcm, rate: rate)
    }

    private static func wave(_ pcm: Data, rate: UInt32) -> Data {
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
