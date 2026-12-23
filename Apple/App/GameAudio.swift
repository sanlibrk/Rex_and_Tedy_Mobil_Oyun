import AVFoundation
import UIKit
import RexGameCore

/// Original, synthesized audio. No network, licensed recording, microphone,
/// or audio asset is required. Ambient playback respects system silent mode.
@MainActor
final class GameAudio {
    enum Cue: Hashable {
        case jump, completed, finished, pickup, fire, startup
        case land, stomp, damage, death, respawn, shieldHit, upgrade, recharge, swap, combo, glide, roll, charge
    }
    private enum Mode: Equatable { case idle, startup, menu, gameplay, pausedGameplay }
    private enum Track: Hashable, Sendable { case menu, gameplay }
    static let shared = GameAudio()
    private let effectsKey = "game.settings.soundOn.v1"
    private let musicKey = "game.settings.musicOn.v1"
    private var clips: [Cue: AVAudioPlayer] = [:]
    private var lastCueTime: [Cue: TimeInterval] = [:]
    private var tracks: [Track: AVAudioPlayer] = [:]
    private var loading: Set<Track> = []
    private var mode: Mode = .idle
    private var foreground = false
    private var interrupted = false
    private var startupPlayed = false
    private var configured = false
    // This process-lifetime singleton owns the observers. The explicit main
    // queue and main-actor closures also handle framework notifications safely.
    private var observers: [NSObjectProtocol] = []

