import Foundation

public struct Position: Equatable {
    public var x: Double
    public var y: Double

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }
}

public struct Platform: Equatable {
    public let x0: Double
    public let x1: Double
    public let y: Double
    public init(_ x0: Double, _ x1: Double, _ y: Double) {
        self.x0 = x0
        self.x1 = x1
        self.y = y
    }
}

/// A horizontally moving support, evaluated on the same fixed clock as the player.
/// Its initial rectangle remains the center of the oscillation.
public struct MovingPlatform {
    public let center: Platform
    public let travel: Double
    public let period: Double

    public init(center: Platform, travel: Double, period: Double) {
        precondition(travel >= 0 && period > 0)
        self.center = center
        self.travel = travel
        self.period = period
    }

    public func platform(at elapsed: Double) -> Platform {
        let delta = travel * sin((elapsed / period) * 2 * .pi)
        return Platform(center.x0 + delta, center.x1 + delta, center.y)
    }
}

public struct Level {
    public let terrain: [Platform]
    public let bridge: Platform
    public let button: Position
    public let plank: Position
    public let repair: Position
    public let destination: Position
    public let spawn: Position
    public let movingTerrain: [MovingPlatform]
    public let runSpeed: Double
    public let chaseSpeed: Double
    public let bonusButtons: [Position]

    public init(terrain: [Platform], bridge: Platform, button: Position, plank: Position,
                repair: Position, destination: Position, spawn: Position = Position(66, 30),
                movingTerrain: [MovingPlatform] = [], runSpeed: Double = 280, chaseSpeed: Double = 230,
                bonusButtons: [Position]? = nil) {
        self.terrain = terrain
        self.bridge = bridge
        self.button = button
        self.plank = plank
        self.repair = repair
        self.destination = destination
        self.spawn = spawn
        self.movingTerrain = movingTerrain
        self.runSpeed = runSpeed
        self.chaseSpeed = chaseSpeed
        self.bonusButtons = bonusButtons ?? Self.suggestedButtons(on: terrain, from: spawn, to: destination)
    }

    /// The bridge's story button and challenge markers remain separate objectives.
    public func collectibleButtons(for challenge: StoryRoomChallenge) -> [Position] {
        let reserved = [spawn, destination, button, plank, repair] + challenge.targets
        func overlaps(_ a: Position, _ b: Position) -> Bool {
            abs(a.x - b.x) < 60 && abs(a.y - b.y) < 46
        }
        return bonusButtons.reduce(into: []) { result, candidate in
            guard candidate.x.isFinite, candidate.y.isFinite,
                  candidate.x >= 19, candidate.x <= farEdge - 10,
                  !reserved.contains(where: { overlaps(candidate, $0) }),
                  !result.contains(where: { overlaps(candidate, $0) }) else { return }
            result.append(candidate)
        }
    }

    private static func suggestedButtons(on terrain: [Platform], from spawn: Position, to destination: Position) -> [Position] {
        let land = terrain.filter { $0.x1 - $0.x0 >= 80 }.sorted {
            $0.x0 == $1.x0 ? $0.y < $1.y : $0.x0 < $1.x0
        }
        let candidates = land.flatMap { platform -> [Position] in
            let width = platform.x1 - platform.x0
            let fractions = width >= 300 ? [0.30, 0.62] : [0.5]
            return fractions.map { Position(platform.x0 + width * $0, platform.y) }
        }.filter { $0.x > spawn.x + 80 && $0.x < destination.x - 70 }
            .sorted { $0.x < $1.x }
        guard candidates.count > 5 else { return candidates }
        return [0, candidates.count / 4, candidates.count / 2, candidates.count * 3 / 4, candidates.count - 1]
            .map { candidates[$0] }
    }

    public var farEdge: Double { max(destination.x + 140, terrain.map(\.x1).max() ?? 0) }

