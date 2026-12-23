/// A physical crate and its corresponding pressure plate; the lane bounds
/// prevent a misplaced crate falling into a pit or becoming unrecoverable.
public struct CargoStation: Equatable {
    public let origin: Position
    public let plate: Position
    public let minX: Double
    public let maxX: Double
    public init(origin: Position, plate: Position, minX: Double, maxX: Double) {
        precondition(origin.y == plate.y && minX < maxX && (minX...maxX).contains(origin.x) && (minX...maxX).contains(plate.x))
        self.origin = origin; self.plate = plate; self.minX = minX; self.maxX = maxX
    }
}

/// Telegraph-first clockwork obstacles. A danger lane spans its width only;
/// safe and warning phases never take a life. An optional high bypass can reward exploration.
public struct SentryLane: Equatable {
    public enum Signal: Equatable { case safe, warning, danger }
    public let start: Double
    public let end: Double
    public let safeDuration: Double
    public let warningDuration: Double
    public let dangerDuration: Double
    public let offset: Double
    public let bypassHeight: Double?

    public init(start: Double, end: Double, safeDuration: Double, warningDuration: Double = 0.32,
                dangerDuration: Double, offset: Double = 0, bypassHeight: Double? = nil) {
        precondition(start.isFinite && end.isFinite && end > start && safeDuration > 0 &&
                     warningDuration > 0 && dangerDuration > 0 && offset >= 0)
        self.start = start; self.end = end
        self.safeDuration = safeDuration; self.warningDuration = warningDuration
        self.dangerDuration = dangerDuration; self.offset = offset; self.bypassHeight = bypassHeight
    }

    public var period: Double { safeDuration + warningDuration + dangerDuration }
    private func clock(_ elapsed: Double) -> Double {
        (max(0, elapsed) + offset).truncatingRemainder(dividingBy: period)
    }
    public func signal(at elapsed: Double) -> Signal {
        let t = clock(elapsed)
        if t < safeDuration { return .safe }
        return t < safeDuration + warningDuration ? .warning : .danger
    }
    public func clearWindow(at elapsed: Double, for crossingTime: Double) -> Bool {
        guard crossingTime.isFinite, crossingTime >= 0 else { return false }
        return clock(elapsed) + crossingTime < safeDuration + warningDuration
    }
    public func hits(_ position: Position, at elapsed: Double) -> Bool {
        guard position.x >= start && position.x <= end, signal(at: elapsed) == .danger else { return false }
        return bypassHeight.map { position.y < $0 } ?? true
    }
}

public struct RelayGate: Equatable {
    public let position: Position
    public let hero: RelayHero
    /// Rex powers a signal with a real breath of fire; Teddy operates a physical switch.
    public let requiresFlame: Bool
    public init(_ position: Position, _ hero: RelayHero, requiresFlame: Bool = false) {
        precondition(!requiresFlame || hero == .rex)
        self.position = position
        self.hero = hero
        self.requiresFlame = requiresFlame
    }
}

public enum StoryRoomChallenge {
    case bridgeRepair
    case clues([Position])
    case ferry
    case switches([Position])
    case relay([RelayGate])
    case sentries([SentryLane])
    case cargo([CargoStation])
    case guardian([RelayGate], [SentryLane])

    public var isBridgeRepair: Bool {
        if case .bridgeRepair = self { return true }
        return false
    }

    public var isRelay: Bool { !relayGates.isEmpty }
    public var cargoStations: [CargoStation] { if case .cargo(let stations) = self { return stations }; return [] }
    public var isCargo: Bool { !cargoStations.isEmpty }
    public var isGuardian: Bool { if case .guardian = self { return true }; return false }
    public var relayGates: [RelayGate] {
        switch self { case .relay(let gates), .guardian(let gates, _): return gates; default: return [] }
    }
    public var sentryLanes: [SentryLane] {
        switch self { case .sentries(let lanes), .guardian(_, let lanes): return lanes; default: return [] }
    }

    public var targets: [Position] {
        switch self {
        case .clues(let positions), .switches(let positions): return positions
        case .relay(let gates), .guardian(let gates, _): return gates.map(\.position)
        case .cargo(let stations): return stations.map(\.plate)
        default: return []
        }
    }

