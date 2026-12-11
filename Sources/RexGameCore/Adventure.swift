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

    public init(terrain: [Platform], bridge: Platform, button: Position, plank: Position,
                repair: Position, destination: Position, spawn: Position = Position(66, 30),
                movingTerrain: [MovingPlatform] = [], runSpeed: Double = 280, chaseSpeed: Double = 230) {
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

public struct Controls {
    public var direction: Double
    public var jump: Bool
    public var interact: Bool

    public init(direction: Double = 0, jump: Bool = false, interact: Bool = false) {
        self.direction = direction
        self.jump = jump
        self.interact = interact
    }
}

public struct Adventure {
    public let level: Level
    public let challenge: StoryRoomChallenge
    public private(set) var completedTargets = 0
    public private(set) var rodeMovingSupport = false
    public var crossingOpen: Bool {
        switch challenge {
        case .bridgeRepair: return phase == .escape || phase == .finished
        case .switches(let targets): return completedTargets == targets.count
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
    private var movingSupport: Int?
    private var velocityY = 0.0
    private var jumpBuffer = 0.0
    private var groundGrace = 0.0
    private var reachedRepair = false

    public init(level: Level = .lostButton, challenge: StoryRoomChallenge = .bridgeRepair) {
        self.level = level
        self.challenge = challenge
        position = level.spawn
        collapseX = level.repair.x - 90
    }

    public mutating func start() {
        guard phase == .intro else { return }
        phase = challenge.openingPhase
    }

    // Free retry remains available regardless of any optional reward capability.
    public mutating func retry() {
        guard phase == .lost else { return }
        position = level.spawn
        elapsed = 0
        resetMotion()
        reachedRepair = false
        completedTargets = 0
        rodeMovingSupport = false
        phase = challenge.openingPhase
    }

    // Wired only once an eligible, explicit reward path is configured by the app.
    mutating func resumeFromRepair() -> Bool {
        guard phase == .lost, reachedRepair, challenge.isBridgeRepair else { return false }
        position = Position(level.repair.x, level.repair.y)
        resetMotion()
        phase = .escape
        return true
    }

    private mutating func resetMotion() {
        grounded = true
        facing = 1
        velocityY = 0
        jumpBuffer = 0
        groundGrace = 0
        collapseX = level.repair.x - 90
        movingSupport = nil
    }

    // The presentation drives this at a fixed interval; the cap prevents a frame
    // stall from stepping through platforms or creating an unfair jump in time.
    public mutating func step(_ elapsed: Double, input: Controls) {
        guard phase != .intro, phase != .lost, phase != .finished,
              elapsed.isFinite, elapsed > 0 else { return }
        let dt = min(elapsed, 1.0 / 30.0)
        let previousClock = self.elapsed
        self.elapsed += dt
        var carry = 0.0
        if let support = movingSupport, grounded {
            let ferry = level.movingTerrain[support]
            carry = ferry.platform(at: self.elapsed).x0 - ferry.platform(at: previousClock).x0
        }
        let dir = input.direction.isFinite ? max(-1, min(1, input.direction)) : 0
        if input.jump { jumpBuffer = 0.13 } else { jumpBuffer = max(0, jumpBuffer - dt) }
        groundGrace = grounded ? 0.10 : max(0, groundGrace - dt)
        if jumpBuffer > 0, groundGrace > 0 {
            velocityY = 488
            grounded = false
            groundGrace = 0
            jumpBuffer = 0
        }

        let escaping = phase == .escape
        let motion = escaping ? 1.0 : dir
        if motion != 0 { facing = motion > 0 ? 1 : -1 }
        let advance = motion * (escaping ? level.runSpeed : 210) * dt + carry
        // Don't let a single horizontal frame skip over key pickups; fixed steps
        // make these small contact windows predictable.
        let nextX = max(19, min(level.farEdge - 10, position.x + advance))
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

        if !challenge.isBridgeRepair {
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
            reachedRepair = true
            phase = .escape
            collapseX = level.repair.x - 90
        case .escape:
            collapseX += level.chaseSpeed * dt
            if near(level.destination, x: 45, y: 80) { phase = .finished }
            else if position.x < collapseX { phase = .lost }
        default: break
        }
        if position.y < -130, phase != .finished { phase = .lost }
    }

    private mutating func stepChallenge(_ input: Controls) {
        switch challenge {
        case .clues(let clues):
            if completedTargets < clues.count,
               near(clues[completedTargets], x: 25, y: 26) { completedTargets += 1 }
            if completedTargets == clues.count, near(level.destination, x: 42, y: 50) {
                phase = .finished
            }
        case .ferry:
            if rodeMovingSupport, near(level.destination, x: 42, y: 48) { phase = .finished }
        case .switches(let switches):
            if input.interact, completedTargets < switches.count,
               near(switches[completedTargets], x: 42, y: 35) { completedTargets += 1 }
            if crossingOpen, near(level.destination, x: 45, y: 42) { phase = .finished }
        case .bridgeRepair:
            break
        }
    }

    private func near(_ other: Position, x: Double, y: Double) -> Bool {
        abs(position.x - other.x) <= x && abs(position.y - other.y) <= y
    }
}