    public static let lostButton = Level(
        terrain: [
            Platform(0, 860, 30), Platform(980, 1200, 30),
            Platform(1200, 1420, 30), Platform(1540, 1800, 30),
            Platform(1910, 2440, 30),
            Platform(290, 420, 98), Platform(450, 590, 138)
        ],
        bridge: Platform(860, 980, 30),
        button: Position(190, 30), plank: Position(526, 138),
        repair: Position(824, 30), destination: Position(2300, 30)
    )
}

public enum Phase: Equatable {
    case intro, findButton, findPlank, repairBridge, escape, lost, finished
}

public enum RelayHero: String, Equatable {
    case rex, teddy
    public var other: RelayHero { self == .rex ? .teddy : .rex }
    public var jumpVelocity: Double { self == .teddy ? 545 : 488 }
}

public struct Controls {
    public var direction: Double
    public var jump: Bool
    public var interact: Bool
    public var allowExit: Bool
    public var airJump: Bool
    public var shield: Bool
    public var swapHero: Bool
    public var flame: Bool

    public init(direction: Double = 0, jump: Bool = false, interact: Bool = false,
                allowExit: Bool = true, airJump: Bool = false, shield: Bool = false, swapHero: Bool = false, flame: Bool = false) {
        self.direction = direction
        self.jump = jump
        self.interact = interact
        self.allowExit = allowExit
        self.airJump = airJump
        self.shield = shield
        self.swapHero = swapHero
        self.flame = flame
    }
}

public struct Adventure {
    public let level: Level
    public let challenge: StoryRoomChallenge
    public private(set) var completedTargets = 0
    public private(set) var cargoPositions: [Position] = []
    public private(set) var cargoCompleted: Set<Int> = []
    public private(set) var activeHero: RelayHero = .rex
    public var canSwapHero: Bool { !challenge.isBridgeRepair }
    public var expectedRelayHero: RelayHero? {
        let gates = challenge.relayGates
        guard gates.indices.contains(completedTargets) else { return nil }
        return gates[completedTargets].hero
    }
    public private(set) var rodeMovingSupport = false
    public var crossingOpen: Bool {
        switch challenge {
        case .bridgeRepair: return phase == .escape || phase == .finished
        case .switches(let targets): return completedTargets == targets.count
        case .relay(let gates), .guardian(let gates, _): return completedTargets == gates.count
        case .cargo(let stations): return cargoCompleted.count == stations.count
        default: return false
        }
    }

    public var targets: [Position] { challenge.targets }
    public private(set) var phase: Phase = .intro
    public private(set) var position = Position(66, 30)
    public private(set) var facing = 1.0
    public private(set) var collapseX: Double = 810
    public private(set) var grounded = true
    public private(set) var elapsed = 0.0
    /// Includes time spent in all attempts within this room. The caller stops
    /// ticking when paused or backgrounded, and results/intro never add time.
    public private(set) var activePlayTime: Double = 0
    public let bonusButtons: [Position]
    public private(set) var collectedButtonIndices: Set<Int> = []
    public private(set) var didAirJump = false
    public private(set) var didConsumeShield = false
    private var movingSupport: Int?
    private var shieldedSentryIndex: Int?
    private var velocityY = 0.0
    private var jumpBuffer = 0.0
    private var groundGrace = 0.0

    public init(level: Level = .lostButton, challenge: StoryRoomChallenge = .bridgeRepair) {
        self.level = level
        self.challenge = challenge
        self.bonusButtons = level.collectibleButtons(for: challenge)
        cargoPositions = challenge.cargoStations.map(\.origin)
        position = level.spawn
        collapseX = level.repair.x - 90
    }

    public mutating func start() {
        guard phase == .intro else { return }
        phase = challenge.openingPhase
    }

    public mutating func retry() {
        guard phase == .lost else { return }
        position = level.spawn
        elapsed = 0
        collectedButtonIndices.removeAll()
        resetMotion()
        completedTargets = 0
        cargoPositions = challenge.cargoStations.map(\.origin)
        cargoCompleted.removeAll()
        activeHero = .rex
        rodeMovingSupport = false
        phase = challenge.openingPhase
    }