    public var introKey: String? {
        switch self {
        case .bridgeRepair: return nil
        case .clues: return "story.room.clues.title"
        case .ferry: return "story.room.ferry.title"
        case .switches: return "story.room.switches.title"
        case .relay: return "story.room.relay.title"
        case .sentries: return "story.room.sentries.title"
        case .cargo: return "story.room.cargo.title"
        case .guardian: return "story.room.guardian.title"
        }
    }

    public var hintKey: String? {
        switch self {
        case .bridgeRepair: return nil
        case .clues: return "story.room.clues.hint"
        case .ferry: return "story.room.ferry.hint"
        case .switches: return "story.room.switches.hint"
        case .relay: return "story.room.relay.hint"
        case .sentries: return "story.room.sentries.hint"
        case .cargo: return "story.room.cargo.hint"
        case .guardian: return "story.room.guardian.hint"
        }
    }

    public var interactionTitleKey: String? {
        if case .switches = self { return "story.room.switches.control" }
        if isRelay { return "story.room.switches.control" }
        return nil
    }

    fileprivate var usesBridge: Bool {
        if case .switches = self { return true }
        return isRelay || isCargo
    }

    var openingPhase: Phase {
        if usesBridge { return .repairBridge }
        return .findButton
    }
}

public struct StoryRoom {
    public let level: Level
    public let challenge: StoryRoomChallenge

    public init(level: Level, challenge: StoryRoomChallenge) {
        self.level = level
        self.challenge = challenge
    }
}

/// Original bridge openers remain intact. Each chapter then follows its own
/// route through longer, themed rooms before the original short coda.
enum StoryRoomCatalog {
    static func extra(for stage: StoryStageID) -> [StoryRoom] {
        expanded(for: stage)
    }

    static func classicExtra(for stage: StoryStageID) -> [StoryRoom] {
        let rooms: [[StoryRoom]]
        switch stage.world {
        case .toyRoom: rooms = toy
        case .pillowForest: rooms = forest
        case .nightStation: rooms = station
        }
        return rooms.indices.contains(stage.number - 1) ? rooms[stage.number - 1] : []
    }


    // Room order is authored independently for each chapter. Mix strenuous rooms
    // with breather stretches instead of playing the same staircase repeatedly.
    private enum Beat {
        case rise, fall, wave, detour, ferry, signal, chase, rescue
        case cargo, team, timing, guardian
    }

    // Thirty authored chapter rhythms. First room teaches the chapter's idea;
    // later rooms combine it with a different skill. No mechanically identical
    // consecutive rooms, no compulsory bridge opener outside the prologue.
    private static let toyRoutes: [[Beat]] = [
        [.team, .rise],                     // reunion, climb for a moon fragment
        [.team, .cargo, .signal],            // workshop, counterweight, cabinet
        [.wave, .timing, .team],             // spool trail, warning lights
        [.signal, .chase, .fall],            // escape the winding engine
        [.cargo, .detour, .team],            // balance and retrieve
        [.timing, .ferry, .signal],          // clockwork windows
        [.team, .chase, .cargo],             // restore the gears
        [.cargo, .team, .ferry],             // counterweight and timed crossing
        [.rise, .ferry, .timing],            // window ascent
        [.team, .cargo, .guardian]           // unlock forest gate
    ]
    private static let forestRoutes: [[Beat]] = [
        [.wave, .ferry, .team],
        [.cargo, .detour, .ferry],
        [.ferry, .timing, .team],
        [.signal, .chase, .ferry],
        [.ferry, .team, .timing],
        [.team, .cargo, .signal],
        [.timing, .chase, .rise],
        [.cargo, .ferry, .team, .detour],
        [.team, .ferry, .timing],
        [.ferry, .cargo, .team, .guardian]
    ]
    private static let stationRoutes: [[Beat]] = [
        [.timing, .team, .ferry],
        [.cargo, .signal, .team],
        [.team, .timing, .ferry],
        [.signal, .chase, .ferry],
        [.ferry, .team, .timing, .cargo],
        [.timing, .cargo, .signal],
        [.team, .chase, .timing],
        [.cargo, .ferry, .team, .signal],
        [.timing, .ferry, .team, .chase],
        [.cargo, .team, .guardian, .rescue]
    ]