    private init() {
        foreground = UIApplication.shared.applicationState == .active
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in self?.resigned() }
            },
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in self?.activated() }
            },
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
                guard let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
                let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                Task { @MainActor [weak self] in self?.interruption(type: type, options: options) }
            }
        ]
    }

    /// Legacy sound preference remains the effects preference. A previously
    /// muted installation also starts with music muted until chosen explicitly.
    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: effectsKey) as? Bool ?? true }
        set {
            let wasMusicEnabled = musicEnabled
            if UserDefaults.standard.object(forKey: musicKey) == nil {
                UserDefaults.standard.set(wasMusicEnabled, forKey: musicKey)
            }
            UserDefaults.standard.set(newValue, forKey: effectsKey)
            if !newValue { stopEffects() }
        }
    }

    var musicEnabled: Bool {
        get { UserDefaults.standard.object(forKey: musicKey) as? Bool ?? enabled }
        set {
            UserDefaults.standard.set(newValue, forKey: musicKey)
            if newValue { refreshPlayback() }
            else { pauseTracks() }
        }
    }

    /// Called once by the real startup screen. Effects, not background
    /// music, control the short brand chime; a muted installation stays muted.
    func beginStartup() {
        mode = .startup
        refreshPlayback()
    }

    func beginMenu() {
        if mode != .menu {
            stopEffects()
            if let player = tracks[.gameplay] {
                player.stop()
                player.currentTime = 0
            }
        }
        mode = .menu
        refreshPlayback()
    }

    func stopMenu() {
        guard mode == .menu else { return }
        mode = .idle
        tracks[.menu]?.pause()
    }

    func beginGameplay() {
        if mode != .gameplay {
            stopEffects()
            tracks[.menu]?.pause()
        }
        mode = .gameplay
        refreshPlayback()
    }

    func pauseGameplay() {
        guard mode == .gameplay || mode == .pausedGameplay else { return }
        mode = .pausedGameplay
        stopEffects()
        pauseTracks()
    }

    func endGameplay() {
        // A disappearing game may report its exit *after* the menu has
        // appeared. Never stop the menu's music in that late callback.
        guard mode == .gameplay || mode == .pausedGameplay else { return }
        pauseGameplay()
        mode = .idle
        tracks[.gameplay]?.stop()
        tracks[.gameplay]?.currentTime = 0
    }

    private var canPlay: Bool {
        foreground && !interrupted && UIApplication.shared.applicationState == .active
    }

    private func resigned() {
        foreground = false
        pauseTracks()
        stopEffects()
    }

    private func activated() {
        foreground = true
        interrupted = false
        refreshPlayback()
    }

    private func interruption(type value: UInt, options: UInt) {
        guard let type = AVAudioSession.InterruptionType(rawValue: value) else { return }
        if type == .began {
            interrupted = true
            pauseTracks()
            stopEffects()
        } else if type == .ended {
            interrupted = !AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
            if !interrupted { refreshPlayback() }
        }
    }

    private func pauseTracks() {
        for player in tracks.values { player.pause() }
    }

    private func stopEffects() {
        lastCueTime.removeAll()
        for clip in clips.values {
            clip.stop()
            clip.currentTime = 0
        }
    }

    private func configureSession() {
        guard !configured else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        configured = true
    }

    private var desiredTrack: Track? {
        guard canPlay && musicEnabled else { return nil }
        switch mode {
        case .menu: return .menu
        case .gameplay: return .gameplay
        default: return nil
        }
    }

    private func refreshPlayback() {
        if canPlay && mode == .startup && !startupPlayed {
            startupPlayed = true
            play(.startup)
        }
        let requested = desiredTrack
        for (track, player) in tracks where track != requested { player.pause() }
        guard let track = requested else { return }
        configureSession()
        if let player = tracks[track] {
            if !player.isPlaying { player.play() }
            return
        }
        guard loading.insert(track).inserted else { return }
        // Synthesise off the main thread; a request can outlive the screen
        // that started it. Only the still-current track may begin playing.
        Task { [weak self] in
            let data = await Task.detached(priority: .utility) {
                switch track {
                case .menu: return BrandAudio.menuWave()
                case .gameplay: return GameAudio.musicWave()
                }
            }.value
            guard let self else { return }
            self.loading.remove(track)
            guard let player = try? AVAudioPlayer(data: data) else { return }
            player.numberOfLoops = -1
            player.volume = track == .menu ? 0.42 : 0.34
            player.prepareToPlay()
            self.tracks[track] = player
            if self.desiredTrack == track { player.play() }
        }
    }

    func play(_ cue: Cue) {
        guard canPlay, enabled,
              (cue == .startup ? mode == .startup : mode == .gameplay) else { return }
        // Fixed-step simulation can report several interactions inside one
        // display frame. Bound repeated cues so rapid inputs never create an
        // obnoxious stutter or a stack of identical players.
        let now = ProcessInfo.processInfo.systemUptime
        let spacing: TimeInterval
        switch cue {
        case .land, .jump, .pickup: spacing = 0.12
        case .fire: spacing = 0.46
        case .combo, .glide, .roll, .charge, .recharge: spacing = 0.24
        case .stomp, .damage, .death, .respawn, .shieldHit, .swap: spacing = 0.20
        case .upgrade, .finished, .completed, .startup: spacing = 0.42
        }
        if let previous = lastCueTime[cue], now - previous < spacing { return }
        // A major success/damage cue should remain clear if a small landing or
        // crystal cue is delivered during the same update.
        let major: [Cue] = [.damage, .death, .respawn, .shieldHit, .upgrade, .finished, .completed]
        // Fire is a meaningful accepted action. Let its short, headroom-
        // limited breath be heard even if the same shot earns a reward.
        if cue != .fire, !major.contains(cue), major.contains(where: { clips[$0]?.isPlaying == true }) { return }
        if major.contains(cue) {
            for item in clips.keys where item != cue && item != .fire { clips[item]?.stop() }
        }
        lastCueTime[cue] = now
        configureSession()
        if clips[cue] == nil {
            let tones: [(Double, Double)] = {
                switch cue {
                case .jump: return [(410, 0.045), (635, 0.080)]
                case .pickup: return [(700, 0.045), (960, 0.075)]
                case .charge: return [(175, 0.075), (118, 0.055)]
                case .fire: return [] // Dedicated original breath synthesis below.
                case .completed: return [(440, 0.075), (554, 0.070), (660, 0.105), (880, 0.200)]
                case .finished: return [(520, 0.090), (395, 0.130)]
                case .land: return [(148, 0.038), (112, 0.055)]
                case .stomp: return [(184, 0.052), (123, 0.078), (246, 0.040)]
                case .damage: return [(342, 0.075), (256, 0.080), (181, 0.120)]
                case .death: return [(440, 0.060), (294, 0.085), (196, 0.120)]
                case .respawn: return [(392, 0.055), (587, 0.075), (784, 0.115)]
                case .shieldHit: return [(932, 0.045), (622, 0.065), (415, 0.064)]
                case .upgrade: return [(523.25, 0.075), (659.25, 0.080), (783.99, 0.085), (1046.50, 0.170)]
                case .recharge: return [(587.33, 0.045), (880, 0.080)]
                case .swap: return [(440, 0.060), (659.25, 0.070), (554.37, 0.075)]
                case .combo: return [(660, 0.055), (825, 0.065)]
                case .glide: return [(493.88, 0.075), (739.99, 0.125)]
                case .roll: return [(165, 0.052), (220, 0.072), (330, 0.045)]
                case .startup: return []
                }
            }()
            let wave: Data
            switch cue {
            case .startup: wave = BrandAudio.startupWave()
            case .fire: wave = BrandAudio.fireWave()
            default: wave = Self.cueWave(tones)
            }
            clips[cue] = try? AVAudioPlayer(data: wave)
            switch cue {
            case .fire: clips[cue]?.volume = 0.88
            case .land: clips[cue]?.volume = 0.34
            case .combo, .glide, .roll, .charge, .recharge: clips[cue]?.volume = 0.65
            case .damage, .death, .respawn, .shieldHit, .stomp: clips[cue]?.volume = 0.80
            default: break
            }
            clips[cue]?.prepareToPlay()
        }
        clips[cue]?.currentTime = 0
        clips[cue]?.play()
    }

    /// Soft synthesized bell/pluck timbre, with a continuous attack/release
    /// envelope at every note; no harsh boundaries or clipping.
    private nonisolated static func cueWave(_ tones: [(Double, Double)]) -> Data {
        let rate: UInt32 = 22_050
        var pcm = Data()
        for (frequency, duration) in tones {
            let frames = Int(duration * Double(rate))
            for frame in 0..<frames {
                let t = Double(frame) / Double(rate)
                let attack = min(1, t / 0.004)
                let release = min(1, (duration - t) / 0.024)
                let phase = 2 * .pi * frequency * t
                let body = sin(phase) + sin(phase * 2) * 0.18 + sin(phase * 3) * 0.07
                append(Int16(body * attack * release * 4_300), to: &pcm)
            }
        }
        return wave(pcm, rate: rate)
    }

    /// An original 16-beat, 104 BPM instrumental loop. The gentle companion
    /// harmony leaves room for effects and is safe to mix with them. Tiny
    /// fades at both boundaries remove ticks when AVAudioPlayer loops.
    private nonisolated static func musicWave() -> Data {
        let rate: UInt32 = 22_050
        let beat = 60.0 / 104.0
        let duration = beat * 16
        // Purpose-composed motif; -1 means rest. MIDI pitches, not recordings.
        let melody = [69, -1, 72, 76, 74, -1, 71, 72, 67, 69, -1, 64, 65, 69, 71, -1,
                      72, -1, 76, 74, 71, -1, 69, 67, 65, -1, 69, 72, 71, 67, 69, -1]
        let roots = [45, 41, 48, 43]
        let chordIntervals = [[0, 3, 7], [0, 4, 7], [0, 4, 7], [0, 4, 7]]
        func frequency(_ midi: Int) -> Double {
            440 * pow(2, Double(midi - 69) / 12)
        }
        let leadFrequencies = melody.map { $0 < 0 ? 0 : frequency($0) }
        let bassFrequencies = roots.map(frequency)
        let chordFrequencies = roots.enumerated().map { index, root in
            chordIntervals[index].map { frequency(root + 12 + $0) }
        }
        var pcm = Data()
        let totalFrames = Int(duration * Double(rate))
        pcm.reserveCapacity(totalFrames * 2)
        for n in 0..<totalFrames {
            let time = Double(n) / Double(rate)
            let half = min(melody.count - 1, Int(time / (beat / 2)))
            let chord = min(roots.count - 1, Int(time / (beat * 4)))
            let leadTime = time - Double(half) * beat / 2
            let chordTime = time - Double(chord) * beat * 4
            let localBeat = time.truncatingRemainder(dividingBy: beat)
            let tail = min(1, max(0, (beat / 2 - leadTime) / 0.035))
            let leadEnvelope = min(1, leadTime / 0.012) * exp(-leadTime * 5) * tail
            let leadPhase = 2 * .pi * leadFrequencies[half] * leadTime
            var sample = (sin(leadPhase) + 0.12 * sin(leadPhase * 2)) * leadEnvelope * 2_200
            let bassEnvelope = min(1, localBeat / 0.024) *
                exp(-localBeat * 4.5) * min(1, max(0, (beat - localBeat) / 0.045))
            sample += sin(2 * .pi * bassFrequencies[chord] * localBeat) * bassEnvelope * 1_250
            let chordEnvelope = min(1, chordTime / 0.14) *
                min(1, max(0, (beat * 4 - chordTime) / 0.16))
            for f in chordFrequencies[chord] {
                sample += sin(2 * .pi * f * chordTime) * chordEnvelope * 260
            }
            let boundaryFade = min(1, time / 0.045) * min(1, max(0, (duration - time) / 0.045))
            append(Int16(clamping: Int(sample * boundaryFade)), to: &pcm)
        }
        return wave(pcm, rate: rate)
    }

    private nonisolated static func wave(_ pcm: Data, rate: UInt32) -> Data {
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

    private nonisolated static func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
}