    private mutating func resetMotion() {
        grounded = true
        facing = 1
        velocityY = 0
        jumpBuffer = 0
        groundGrace = 0
        collapseX = level.repair.x - 90
        movingSupport = nil
        shieldedSentryIndex = nil
        didAirJump = false
        didConsumeShield = false
    }

    // The presentation drives this at a fixed interval; the cap prevents a frame
    // stall from stepping through platforms or creating an unfair jump in time.
    public mutating func step(_ elapsed: Double, input: Controls) {
        didAirJump = false
        didConsumeShield = false
        guard phase != .intro, phase != .lost, phase != .finished,
              elapsed.isFinite, elapsed > 0 else { return }
        let dt = min(elapsed, 1.0 / 30.0)
        let previousClock = self.elapsed
        self.elapsed += dt
        activePlayTime += dt
        var carry = 0.0
        if let support = movingSupport, grounded {
            let ferry = level.movingTerrain[support]
            carry = ferry.platform(at: self.elapsed).x0 - ferry.platform(at: previousClock).x0
        }
        if input.swapHero, canSwapHero, grounded { activeHero = activeHero.other }
        let dir = input.direction.isFinite ? max(-1, min(1, input.direction)) : 0
        if input.jump { jumpBuffer = 0.13 } else { jumpBuffer = max(0, jumpBuffer - dt) }
        groundGrace = grounded ? 0.10 : max(0, groundGrace - dt)
        if jumpBuffer > 0, groundGrace > 0 {
            velocityY = activeHero.jumpVelocity
            grounded = false
            groundGrace = 0
            jumpBuffer = 0
        } else if input.jump, input.airJump, !grounded {
            velocityY = 460
            jumpBuffer = 0
            didAirJump = true
        }

        let escaping = phase == .escape
        let motion = escaping ? 1.0 : dir
        if motion != 0 { facing = motion > 0 ? 1 : -1 }
        let advance = motion * (escaping ? level.runSpeed : 210) * dt + carry
        // Don't let a single horizontal frame skip over key pickups; fixed steps
        // make these small contact windows predictable.
        var nextX = max(19, min(level.farEdge - 10, position.x + advance))
        if grounded, motion != 0, challenge.isCargo {
            nextX = pushCargo(proposedX: nextX, direction: motion, dt: dt)
        }
        velocityY -= 1050 * dt
        let oldY = position.y
        let nextY = oldY + velocityY * dt
        position = Position(nextX, nextY)
        grounded = false
        movingSupport = nil
        if velocityY <= 0 {
            let supports = crossingOpen ? level.terrain + [level.bridge] : level.terrain
            let floor = supports.filter {
                nextX >= $0.x0 && nextX <= $0.x1 && oldY >= $0.y && nextY <= $0.y
            }.max(by: { $0.y < $1.y })
            var landingY = floor?.y ?? -Double.infinity
            for (index, moving) in level.movingTerrain.enumerated() {
                let ferry = moving.platform(at: self.elapsed)
                if nextX >= ferry.x0, nextX <= ferry.x1, oldY >= ferry.y,
                   nextY <= ferry.y, ferry.y > landingY {
                    landingY = ferry.y
                    movingSupport = index
                }
            }
            if landingY.isFinite {
                position.y = landingY
                velocityY = 0
                grounded = true
                if movingSupport != nil { rodeMovingSupport = true }
            }
        }

        for (index, button) in bonusButtons.enumerated() where !collectedButtonIndices.contains(index) {
            if near(button, x: 24, y: 31) { collectedButtonIndices.insert(index) }
        }

        if !challenge.isBridgeRepair {
            let lanes = challenge.sentryLanes
            if let index = shieldedSentryIndex,
               !lanes.indices.contains(index) || !(lanes[index].start...lanes[index].end).contains(position.x) {
                shieldedSentryIndex = nil
            }
            if let hit = lanes.indices.first(where: { $0 != shieldedSentryIndex && lanes[$0].hits(position, at: self.elapsed) }) {
                if input.shield {
                    didConsumeShield = true
                    shieldedSentryIndex = hit
                } else {
                    phase = .lost
                    return
                }
            }
            stepChallenge(input)
            if position.y < -130, phase != .finished { phase = .lost }
            return
        }

        switch phase {
        case .findButton where near(level.button, x: 32, y: 33):
            phase = .findPlank
        case .findPlank where near(level.plank, x: 28, y: 32):
            phase = .repairBridge
        case .repairBridge where input.interact && near(level.repair, x: 45, y: 36):
            phase = .escape
            collapseX = level.repair.x - 90
        case .escape:
            collapseX += level.chaseSpeed * dt
            if input.allowExit, near(level.destination, x: 45, y: 80) { phase = .finished }
            else if position.x < collapseX {
                if input.shield, position.y >= -130 {
                    // This item only absorbs the pursuing collapse, never a pit.
                    collapseX = position.x - 130
                    didConsumeShield = true
                } else {
                    phase = .lost
                }
            }
        default: break
        }
        if position.y < -130, phase != .finished { phase = .lost }
    }

