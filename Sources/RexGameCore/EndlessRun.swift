import Foundation

public enum RunCharacter: String, CaseIterable {
    case rex, teddy
}

public struct RunSegment: Equatable {
    public let index: Int
    public let start: Double
    public let end: Double
    public let gap: Double
    public let bonusX: Double

    public var landingEnd: Double { end - gap }
}

/// Stateless, seeded segments; the caller only needs the immediate neighbors.
/// Platforms are always at the same height. Default jump coverage exceeds the
/// largest gap at the minimum running speed, with ample runway for the next jump.
public struct RunCourse {
    public static let length = 420.0
    public static let maximumGap = 112.0
    public let seed: UInt64

    public init(seed: UInt64) { self.seed = seed }

    public func segment(at index: Int) -> RunSegment {
        let i = max(0, index)
        let start = Double(i) * Self.length
        let hash = Self.mix(seed &+ (UInt64(i) &* 0x9E37_79B9_7F4A_7C15))
        // The first segment is an uninterrupted introduction, every time.
        let gap = i == 0 ? 0 : Double(68 + hash % 45)
        return RunSegment(index: i, start: start, end: start + Self.length,
                          gap: gap, bonusX: start + 125 + Double((hash >> 9) % 76))
    }

    public func segment(containing x: Double) -> RunSegment {
        guard x.isFinite, x > 0 else { return segment(at: 0) }
        let index = min(floor(x / Self.length), Double(Int.max / 2))
        return segment(at: Int(index))
    }

    private static func mix(_ value: UInt64) -> UInt64 {
        var x = value
        x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
        x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
        return x ^ (x >> 31)
    }
}

public enum EndlessPhase: Equatable {
    case ready, running, finished
}

public struct EndlessRun {
    public static let floor = 30.0
    public static let initialSpeed = 222.0
    public static let maximumSpeed = 430.0
    public static let jumpSpeed = 488.0
    public static let gravity = 1_050.0

    public let course: RunCourse
    public let character: RunCharacter
    public private(set) var phase = EndlessPhase.ready
    public private(set) var position = Position(66, EndlessRun.floor)
    public private(set) var grounded = true
    public private(set) var pickups = 0
    public private(set) var lastPickupIndex: Int?
    private var speedY = 0.0
    private var jumpBuffer = 0.0
    private var groundGrace = 0.0

    public init(character: RunCharacter, seed: UInt64) {
        self.character = character
        self.course = RunCourse(seed: seed)
    }

    public var distance: Double { max(0, position.x - 66) }
    public var speed: Double { min(Self.maximumSpeed, Self.initialSpeed + distance / 85) }
    public var score: Int { Int(distance / 12) + pickups * 25 }

    public mutating func start() {
        guard phase == .ready else { return }
        phase = .running
    }

    public mutating func retry(seed: UInt64? = nil) {
        guard phase == .finished else { return }
        self = EndlessRun(character: character, seed: seed ?? course.seed)
        start()
    }

    public mutating func tick(_ elapsed: Double, jump: Bool = false) {
        guard phase == .running, elapsed.isFinite, elapsed > 0 else { return }
        let dt = min(1.0 / 30.0, elapsed)
        groundGrace = grounded ? 0.10 : max(0, groundGrace - dt)
        jumpBuffer = jump ? 0.13 : max(0, jumpBuffer - dt)
        if groundGrace > 0 && jumpBuffer > 0 {
            speedY = Self.jumpSpeed
            groundGrace = 0
            jumpBuffer = 0
        }
        let oldY = position.y
        position.x += speed * dt
        speedY -= Self.gravity * dt
        position.y += speedY * dt
        grounded = false
        let segment = course.segment(containing: position.x)
        let supported = position.x <= segment.landingEnd
        if supported && speedY <= 0 && oldY >= Self.floor && position.y <= Self.floor {
            position.y = Self.floor
            speedY = 0
            grounded = true
        }

        if position.y < -130 {
            phase = .finished
        } else if lastPickupIndex != segment.index, abs(segment.bonusX - position.x) <= 18,
                  abs(position.y - 76) <= 27 {
            pickups += 1
            lastPickupIndex = segment.index
        }
    }
}

public protocol EndlessRecording {
    func best(for character: RunCharacter) -> Int
    @discardableResult func record(_ score: Int, for character: RunCharacter) -> Int
}

/// No names, network, identifiers, or ranking. A record belongs only to this
/// local install and character, and cannot overwrite a higher previous result.
public final class EndlessRecordStore: EndlessRecording {
    private let defaults: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func best(for character: RunCharacter) -> Int {
        max(0, defaults.integer(forKey: key(character)))
    }

    @discardableResult
    public func record(_ score: Int, for character: RunCharacter) -> Int {
        let bestScore = best(for: character)
        guard score > bestScore else { return bestScore }
        defaults.set(score, forKey: key(character))
        return score
    }

    private func key(_ character: RunCharacter) -> String { "endless.best.v1." + character.rawValue }
}