    static func expanded(for stage: StoryStageID) -> [StoryRoom] {
        let routes: [[Beat]]
        switch stage.world {
        case .toyRoom: routes = toyRoutes
        case .pillowForest: routes = forestRoutes
        case .nightStation: routes = stationRoutes
        }
        guard stage.number >= 1, routes.indices.contains(stage.number - 1) else { return [] }
        return routes[stage.number - 1].enumerated().map { slot, beat in
            let recipe = RoomRecipe(world: stage.world.rawValue, chapter: stage.number, slot: slot)
            switch beat {
            case .rise, .fall, .wave, .detour: return ledges(beat, recipe: recipe)
            case .ferry: return ferryRoute(recipe)
            case .signal: return signalRoute(recipe, rescue: false)
            case .team: return teamWorkshop(recipe)
            case .guardian: return sentryRoom(recipe, guardian: true)
            case .timing: return sentryRoom(recipe, guardian: false)
            case .cargo: return cargoRoom(recipe)
            case .chase: return chaseRoute(recipe)
            case .rescue: return signalRoute(recipe, rescue: true)
            }
        }
    }

    /// Two complementary physical skills, not merely skins: the elevated button
    /// is unreachable by Rex's normal jump; only Rex can light the low signal.
    /// Later workshops combine moving order, two elevated stations and fire.
    private static func teamWorkshop(_ r: RoomRecipe) -> StoryRoom {
        let firstX = Double(270 + (r.world - 1) * 100 + r.chapter * 7 + r.slot * 2)
        let count = r.pressure >= 5 ? 4 : 3
        var gates: [RelayGate] = []
        var shelves: [Platform] = []
        var bonuses: [Position] = [Position(170, 30)]
        for i in 0..<count {
            let x = firstX + Double(i * 290)
            let elevated = (i + r.chapter + r.world).isMultiple(of: 2)
            if elevated {
                let shelf = Platform(x - 58, x + 64, 154)
                shelves.append(shelf)
                gates.append(RelayGate(Position(x, shelf.y), .teddy))
                bonuses.append(Position(x + 42, 30))
            } else {
                gates.append(RelayGate(Position(x, 30), .rex, requiresFlame: true))
                bonuses.append(Position(x + 105, 30))
            }
        }
        let cutoff = firstX + Double(count * 290) + 55
        let bridge = Platform(cutoff, cutoff + 242, 30)
        let terrain = [Platform(0, cutoff, 30)] + shelves + [Platform(bridge.x1, bridge.x1 + 310, 30)]
        let unavailable = Position(-100, -100)
        let level = Level(terrain: terrain, bridge: bridge, button: unavailable,
                          plank: unavailable, repair: unavailable, destination: Position(bridge.x1 + 220, 30),
                          bonusButtons: bonuses + [Position(bridge.x1 + 95, 30)],
                          firePickups: gates.filter(\.requiresFlame).map { Position($0.position.x - 115, 30) })
        return StoryRoom(level: level, challenge: .relay(gates))
    }

    private struct RoomRecipe {
        let world: Int
        let chapter: Int
        let slot: Int

        var pressure: Int { (world - 1) * 3 + (chapter - 1) / 3 }
        var variation: Int { world * 101 + chapter * 19 + slot * 7 }

        func width(_ index: Int) -> Double {
            // Different landing rhythms without dice rolls or narrow blind jumps.
            let pulse = [232, 184, 270, 156, 214, 194, 254]
            return Double(pulse[(index + variation) % pulse.count] + (variation % 17) - pressure * 2)
        }

        func gap(_ index: Int, rise: Double) -> Double {
            let pulse = [3, 19, 9, 30, 13, 25]
            return min(121 - max(0, rise) * 0.45, Double(59 + 4 * pressure + pulse[(index + variation) % pulse.count]))
        }

        var spawn: Position { Position(62, 30) }
    }