    private mutating func pushCargo(proposedX: Double, direction: Double, dt: Double) -> Double {
        let stations = challenge.cargoStations
        for index in stations.indices where !cargoCompleted.contains(index) {
            let crate = cargoPositions[index]
            guard abs(position.y - crate.y) <= 5 else { continue }
            let sign = direction > 0 ? 1.0 : -1.0
            let distanceFromFace = (crate.x - position.x) * sign
            guard distanceFromFace >= 0, distanceFromFace <= 33,
                  (crate.x - proposedX) * sign <= 27 else { continue }
            // Teddy is agile, but the heavy counterweight needs Rex.
            if activeHero != .rex { return cargoPositions[index].x - sign * 29 }
            let station = stations[index]
            let proposedCrate = crate.x + 132 * sign * dt
            let shifted = max(station.minX, min(station.maxX, proposedCrate))
            // Snap the matching crate onto its plate, then keep it settled.
            if abs(shifted - station.plate.x) <= 11 {
                cargoPositions[index] = station.plate
                cargoCompleted.insert(index)
                completedTargets = cargoCompleted.count
            } else {
                cargoPositions[index].x = shifted
            }
            return max(19, min(level.farEdge - 10, cargoPositions[index].x - sign * 29))
        }
        return proposedX
    }

    private mutating func stepChallenge(_ input: Controls) {
        switch challenge {
        case .clues(let clues):
            if completedTargets < clues.count,
               near(clues[completedTargets], x: 25, y: 26) { completedTargets += 1 }
            if input.allowExit, completedTargets == clues.count, near(level.destination, x: 42, y: 50) {
                phase = .finished
            }
        case .ferry:
            if input.allowExit, rodeMovingSupport, near(level.destination, x: 42, y: 48) { phase = .finished }
        case .switches(let switches):
            if input.interact, completedTargets < switches.count,
               near(switches[completedTargets], x: 42, y: 35) { completedTargets += 1 }
            if input.allowExit, crossingOpen, near(level.destination, x: 45, y: 42) { phase = .finished }
        case .relay(let gates), .guardian(let gates, _):
            if grounded, gates.indices.contains(completedTargets),
               let hero = expectedRelayHero, hero == activeHero {
                let gate = gates[completedTargets]
                let forward = (gate.position.x - position.x) * facing
                let activated = gate.requiresFlame
                    ? input.flame && forward >= 19 && forward <= StoryFireState.reach + 19 && abs(position.y - gate.position.y) <= 18
                    : input.interact && near(gate.position, x: 42, y: 35)
                if activated { completedTargets += 1 }
            }
            if input.allowExit, crossingOpen, near(level.destination, x: 45, y: 42) { phase = .finished }
        case .cargo:
            if input.allowExit, crossingOpen, near(level.destination, x: 45, y: 42) { phase = .finished }
        case .sentries:
            if input.allowExit, near(level.destination, x: 45, y: 42) { phase = .finished }
        case .bridgeRepair:
            break
        }
    }

    private func near(_ other: Position, x: Double, y: Double) -> Bool {
        abs(position.x - other.x) <= x && abs(position.y - other.y) <= y
    }
}
