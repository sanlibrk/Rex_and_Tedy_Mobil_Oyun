import Foundation

public enum RunCharacter: String, CaseIterable {
    case rex, teddy
}

public enum RunObstacleKind: Int, CaseIterable {
    case jumpBlock, lowBeam, tallGate, wideBlock, sweeper

    public var height: Double {
        switch self {
        case .jumpBlock: return 42
        case .lowBeam: return 52
        case .tallGate: return 96
        case .wideBlock: return 58
        case .sweeper: return 72
        }
    }

    public var points: Int {
        switch self {
        case .jumpBlock: return 25
        case .lowBeam: return 30
        case .tallGate: return 45
        case .wideBlock: return 40
        case .sweeper: return 45
        }
    }
}

public enum RunZone: Int, CaseIterable {
    case toyRoom, pillowForest, nightStation

    public static func at(segment: Int) -> Self {
        allCases[(max(0, segment) / 8) % allCases.count]
    }
}

public enum RunPickupKind: Int, CaseIterable {
    case ground, aerial, high

    public var height: Double {
        switch self {
        case .ground: return EndlessRun.floor + 8
        case .aerial: return EndlessRun.floor + 60
        case .high: return EndlessRun.floor + 100
        }
    }

    public var points: Int { self == .high ? 60 : self == .aerial ? 40 : 20 }
    public var charge: Int { self == .high ? 2 : 1 }
}

public struct RunObstacle: Equatable {
    public let kind: RunObstacleKind
    public let x: Double
    public let width: Double

    /// Sweeper rises and falls in a deterministic phase. The render and
    /// collision paths use this exact same clearance.
    public func clearance(at distance: Double) -> Double {
        guard kind == .sweeper else { return kind.height }
        return kind.height + sin(distance / 54 + x / 320) * 14
    }
}

public struct RunSegment: Equatable {
    public let index: Int
    public let start: Double
    public let end: Double
    public let gap: Double
    public let bonusX: Double
    public let pickupKind: RunPickupKind
    public let obstacle: RunObstacle?

    public var landingEnd: Double { end - gap }
    public var zone: RunZone { RunZone.at(segment: index) }
    public var bonusY: Double { pickupKind.height }
}

/// Seeded encounter *phrases*, not a fixed gap/recovery/gate cycle.
/// Each phrase ends on solid ground; pits are followed by a safe landing
/// segment. Difficulty adds dense mixed encounters only after the tutorial.
public struct RunCourse {
    public static let length = 420.0
    public static let maximumGap = 132.0
    public let seed: UInt64

    public init(seed: UInt64) { self.seed = seed }

    private enum Beat: Equatable { case rest, pit, hurdle, slide, gate, wide, choice }

    private static let warmup: [[Beat]] = [
        [.rest, .pit, .rest, .hurdle, .rest],
        [.slide, .rest, .gate, .rest, .rest]
    ]
    private static let phrases: [[Beat]] = [
        [.pit, .rest, .hurdle, .slide, .rest],
        [.wide, .rest, .gate, .rest, .rest],
        [.choice, .pit, .rest, .hurdle, .rest],
        [.gate, .rest, .pit, .rest, .rest],
        [.hurdle, .slide, .pit, .rest, .rest],
        [.slide, .pit, .rest, .choice, .rest],
        [.wide, .slide, .rest, .choice, .rest],
        [.choice, .rest, .wide, .pit, .rest],
        [.gate, .rest, .choice, .rest, .rest],
        [.wide, .pit, .rest, .choice, .rest],
        [.hurdle, .rest, .wide, .slide, .rest],
        [.choice, .rest, .hurdle, .pit, .rest]
    ]

    private static let earlyPools = [[0, 2, 4, 6, 8, 10], [1, 3, 5, 7, 9, 11]]
    private static let latePools = [[0, 2, 4, 6, 10], [5, 7, 9, 11]]