    private static func ledges(_ beat: Beat, recipe r: RoomRecipe) -> StoryRoom {
        let profiles: [[Double]] = [
            [0, 24, 56, 84, 118, 91, 66, 44, 8, 30, 54, 23, 0],
            [0, 34, 69, 101, 76, 45, 9, 40, 61, 31, 63, 29, 0],
            [0, 29, 56, 20, 53, 88, 50, 24, 57, 81, 51, 23, 0],
            [0, 24, 58, 83, 56, 19, 47, 75, 47, 15, 38, 68, 35]
        ]
        let selected: Int
        switch beat {
        case .rise: selected = 0
        case .fall: selected = 1
        case .wave: selected = 2
        default: selected = 3
        }
        let count = min(9, 6 + r.pressure / 3 + (r.slot + r.chapter) % 2)
        let profile = profiles[selected]
        var banks = [Platform(0, Double(235 + r.variation % 37), 30)]
        for index in 1..<count {
            let y = 30 + profile[index]
            let former = banks[banks.count - 1]
            let gap = r.gap(index, rise: y - former.y)
            let start = former.x1 + gap
            let landing = r.width(index) + (index == count - 1 ? 130 : 0)
            banks.append(Platform(start, start + landing, y))
        }
        let visit = selected == 3 ? [1, 3, 2, 5, count - 2]
            : [1, 3, count / 2 + 1, count - 2]
        let indices = visit.reduce(into: [Int]()) { result, index in
            if !result.contains(index) { result.append(index) }
        }
        let markers = indices.map { index in
            let p = banks[index]
            let bias = (index + r.variation) % 2 == 0 ? 22.0 : -18.0
            return Position((p.x0 + p.x1) / 2 + bias, p.y)
        }
        let last = banks[banks.count - 1]
        let combat = toyCombat(on: banks, recipe: r, ferry: false)
        return room(terrain: banks + detourShelves(banks: banks, recipe: r), destination: Position(last.x1 - 90, last.y),
                    challenge: .clues(markers), enemies: combat.enemies, firePickups: combat.cells)
    }

    private static func ferryRoute(_ r: RoomRecipe) -> StoryRoom {
        let count = 6 + r.pressure / 4 + r.slot % 2
        // Every crossing room has two real moving sections; advanced worlds
        // add a third with a different phase and a narrower landing.
        let ferryIndices = Set(r.pressure >= 5 ? [1, 3, count - 2] : [2, count - 1])
        var banks = [Platform(0, Double(225 + r.variation % 53), 30)]
        var supports: [MovingPlatform] = []
        for index in 1..<count {
            let prior = banks[banks.count - 1]
            let usesFerry = ferryIndices.contains(index)
            let stridePattern = [0.0, 26, 42, 16, 39, 60, 28]
            let y = usesFerry ? prior.y + Double((r.variation + index) % 3 - 1) * 11
                : 30 + stridePattern[(index + r.variation) % stridePattern.count]
            let gap = usesFerry ? Double(290 + r.pressure * 5 + (r.variation + index) % 15)
                : r.gap(index, rise: y - prior.y)
            let start = prior.x1 + gap
            banks.append(Platform(start, start + r.width(index) + (index == count - 1 ? 140 : 0), y))
            if usesFerry {
                let center = prior.x1 + gap / 2
                let halfWidth = Double(54 - r.pressure)
                supports.append(MovingPlatform(
                    center: Platform(center - halfWidth, center + halfWidth, max(prior.y, y) + Double(12 + r.pressure)),
                    travel: Double(68 + (r.variation + index) % 12 + r.pressure),
                    period: Double(45 + (r.variation + 3 * index) % 15) / 10,
                    phaseOffset: (index + r.variation).isMultiple(of: 2) ? 0 : 0.5
                ))
            }
        }
        let last = banks[banks.count - 1]
        let combat = toyCombat(on: banks, recipe: r, ferry: true)
        return room(terrain: banks + detourShelves(banks: banks, recipe: r),
                    destination: Position(last.x1 - 95, last.y), supports: supports, challenge: .ferry,
                    enemies: combat.enemies, firePickups: combat.cells)
    }

