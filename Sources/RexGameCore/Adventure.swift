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
    /// Alternating launch directions avoid identical timing at each crossing.
    public let phaseOffset: Double

    public init(center: Platform, travel: Double, period: Double, phaseOffset: Double = 0) {
        precondition(travel >= 0 && period > 0 && phaseOffset.isFinite)
        self.center = center
        self.travel = travel
        self.period = period
        self.phaseOffset = phaseOffset
    }

    public func platform(at elapsed: Double) -> Platform {
        let delta = travel * sin(((elapsed / period) + phaseOffset) * 2 * .pi)
        return Platform(center.x0 + delta, center.x1 + delta, center.y)
    }
}

/// A distinct maintenance railway lies below the player platforms. The
/// service motor's nose and its rising pressure front share collapseX; neither
/// samples the player's floor or needs a playable bridge segment to exist.
public struct ChaseServiceRail: Equatable {
    public let startX: Double
    public let endX: Double
    public let y: Double
    public let pressureTop: Double

    public func motorFront(at pressureX: Double) -> Position {
        Position(min(endX,max(startX,pressureX)), y)
    }

    public func supportsFront(at pressureX: Double) -> Bool {
        pressureX >= startX && pressureX <= endX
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
    public let enemies: [ClockworkEnemy]
    public let firePickups: [Position]

    public init(terrain: [Platform], bridge: Platform, button: Position, plank: Position,
                repair: Position, destination: Position, spawn: Position = Position(66, 30),
                movingTerrain: [MovingPlatform] = [], runSpeed: Double = 280, chaseSpeed: Double = 230,
                bonusButtons: [Position]? = nil, enemies: [ClockworkEnemy] = [],
                firePickups: [Position]? = nil) {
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
        // Only supported toy patrols enter the physics catalog.
        self.enemies = enemies.filter { enemy in
            terrain.contains { abs($0.y - enemy.groundY) < 0.001 &&
                $0.x0 + ClockworkEnemy.halfWidth <= enemy.minX &&
                $0.x1 - ClockworkEnemy.halfWidth >= enemy.maxX }
        }
        if let cells = firePickups {
            self.firePickups = cells.filter { cell in
                cell.x.isFinite && cell.y.isFinite && terrain.contains {
                    $0.x0 + 10 <= cell.x && $0.x1 - 10 >= cell.x && abs($0.y - cell.y) < 0.001
                }
            }
        } else {
            let candidates = [100.0,160,215].map { Position(spawn.x + $0, spawn.y) }
            self.firePickups = candidates.first(where: { cell in
                ![button,plank,repair,destination].contains { abs($0.x-cell.x) < 40 && abs($0.y-cell.y) < 40 } &&
                terrain.contains { $0.x0 + 10 <= cell.x && $0.x1 - 10 >= cell.x && abs($0.y-cell.y) < 0.001 }
            }).map { [$0] } ?? []
        }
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

    public var serviceRail: ChaseServiceRail {
        let elevations = terrain.map(\.y) + movingTerrain.map { $0.center.y } + [spawn.y, bridge.y]
        let lowerY = (elevations.min() ?? spawn.y) - 50
        return ChaseServiceRail(startX: min(0,repair.x-190), endX: farEdge+100,
                                y: lowerY, pressureTop: (elevations.max() ?? spawn.y)+220)
    }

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

/// Source-derived failure cause: set only when the real fixed-step engine
/// transitions to lost; presentation never guesses from a character animation.
public enum AdventureLossReason: String, Codable, Equatable, Sendable {
    case pit, enemy, trap, service

    public var localizationKey: String { "story.loss.\(rawValue)" }
    public var glyph: String {
        switch self {
        case .pit: return "↓"
        case .enemy: return "⚙"
        case .trap: return "!"
        case .service: return "›"
        }
    }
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
    public var reserveAirJump: Bool
    public var reserveShield: Bool
    /// Only unresolved room scenery supplied by the presentation host.
    public var fireTargets: [StoryFireTarget]

    public init(direction: Double = 0, jump: Bool = false, interact: Bool = false,
                allowExit: Bool = true, airJump: Bool = false, shield: Bool = false, swapHero: Bool = false, flame: Bool = false,
                reserveAirJump: Bool = false, reserveShield: Bool = false,
                fireTargets: [StoryFireTarget] = []) {
        self.direction = direction
        self.jump = jump
        self.interact = interact
        self.allowExit = allowExit
        self.airJump = airJump
        self.shield = shield
        self.swapHero = swapHero
        self.flame = flame
        self.reserveAirJump = reserveAirJump
        self.reserveShield = reserveShield
        self.fireTargets = fireTargets
    }
}

public struct Adventure {
    public let level: Level
    public let challenge: StoryRoomChallenge
    public private(set) var completedTargets = 0
    public private(set) var cargoPositions: [Position] = []
    public private(set) var cargoCompleted: Set<Int> = []
    public private(set) var activeHero: RelayHero = .rex
    public let allowsTeamSwap: Bool
    public let buttonAttraction: Bool
    public var canSwapHero: Bool { allowsTeamSwap && !challenge.isBridgeRepair }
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
    public private(set) var lossReason: AdventureLossReason?
    public private(set) var position = Position(66, 30)
    public private(set) var facing = 1.0
    public private(set) var collapseX: Double = 810
    public private(set) var motorStallRemaining: Double = 0
    public var chaseRail: ChaseServiceRail? { challenge.isBridgeRepair ? level.serviceRail : nil }
    public var isChaseMotorActive: Bool { challenge.isBridgeRepair && phase == .escape }
    public var chaseMotorFront: Position? { chaseRail?.motorFront(at: collapseX) }

    /// Same visible entry/exit trigger geometry used by the host and actual
    /// fixed-step completion; no decorative portal displaced past the target.
    public var exitHalfWidth: Double {
        switch challenge {
        case .clues, .ferry: return 42
        default: return 45
        }
    }
    public var exitHalfHeight: Double {
        switch challenge {
        case .bridgeRepair: return 80
        case .clues: return 50
        case .ferry: return 48
        default: return 42
        }
    }
    public func exitReady(allowExit: Bool = true) -> Bool {
        guard allowExit else { return false }
        switch challenge {
        case .bridgeRepair: return phase == .escape || phase == .finished
        case .clues(let markers): return completedTargets == markers.count
        case .ferry: return rodeMovingSupport
        case .switches, .relay, .guardian, .cargo: return crossingOpen
        case .sentries: return true
        }
    }
    public func isAtExit() -> Bool {
        near(level.destination,x:exitHalfWidth,y:exitHalfHeight)
    }

    public private(set) var grounded = true
    public private(set) var elapsed = 0.0
    /// Includes time spent in all attempts within this room. The caller stops
    /// ticking when paused or backgrounded, and results/intro never add time.
    public private(set) var activePlayTime: Double = 0
    public let bonusButtons: [Position]
    public private(set) var collectedButtonIndices: Set<Int> = []
    public private(set) var didAirJump = false
    public private(set) var didConsumeShield = false
    public static let fireAmmoCapacity = 4
    public static let initialFireAmmo = 1
    public static let fireRefillDuration = 1.4
    public private(set) var fireAmmo = Adventure.initialFireAmmo
    public private(set) var fireCooldownRemaining: Double = 0
    public private(set) var collectedFirePickupIndices: Set<Int> = []
    public private(set) var disabledEnemies: Set<Int> = []
    public private(set) var lastFireShot: StoryCombatShot?
    public private(set) var lastEnemyDisables: [EnemyDisableEvent] = []
    public private(set) var currentFireRefillProgress: Double = 0
    private var externalMandatoryFirePoint: Position?
    private var externalFireResolved = false
    private var enemyRecoveryRemaining: Double = 0

    /// Only the currently active mandatory objective has a one-shot emergency
    /// pedestal. It never fills ordinary combat ammo or more than one shot.
    public var requiredFireRefillPoint: Position? {
        if challenge.relayGates.indices.contains(completedTargets) {
            let gate = challenge.relayGates[completedTargets]
            if gate.requiresFlame { return Position(gate.position.x - 75, gate.position.y) }
        }
        if !externalFireResolved, let point = externalMandatoryFirePoint {
            return Position(point.x - 75, point.y)
        }
        return nil
    }

    public mutating func configureMandatoryFirePoint(_ position: Position?) {
        externalMandatoryFirePoint = position
        externalFireResolved = false
        currentFireRefillProgress = 0
    }

    public mutating func resolveMandatoryFirePoint() {
        externalFireResolved = true
        currentFireRefillProgress = 0
    }

    @discardableResult
    public mutating func replenishFire(_ amount: Int) -> Bool {
        guard amount > 0, fireAmmo < Self.fireAmmoCapacity else { return false }
        fireAmmo += min(amount, Self.fireAmmoCapacity - fireAmmo)
        return true
    }

    private var movingSupport: Int?
    private var shieldedSentryIndex: Int?
    private var velocityY = 0.0
    private var jumpBuffer = 0.0
    private var groundGrace = 0.0

    public init(level: Level = .lostButton, challenge: StoryRoomChallenge = .bridgeRepair,
                allowsTeamSwap: Bool = true, buttonAttraction: Bool = false) {
        self.level = level
        self.challenge = challenge
        self.allowsTeamSwap = allowsTeamSwap
        self.buttonAttraction = buttonAttraction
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
        lossReason = nil
        collectedButtonIndices.removeAll()
        collectedFirePickupIndices.removeAll()
        disabledEnemies.removeAll()
        fireAmmo = Self.initialFireAmmo
        fireCooldownRemaining = 0
        currentFireRefillProgress = 0
        lastFireShot = nil
        lastEnemyDisables.removeAll()
        externalFireResolved = false
        enemyRecoveryRemaining = 0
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
        motorStallRemaining = 0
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
        lastFireShot = nil
        lastEnemyDisables.removeAll(keepingCapacity: true)
        guard phase != .intro, phase != .lost, phase != .finished,
              elapsed.isFinite, elapsed > 0 else { return }
        let dt = min(elapsed, 1.0 / 30.0)
        let previousClock = self.elapsed
        self.elapsed += dt
        activePlayTime += dt
        fireCooldownRemaining = max(0, fireCooldownRemaining - dt)
        enemyRecoveryRemaining = max(0, enemyRecoveryRemaining - dt)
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
        } else if input.jump, (input.airJump || (input.reserveAirJump && activeHero == .teddy)), !grounded {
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
            if near(button, x: buttonAttraction ? 38 : 24, y: buttonAttraction ? 42 : 31) {
                collectedButtonIndices.insert(index)
            }
        }

        collectFireCells()
        if input.flame { fireShot(props:input.fireTargets) }
        // Pits always cost a heart: no fire, stomp or shield can save a fallen hero.
        if position.y < -130 { lose(.pit); return }
        if !resolveEnemyContacts(previousFeetY: oldY, input: input) { lose(.enemy); return }
        updateRefill(dt)

        if !challenge.isBridgeRepair {
            let lanes = challenge.sentryLanes
            if let index = shieldedSentryIndex,
               !lanes.indices.contains(index) || !(lanes[index].start...lanes[index].end).contains(position.x) {
                shieldedSentryIndex = nil
            }
            if let hit = lanes.indices.first(where: { $0 != shieldedSentryIndex && lanes[$0].hits(position, at: self.elapsed) }) {
                if input.shield || (input.reserveShield && activeHero == .rex) {
                    didConsumeShield = true
                    shieldedSentryIndex = hit
                } else {
                    lose(.trap)
                    return
                }
            }
            stepChallenge(input)
            if position.y < -130, phase != .finished { lose(.pit) }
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
            motorStallRemaining = 0
        case .escape:
            // Shields stall the same motor temporarily rather than teleport
            // it backward. A moving hero naturally reopens safe space.
            let stalled = motorStallRemaining > 0
            if stalled { motorStallRemaining = max(0,motorStallRemaining-dt) }
            else { collapseX += level.chaseSpeed * dt }
            if exitReady(allowExit:input.allowExit), isAtExit() { phase = .finished }
            else if !stalled && position.x < collapseX {
                if (input.shield || (input.reserveShield && activeHero == .rex)), position.y >= -130 {
                    motorStallRemaining = 0.48
                    didConsumeShield = true
                } else {
                    lose(.service)
                }
            }
        default: break
        }
        if position.y < -130, phase != .finished { lose(.pit) }
    }

    private mutating func lose(_ reason: AdventureLossReason) {
        guard phase != .lost && phase != .finished else { return }
        lossReason = reason
        phase = .lost
    }

    private mutating func collectFireCells() {
        for (index, cell) in level.firePickups.enumerated() where !collectedFirePickupIndices.contains(index) {
            // Leave a cell in place if capacity is full; returning later is useful.
            if near(cell, x: 22, y: 30), replenishFire(1) { collectedFirePickupIndices.insert(index) }
        }
    }

    private mutating func updateRefill(_ elapsed: Double) {
        guard fireAmmo == 0, activeHero == .rex, grounded,
              let point = requiredFireRefillPoint, near(point, x: 30, y: 12) else {
            currentFireRefillProgress = 0
            return
        }
        currentFireRefillProgress += elapsed
        if currentFireRefillProgress >= Self.fireRefillDuration {
            _ = replenishFire(1)
            currentFireRefillProgress = 0
        }
    }

    private mutating func disableEnemy(_ index: Int, _ cause: EnemyDisableCause, at point: Position) {
        guard disabledEnemies.insert(index).inserted else { return }
        lastEnemyDisables.append(.init(index:index, cause:cause, position:point))
        if cause == .stomp { _ = replenishFire(1) }
    }

    private mutating func fireShot(props: [StoryFireTarget]) {
        guard activeHero == .rex, fireAmmo > 0, fireCooldownRemaining <= 0 else { return }
        fireAmmo -= 1
        fireCooldownRemaining = StoryFireState.cooldown
        let direction: StoryFireFacing = facing < 0 ? .left : .right
        let origin = Position(position.x + 19 * direction.rawValue, position.y + 24)
        var travel = StoryFireState.reach
        // First solid edge wins; never hit through a platform at mouth height.
        for platform in level.terrain + level.movingTerrain.map({ $0.platform(at: elapsed) }) {
            guard abs(platform.y - origin.y) < 7 else { continue }
            let edge = direction == .right ? platform.x0 : platform.x1
            let ahead = (edge - origin.x) * direction.rawValue
            if ahead >= 0 { travel = min(travel,ahead) }
        }
        var hitProp: String?
        for prop in props {
            if let entry = StoryFireState.rayEntry(for:prop,origin:origin,facing:direction), entry < travel {
                travel = entry
                hitProp = prop.id
            }
        }
        var hit: (index: Int, point: Position)?
        for (index, enemy) in level.enemies.enumerated() where !disabledEnemies.contains(index) {
            let point = enemy.position(at: elapsed)
            let ahead = (point.x - origin.x) * direction.rawValue
            let entry = max(0, ahead - ClockworkEnemy.halfWidth)
            guard ahead >= 0, entry < travel, origin.y >= point.y - 3,
                  origin.y <= point.y + ClockworkEnemy.height + 3 else { continue }
            travel = entry
            hitProp = nil
            hit = (index,point)
        }
        if let hit { disableEnemy(hit.index,.flame,at:hit.point) }
        lastFireShot = StoryCombatShot(origin:origin,
                                      end:Position(origin.x + travel * direction.rawValue,origin.y),
                                      facing:direction,hitEnemy:hit?.index,hitPropID:hitProp)
    }

    private mutating func resolveEnemyContacts(previousFeetY: Double, input: Controls) -> Bool {
        for (index, enemy) in level.enemies.enumerated() where !disabledEnemies.contains(index) {
            let p = enemy.position(at: elapsed)
            let top = p.y + ClockworkEnemy.height
            guard abs(position.x - p.x) <= ClockworkEnemy.halfWidth + 11 else { continue }
            if previousFeetY >= top, position.y <= top, previousFeetY > position.y {
                disableEnemy(index,.stomp,at:p)
                position.y = top + 1
                velocityY = 290
                grounded = false
                groundGrace = 0
                movingSupport = nil
                continue
            }
            guard position.y < top - 2, position.y + 40 > p.y else { continue }
            if enemyRecoveryRemaining > 0 { continue }
            if input.shield || (input.reserveShield && activeHero == .rex) {
                didConsumeShield = true
                enemyRecoveryRemaining = 0.85
            } else { return false }
        }
        return true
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
            if exitReady(allowExit:input.allowExit), isAtExit() {
                phase = .finished
            }
        case .ferry:
            if exitReady(allowExit:input.allowExit), isAtExit() { phase = .finished }
        case .switches(let switches):
            if input.interact, completedTargets < switches.count,
               near(switches[completedTargets], x: 42, y: 35) { completedTargets += 1 }
            if exitReady(allowExit:input.allowExit), isAtExit() { phase = .finished }
        case .relay(let gates), .guardian(let gates, _):
            if grounded, gates.indices.contains(completedTargets),
               let hero = expectedRelayHero, hero == activeHero {
                let gate = gates[completedTargets]
                let activated: Bool
                if gate.requiresFlame, let shot = lastFireShot {
                    let forward = (gate.position.x - shot.origin.x) * shot.facing.rawValue
                    let travel = abs(shot.end.x - shot.origin.x)
                    activated = forward >= 0 && forward <= travel + 0.001 &&
                        abs(shot.origin.y - (gate.position.y + 24)) <= 18
                } else {
                    activated = !gate.requiresFlame && input.interact && near(gate.position, x: 42, y: 35)
                }
                if activated { completedTargets += 1 }
            }
            if exitReady(allowExit:input.allowExit), isAtExit() { phase = .finished }
        case .cargo:
            if exitReady(allowExit:input.allowExit), isAtExit() { phase = .finished }
        case .sentries:
            if exitReady(allowExit:input.allowExit), isAtExit() { phase = .finished }
        case .bridgeRepair:
            break
        }
    }

    private func near(_ other: Position, x: Double, y: Double) -> Bool {
        abs(position.x - other.x) <= x && abs(position.y - other.y) <= y
    }
}
