public enum StoryRoomChallenge {
    case bridgeRepair
    case clues([Position])
    case ferry
    case switches([Position])

    public var isBridgeRepair: Bool {
        if case .bridgeRepair = self { return true }
        return false
    }

    public var targets: [Position] {
        switch self {
        case .clues(let positions), .switches(let positions): return positions
        default: return []
        }
    }

    public var introKey: String? {
        switch self {
        case .bridgeRepair: return nil
        case .clues: return "story.room.clues.title"
        case .ferry: return "story.room.ferry.title"
        case .switches: return "story.room.switches.title"
        }
    }

    public var hintKey: String? {
        switch self {
        case .bridgeRepair: return nil
        case .clues: return "story.room.clues.hint"
        case .ferry: return "story.room.ferry.hint"
        case .switches: return "story.room.switches.hint"
        }
    }

    public var interactionTitleKey: String? {
        if case .switches = self { return "story.room.switches.control" }
        return nil
    }

    fileprivate var usesBridge: Bool {
        if case .switches = self { return true }
        return false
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

/// Hand-authored second rooms. The first prototype tutorial alone keeps its original layout.
/// Room 10 of each world adds a separate, lower-pressure coda after its main final challenge.
enum StoryRoomCatalog {
    static func extra(for stage: StoryStageID) -> [StoryRoom] {
        let rooms: [[StoryRoom]]
        switch stage.world {
        case .toyRoom: rooms = toy
        case .pillowForest: rooms = forest
        case .nightStation: rooms = station
        }
        return rooms.indices.contains(stage.number - 1) ? rooms[stage.number - 1] : []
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
        supports: [MovingPlatform] = [], challenge: StoryRoomChallenge
    ) -> StoryRoom {
        let unused = Position(-100, -100)
        let level = Level(terrain: terrain, bridge: bridge, button: unused, plank: unused,
                          repair: unused, destination: destination, movingTerrain: supports)
        return StoryRoom(level: level, challenge: challenge)
    }
}