    /// Combat is concentrated in selected platform/travel encounters, not
    /// every room. A wider bank provides a safe landing and a readable fight.
    private static func toyCombat(on banks: [Platform], recipe r: RoomRecipe, ferry: Bool)
        -> (enemies: [ClockworkEnemy], cells: [Position]?) {
        guard banks.count >= 5, r.chapter >= 2,
              !ferry || (r.chapter + r.world).isMultiple(of: 2) else { return ([], nil) }
        // An intermediate bank in clue routes; a safe post-ferry landing in
        // travel rooms. Shorter late patrols leave space on both sides.
        let primary = ferry ? banks.count - 1 : 2 + r.variation % 2
        var indices = [primary]
        if r.pressure >= 6 && primary != banks.count - 1 { indices.append(banks.count - 1) }
        var enemies: [ClockworkEnemy] = []
        var cells: [Position] = [Position(155,30)]
        for (i,index) in indices.enumerated() {
            let bank = banks[index]
            guard bank.x1 - bank.x0 >= 124 else { continue }
            let kind: ClockworkEnemy.Kind = (r.chapter + r.world + i).isMultiple(of:2) ? .spring : .roller
            // Start far enough from the ledge for safe touchdown before combat.
            let minX = bank.x0 + 77
            let maxX = min(bank.x1 - 34, minX + 36)
            guard maxX >= minX else { continue }
            enemies.append(.init(kind:kind,minX:minX,maxX:maxX,groundY:bank.y,
                                 period:Double(25 + (r.variation + i) % 5)/10,
                                 offset:kind == .spring ? 0.15 : 0))
            cells.append(Position(bank.x0+29, bank.y))
        }
        return (enemies, cells)
    }

    /// A physical pushing puzzle, not another collectible/lever sequence.
    /// Alternating plate directions require approaching crates from both sides.
    private static func cargoRoom(_ r: RoomRecipe) -> StoryRoom {
        let count = min(3, 2 + r.pressure / 4)
        var stations: [CargoStation] = []
        var bonuses: [Position] = [Position(155, 30)]
        var x = Double(230 + r.variation % 71)
        for index in 0..<count {
            let pushRight = (index + r.world + r.chapter).isMultiple(of: 2)
            let travel = Double(104 + (r.variation + index * 17) % 64)
            let crate = x + 205
            let plate = pushRight ? crate + travel : crate - travel
            stations.append(CargoStation(origin: Position(crate, 30), plate: Position(plate, 30),
                                        minX: x + 22, maxX: x + 408))
            bonuses.append(Position(x + 443, 30))
            x += Double(430 + (r.variation + index * 13) % 43)
        }
        let cutoff = x + 125
        let bridge = Platform(cutoff, cutoff + 245, 30)
        let terrain = [Platform(0, cutoff, 30), Platform(bridge.x1, bridge.x1 + 340, 30)]
        let unused = Position(-100, -100)
        let level = Level(terrain: terrain, bridge: bridge, button: unused, plank: unused,
                          repair: unused, destination: Position(bridge.x1 + 230, 30),
                          bonusButtons: bonuses + [Position(bridge.x1 + 120, 30)])
        return StoryRoom(level: level, challenge: .cargo(stations))
    }

    /// A flat timing corridor replaces a repeated staircase. Later worlds
    /// combine shorter windows, uneven spacing, a high bypass and, at the finale,
    /// a nonviolent clockwork guardian controlled through three alternating relays.
    private static func sentryRoom(_ r: RoomRecipe, guardian: Bool) -> StoryRoom {
        // Early timing rooms teach several distinct rhythms, later rooms add pressure.
        let count = guardian ? 3 : min(5, 3 + r.pressure / 3)
        var x = Double(260 + r.variation % 67)
        var lanes: [SentryLane] = []
        var gates: [RelayGate] = []
        var shelves: [Platform] = []
        var bonuses: [Position] = [Position(175, 30)]
        for index in 0..<count {
            let width = Double(100 + (r.variation + index * 19) % 47)
            let pace = max(1.20, 1.86 - Double(r.pressure) * 0.05 - Double(index) * 0.04)
            let bypass = !guardian && index == 1 && r.chapter >= 3
            let lane = SentryLane(start: x, end: x + width, safeDuration: pace,
                                  dangerDuration: 0.72 + Double(r.pressure) * 0.07 + Double(index) * 0.08,
                                  offset: Double((r.variation + index * 37) % 18) / 10,
                                  bypassHeight: bypass ? 118 : nil)
            lanes.append(lane)
            if bypass {
                shelves.append(Platform(x - 90, x + width + 85, 120))
                bonuses.append(Position(x + width / 2, 120))
            }
            if guardian {
                let role: RelayHero = (index + r.world).isMultiple(of: 2) ? .rex : .teddy
                gates.append(RelayGate(Position(x + width + 78, 30), role))
            }
            bonuses.append(Position(x + width + (guardian ? 157 : 88), 30))
            x += width + Double(guardian ? 275 : 225) + Double((r.variation + index * 11) % 65)
        }
        let cutoff = x + Double(150 + r.variation % 47)
        let bridge = guardian ? Platform(cutoff, cutoff + 250, 30) : Platform(0, 0, 30)
        var terrain = [Platform(0, cutoff, 30)] + shelves
        let destination: Position
        if guardian {
            terrain.append(Platform(bridge.x1, bridge.x1 + 340, 30))
            destination = Position(bridge.x1 + 240, 30)
            bonuses.append(Position(bridge.x1 + 120, 30))
        } else {
            destination = Position(cutoff - 85, 30)
        }
        let unused = Position(-100, -100)
        let level = Level(terrain: terrain, bridge: bridge, button: unused, plank: unused, repair: unused,
                          destination: destination, bonusButtons: bonuses)
        return StoryRoom(level: level, challenge: guardian ? .guardian(gates, lanes) : .sentries(lanes))
    }