    public func segment(at index: Int) -> RunSegment {
        let i = max(0, index)
        let start = Double(i) * Self.length
        let hash = Self.mix(seed &+ (UInt64(i) &* 0x9E37_79B9_7F4A_7C15))
        let phrase = i / 5
        let phraseHash = Self.mix(seed &+ (UInt64(phrase) &* 0xD6E8_FEB8_6659_FD93))
        let beat: Beat
        if phrase < Self.warmup.count {
            beat = Self.warmup[phrase][i % 5]
        } else {
            // Consecutive phrases traverse different entries, with a seeded
            // offset and independent geometry/pickup heights.
            let parity = phrase % 2
            // After the introductory distance, favour multi-obstacle
            // phrases while retaining their breathing/landing space.
            let pool = phrase < 6 ? Self.earlyPools[parity] : Self.latePools[parity]
            let choice = pool[Int(phraseHash % UInt64(pool.count))]
            beat = Self.phrases[choice][i % 5]
        }
        let gap = beat == .pit ? Double(72 + min(15, phrase) * 2 + Int(hash % 31)) : 0
        let kind: RunObstacleKind?
        switch beat {
        case .hurdle: kind = .jumpBlock
        case .slide: kind = .lowBeam
        case .gate: kind = .tallGate
        case .wide: kind = .wideBlock
        case .choice: kind = .sweeper
        case .rest, .pit: kind = nil
        }
        let obstacle = kind.map { k in
            let width = Double((k == .wideBlock ? 54 : 26) + min(12, phrase / 2) + Int((hash >> 24) % 9))
            return RunObstacle(kind: k, x: start + 197 + Double((hash >> 32) % 33), width: width)
        }
        // Pickups deliberately advertise a route: ground is safe, aerial
        // rewards a jump, and the rarer high crystal rewards precision/glide.
        let pickupKind: RunPickupKind
        if i == 0 || beat == .rest || beat == .slide { pickupKind = .ground }
        else if beat == .gate || beat == .choice { pickupKind = phrase > 2 ? .high : .aerial }
        else { pickupKind = (phrase > 2 && (phraseHash &+ UInt64(i % 5)) % 4 == 0) ? .high : .aerial }
        let bonusX = obstacle?.x ?? (gap > 0 ? start + Self.length - gap + 20 : start + 155 + Double((hash >> 9) % 30))
        return RunSegment(index: i, start: start, end: start + Self.length,
                          gap: gap, bonusX: bonusX, pickupKind: pickupKind, obstacle: obstacle)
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

public enum RunFeedback: Equatable {
    case none, crystal, chain, heart, shield, shieldSpent, damage
}

public struct EndlessRun {
    public static let floor = 30.0
    public static let initialSpeed = 222.0
    public static let maximumSpeed = 430.0
    public static let jumpSpeed = 488.0
    public static let gravity = 1_050.0
    public static let maximumHearts = 3
    public static let energyTarget = 8

    public let course: RunCourse
    public let character: RunCharacter
    public private(set) var phase = EndlessPhase.ready
    public private(set) var position = Position(66, EndlessRun.floor)
    public private(set) var grounded = true
    public private(set) var pickups = 0
    public private(set) var lastPickupIndex: Int?
    public private(set) var clearedGateIndex: Int?
    public private(set) var lastClearedHazard: Int?
    public private(set) var skillTime = 0.0
    public private(set) var skillCooldown = 0.0
    public private(set) var glideTime = 0.0
    public private(set) var hearts = EndlessRun.maximumHearts
    public private(set) var energy = 0
    public private(set) var shield = false
    public private(set) var combo = 0
    public private(set) var bestCombo = 0
    public private(set) var clearedHazards = 0
    public private(set) var feedback = RunFeedback.none
    public private(set) var feedbackSerial = 0
    public private(set) var recoveryTime = 0.0
    /// Exact impact before a recovery moves the avatar forward.
    public private(set) var lastImpact: Position?
    public private(set) var distance = 0.0
    public var skillActive: Bool { skillTime > 0 && grounded }
    public var canUseSkill: Bool {
        skillCooldown == 0 && (grounded || (character == .teddy && !glideUsed))
    }
    public var jumpVelocity: Double { character == .teddy ? 530 : Self.jumpSpeed }
    public var multiplier: Int { min(5, 1 + combo / 3) }
    private var glideUsed = false
    private var speedY = 0.0
    private var jumpBuffer = 0.0
    private var groundGrace = 0.0
    private var bonusPoints = 0
    private var lastLandingPit: Int?

    public init(character: RunCharacter, seed: UInt64) {
        self.character = character
        self.course = RunCourse(seed: seed)
    }

    public var speed: Double { min(Self.maximumSpeed, Self.initialSpeed + distance / 75) }
    public var score: Int { Int(distance / 12) + bonusPoints }

    public mutating func start() {
        guard phase == .ready else { return }
        phase = .running
    }

    public mutating func retry(seed: UInt64? = nil) {
        guard phase == .finished else { return }
        self = EndlessRun(character: character, seed: seed ?? course.seed)
        start()
    }

    public mutating func tick(_ elapsed: Double, jump: Bool = false, skill: Bool = false) {
        guard phase == .running, elapsed.isFinite, elapsed > 0 else { return }
        let dt = min(1.0 / 30.0, elapsed)
        skillTime = max(0, skillTime - dt)
        glideTime = max(0, glideTime - dt)
        recoveryTime = max(0, recoveryTime - dt)
        skillCooldown = max(0, skillCooldown - dt)
        if skill && canUseSkill {
            if grounded {
                skillTime = character == .rex ? 0.74 : 0.70
                skillCooldown = character == .rex ? 1.12 : 0.88
            } else if character == .teddy && !glideUsed {
                glideTime = 0.32
                glideUsed = true
                skillCooldown = 0.88
            }
        }
        groundGrace = grounded ? 0.10 : max(0, groundGrace - dt)
        jumpBuffer = jump ? 0.13 : max(0, jumpBuffer - dt)
        if groundGrace > 0 && jumpBuffer > 0 {
            speedY = jumpVelocity
            skillTime = 0
            groundGrace = 0
            jumpBuffer = 0
        }
        let oldY = position.y
        let oldX = position.x
        let step = speed * dt
        position.x += step
        distance += step
        let gliding = glideTime > 0 && speedY < 0
        speedY -= Self.gravity * dt * (gliding ? 0.18 : 1)
        if gliding { speedY = max(speedY, -95) }
        position.y += speedY * dt
        grounded = false
        let segment = course.segment(containing: position.x)
        let supported = position.x <= segment.landingEnd
        if supported && speedY <= 0 && oldY >= Self.floor && position.y <= Self.floor {
            position.y = Self.floor
            speedY = 0
            grounded = true
            glideUsed = false
            glideTime = 0
        }

        if let obstacle = segment.obstacle {
            let edge = obstacle.width / 2 + 12
            if abs(obstacle.x - position.x) <= edge, clearedGateIndex != segment.index {
                let raised = position.y - Self.floor
                var safe = false
                switch obstacle.kind {
                case .jumpBlock:
                    safe = raised >= obstacle.kind.height || (character == .rex && skillActive)
                case .wideBlock:
                    safe = raised >= obstacle.kind.height
                case .lowBeam:
                    safe = skillActive
                case .tallGate:
                    safe = (character == .rex && skillActive) || (character == .teddy && raised >= obstacle.kind.height)
                case .sweeper:
                    // A choice: duck beneath the moving beam or clear the
                    // crown to reach a valuable high crystal.
                    safe = skillActive || raised >= obstacle.clearance(at: distance)
                }
                if !safe {
                    loseHeart(in: segment)
                    return
                }
                if character == .rex && skillActive &&
                    (obstacle.kind == .tallGate || obstacle.kind == .jumpBlock) {
                    clearedGateIndex = segment.index
                }
            }
            if oldX <= obstacle.x + edge && position.x > obstacle.x + edge,
               lastClearedHazard != segment.index {
                lastClearedHazard = segment.index
                rewardHazard(obstacle.kind.points)
            }
        }

        if position.y < -130 {
            // A pit belongs to the preceding segment when the avatar has
            // crossed its edge in midair.
            let prior = course.segment(at: max(0, segment.index - 1))
            let pit = prior.gap > 0 && position.x - segment.start < 120 ? prior : segment
            loseHeart(in: pit)
            // Never move backwards on a recovery if the fall crossed a seam.
            if position.x <= oldX { position.x = segment.end + 8 }
            return
        }

        if grounded, segment.index > 0, lastLandingPit != segment.index - 1 {
            let prior = course.segment(at: segment.index - 1)
            if prior.gap > 0 {
                lastLandingPit = prior.index
                rewardHazard(35)
            }
        }
        let chargeReleasesCrystal = character == .rex &&
            segment.obstacle?.kind == .tallGate && clearedGateIndex == segment.index
        if lastPickupIndex != segment.index, abs(segment.bonusX - position.x) <= 22,
           abs(position.y - segment.bonusY) <= 30 || chargeReleasesCrystal {
            pickups += 1
            lastPickupIndex = segment.index
            bonusPoints += segment.pickupKind.points * multiplier
            energy += segment.pickupKind.charge
            report(.crystal)
            if energy >= Self.energyTarget {
                energy -= Self.energyTarget
                if hearts < Self.maximumHearts {
                    hearts += 1
                    report(.heart)
                } else if !shield {
                    shield = true
                    report(.shield)
                } else {
                    bonusPoints += 120
                    report(.chain)
                }
            }
        }
    }

    private mutating func rewardHazard(_ points: Int) {
        combo += 1
        bestCombo = max(bestCombo, combo)
        clearedHazards += 1
        bonusPoints += points * multiplier
        report(.chain)
    }

    private mutating func loseHeart(in segment: RunSegment) {
        lastImpact = position
        if shield {
            shield = false
            report(.shieldSpent)
        } else {
            hearts -= 1
            report(.damage)
        }
        combo = 0
        guard hearts > 0 else { phase = .finished; return }
        // A failed encounter earns no clear, pickup or distance for the
        // skipped stretch. Respawn on its next visible safe landing.
        let next = course.segment(at: segment.index + 1)
        position = Position(max(position.x + 1, next.start + 8), Self.floor)
        speedY = 0
        grounded = true
        jumpBuffer = 0
        groundGrace = 0
        glideUsed = false
        glideTime = 0
        skillTime = 0
        skillCooldown = 0
        recoveryTime = 0.55
        lastPickupIndex = segment.index
        lastClearedHazard = segment.index
        if segment.gap > 0 { lastLandingPit = segment.index }
    }

    private mutating func report(_ new: RunFeedback) {
        feedback = new
        feedbackSerial += 1
    }
}

public protocol EndlessRecording {
    func best(for character: RunCharacter) -> Int
    func bestDate(for character: RunCharacter) -> Date?
    @discardableResult func record(_ score: Int, for character: RunCharacter) -> Int
}

/// No names, network, identifiers, or ranking. A record belongs only to this
/// local install and character, and cannot overwrite a higher previous result.
public final class EndlessRecordStore: EndlessRecording {
    private let defaults: UserDefaults
    private let now: () -> Date
    public init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
    }

    public func best(for character: RunCharacter) -> Int {
        // The previous app stored just an integer. Preserve it rather than
        // resetting the record or inventing a date for an old achievement.
        if let entry = defaults.dictionary(forKey: key(character)) {
            return max(0, entry["score"] as? Int ?? 0)
        }
        return max(0, defaults.integer(forKey: key(character)))
    }

    public func bestDate(for character: RunCharacter) -> Date? {
        guard best(for: character) > 0 else { return nil }
        return defaults.dictionary(forKey: key(character))?["date"] as? Date
    }

    @discardableResult
    public func record(_ score: Int, for character: RunCharacter) -> Int {
        let bestScore = best(for: character)
        guard score > bestScore else { return bestScore }
        // Persist score and timestamp together, only for a strict improvement.
        let entry: [String: Any] = ["score": score, "date": now()]
        defaults.set(entry, forKey: key(character))
        return score
    }

    private func key(_ character: RunCharacter) -> String { "endless.best.v2." + character.rawValue }
}


// Track from the live score, not an exit or result-screen lifecycle event.
// Retrying never clears a record, and the store keeps the two heroes separate.
public struct EndlessBestScore {
    public let character: RunCharacter
    public private(set) var best: Int
    private let store: EndlessRecording
    public var bestDate: Date? { store.bestDate(for: character) }

    public init(character: RunCharacter, store: EndlessRecording) {
        self.character = character
        self.store = store
        best = store.best(for: character)
    }

    @discardableResult public mutating func observe(_ points: Int) -> Int {
        guard points > best else { return best }
        best = store.record(points, for: character)
        return best
    }
}