    private static func signalRoute(_ r: RoomRecipe, rescue: Bool, relay: Bool = false) -> StoryRoom {
        let approach = rescue ? 7 : min(7, 5 + r.pressure / 4)
        let beyond = rescue ? 1 : 2
        let span = rescue ? 248.0 : Double(210 + r.pressure * 4 + r.variation % 16)
        var banks = [Platform(0, Double(238 + r.variation % 59), 30)]
        var shutter = Platform(0, 0, 30)
        let crest = [0.0, 35, 59, 26, 40, 58, 24, 51, 29, 43, 18, 32]
        for index in 1..<(approach + beyond) {
            let prior = banks[banks.count - 1]
            let crossesShutter = index == approach
            let y = crossesShutter ? prior.y : 32 + crest[(r.variation + index) % crest.count]
            let gap = crossesShutter ? span : r.gap(index, rise: y - prior.y)
            if crossesShutter { shutter = Platform(prior.x1, prior.x1 + span, prior.y) }
            let start = prior.x1 + gap
            banks.append(Platform(start, start + r.width(index) + (index == approach + beyond - 1 ? 170 : 0), y))
        }
        let order: [Int] = rescue ? [2, 5, 3, 1, 4, 6] : (r.pressure >= 6 ? [2, 4, 1, 3, approach - 1] : [1, 3, approach - 1])
        let indices = order.reduce(into: [Int]()) { result, index in
            if !result.contains(index) { result.append(index) }
        }
        let pulls = indices.map { index in
            let p = banks[index]
            return Position((p.x0 + p.x1) / 2, p.y)
        }
        let last = banks[banks.count - 1]
        let roles = pulls.enumerated().map { index, position in
            RelayGate(position, (index + r.chapter + r.world).isMultiple(of: 2) ? .rex : .teddy)
        }
        return room(terrain: banks + detourShelves(banks: banks, recipe: r), bridge: shutter,
                    destination: Position(rescue ? last.x0 + 115 : last.x1 - 100, last.y),
                    challenge: relay && !rescue ? .relay(roles) : .switches(pulls))
    }

    private static func chaseRoute(_ r: RoomRecipe) -> StoryRoom {
        let steps = min(4, 2 + r.pressure / 3)
        let speed = Double(286 + r.pressure * 7 + r.variation % 6)
        let rise = Double(45 + r.pressure % 6)
        let first = Double(280 + r.variation % 56)
        var crates: [Platform] = []
        for index in 0..<steps {
            let x0 = first + Double(index) * 202
            let y = 33 + rise * Double(index + 1)
            crates.append(Platform(x0, x0 + 156, y))
        }
        let crossing = crates[crates.count - 1].x1 + Double(315 + r.variation % 76)
        let bridgeSpan = Double(108 + r.variation % 14)
        let bridge = Platform(crossing, crossing + bridgeSpan, 30)
        let repair = Position(crossing - 48, 30)
        let firstLanding = bridge.x1
        let bumps = [0.0, 35, 69, 38, 60, 24, 54, 19, 46, 20, 40, 11]
        let count = min(9, 5 + r.pressure / 2)
        var exits: [Platform] = []
        var x = firstLanding
        for index in 0..<count {
            let y = 30 + bumps[index]
            let width = r.width(index) + Double(index % 3 == 1 ? 160 : 230) + (index == count - 1 ? 145 : 0)
            exits.append(Platform(x, x + width, y))
            let nextRise = index + 1 < bumps.count ? max(0, bumps[index + 1] - bumps[index]) : 0
            x += width + min(168 - nextRise, Double(115 + r.pressure * 4 + (index * 17 + r.variation) % 25))
        }
        let end = exits[exits.count - 1]
        let destination = Position(end.x1 - 96, end.y)
        // The visible follower gains ground rather than remaining decorative,
        // but leaves margin even at the earliest legitimate repair trigger.
        let runSeconds = (destination.x - repair.x) / speed
        let hazard = speed + 31 / runSeconds
        let pickup = crates[crates.count - 1]
        let level = Level(terrain: [Platform(0, crossing, 30)] + crates + exits, bridge: bridge,
                          button: Position(173 + Double(r.chapter % 5) * 18, 30),
                          plank: Position((pickup.x0 + pickup.x1) / 2, pickup.y),
                          repair: repair, destination: destination, runSpeed: speed, chaseSpeed: hazard)
        return StoryRoom(level: level, challenge: .bridgeRepair)
    }

    /// Raised shelves with safe ground directly underneath. Core progress never
    /// requires these; they form optional side hops for the score pickups.
    private static func detourShelves(banks: [Platform], recipe r: RoomRecipe) -> [Platform] {
        banks.enumerated().compactMap { index, bank in
            guard index > 0, index < banks.count - 1, (index + r.variation) % 3 == 0,
                  bank.x1 - bank.x0 >= 175 else { return nil }
            return Platform(bank.x0 + 54, bank.x1 - 39, bank.y + Double(52 + (r.variation + index) % 17))
        }
    }

    private static let toy: [[StoryRoom]] = [
        [],
        // Two low drawers with a stretch of steady track as a breather.
        [clues([(280, 440, 80), (491, 670, 127)], end: 960)],
        // Desk ledges go around instead of straight up the middle.
        [clues([(352, 510, 86), (547, 705, 143), (751, 940, 172)], end: 1130)],
        // A three-spool stair, then a mechanical release gate.
        [clues([(260, 425, 83), (467, 622, 132), (666, 845, 176)], end: 1005),
         switches([380, 190], crossing: 670, span: 108, end: 1070)],
        // Block Tower reverses the ledge entry direction at its final marker.
        [clues([(296, 454, 84), (495, 642, 142), (682, 853, 191), (898, 1075, 229)], end: 1250)],
        // A narrow lantern then the largest landing of the world so far.
        [clues([(360, 496, 93), (545, 733, 144), (771, 964, 205)], end: 1140)],
        // Curtain clearance: the visitor crosses the latch row, then returns to the center.
        [switches([210, 555, 365], crossing: 810, span: 118, end: 1230)],
        // A low clock platform allows safe practice of a moving landing.
        [ferry(edge: 278, farBank: 482, boat: (325, 458, 61, 38, 4.1), end: 930)],
        [clues([(315, 490, 84), (533, 687, 146), (728, 903, 207), (942, 1124, 247)], end: 1340)],
        // Read the chest staircase, then return for the night-light latch before the tunnel.
        [clues([(315, 475, 85), (522, 691, 139), (735, 905, 196), (952, 1124, 243)], end: 1300),
         switches([240, 620, 420], crossing: 888, span: 154, end: 1290)]
    ]

    private static let forest: [[StoryRoom]] = [
        [ferry(edge: 282, farBank: 479, boat: (324, 451, 57, 36, 4.3), end: 905)],
        [ferry(edge: 302, farBank: 506, boat: (345, 484, 65, 32, 4.5), end: 980)],
        [clues([(380, 548, 85), (592, 743, 144), (781, 966, 191)], end: 1190)],
        // Must land on the moving cushion; using the ledge alone will not clear.
        [ferry(edge: 320, farBank: 542, boat: (365, 519, 72, 39, 3.9), end: 1010),
         switches([232, 490], crossing: 725, span: 135, end: 1150)],
        [clues([(312, 466, 87), (504, 676, 145), (714, 870, 202), (920, 1090, 248)], end: 1290)],
        [ferry(edge: 334, farBank: 549, boat: (385, 522, 70, 43, 4.4), end: 1110)],
        [switches([541, 220, 420], crossing: 820, span: 144, end: 1260)],
        [ferry(edge: 349, farBank: 582, boat: (391, 559, 79, 45, 4.6), end: 1140)],
        [clues([(355, 490, 85), (540, 705, 142), (756, 927, 201), (981, 1130, 260)], end: 1390)],
        [ferry(edge: 358, farBank: 600, boat: (407, 580, 82, 44, 4.3), end: 1190),
         clues([(290, 449, 90), (490, 640, 150), (685, 855, 192)], end: 1110)]
    ]

    private static let station: [[StoryRoom]] = [
        [switches([240, 470], crossing: 720, span: 121, end: 1260)],
        [switches([400, 190, 540], crossing: 833, span: 147, end: 1320)],
        [switches([252, 730, 483], crossing: 979, span: 155, end: 1480)],
        // Must operate station levers in route order, then ride the baggage lift.
        [switches([448, 268, 765], crossing: 1040, span: 161, end: 1560),
         ferry(edge: 315, farBank: 535, boat: (354, 516, 65, 45, 3.8), end: 1170)],
        [clues([(395, 568, 88), (608, 774, 148), (825, 985, 198), (1030, 1190, 252)], end: 1480)],
        [switches([540, 250, 666, 398], crossing: 1020, span: 171, end: 1550)],
        [ferry(edge: 374, farBank: 608, boat: (422, 582, 83, 46, 4.4), end: 1280)],
        [switches([271, 801, 560, 407], crossing: 1170, span: 176, end: 1740)],
        [clues([(362, 524, 89), (573, 733, 147), (770, 939, 199), (985, 1150, 254), (1195, 1370, 299)], end: 1550)],
        // Final interlock, then a distinct series of raised signal lights on Teddy's platform.
        [switches([482, 805, 318, 1010], crossing: 1380, span: 189, end: 1960),
         clues([(315, 488, 85), (535, 698, 143), (745, 925, 201), (970, 1145, 253)], end: 1370)]
    ]

    private static func clues(
        _ staircase: [(Double, Double, Double)], end: Double
    ) -> StoryRoom {
        let ledges = staircase.map { Platform($0.0, $0.1, $0.2) }
        let markers = ledges.map { Position(($0.x0 + $0.x1) / 2, $0.y) }
        return room(
            terrain: [Platform(0, end + 130, 30)] + ledges,
            destination: Position(end, 30),
            challenge: .clues(markers)
        )
    }

    private static func switches(_ levers: [Double], crossing: Double, span: Double, end: Double) -> StoryRoom {
        room(
            terrain: [Platform(0, crossing, 30), Platform(crossing + span, end + 130, 30)],
            bridge: Platform(crossing, crossing + span, 30),
            destination: Position(end, 30),
            challenge: .switches(levers.map { Position($0, 30) })
        )
    }

    private static func ferry(
        edge: Double, farBank: Double, boat: (Double, Double, Double, Double, Double), end: Double
    ) -> StoryRoom {
        room(
            terrain: [Platform(0, edge, 30), Platform(farBank, end + 130, 30)],
            destination: Position(end, 30),
            supports: [MovingPlatform(center: Platform(boat.0, boat.1, boat.2), travel: boat.3, period: boat.4)],
            challenge: .ferry
        )
    }

    private static func room(
        terrain: [Platform], bridge: Platform = .init(0, 0, 30), destination: Position,
        supports: [MovingPlatform] = [], challenge: StoryRoomChallenge,
        enemies: [ClockworkEnemy] = [], firePickups: [Position]? = nil
    ) -> StoryRoom {
        let unused = Position(-100, -100)
        let level = Level(terrain: terrain, bridge: bridge, button: unused, plank: unused,
                          repair: unused, destination: destination, movingTerrain: supports,
                          enemies: enemies, firePickups: firePickups)
        return StoryRoom(level: level, challenge: challenge)
    }
}
