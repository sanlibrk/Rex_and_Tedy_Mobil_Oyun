import Foundation

public enum StoryWorld: Int, Codable, CaseIterable {
    case toyRoom = 1
    case pillowForest
    case nightStation

    public var titleKey: String { "story.world.\(rawValue)" }
}

public enum StoryObjective: String {
    case repairBridge
    case crossCanopy
    case switchTracks

    public var interactionTitleKey: String {
        switch self {
        case .repairBridge: return "control.repair"
        case .crossCanopy: return "story.control.tie"
        case .switchTracks: return "story.control.switch"
        }
    }

    public var interactionHintKey: String {
        switch self {
        case .repairBridge: return "hint.repair"
        case .crossCanopy: return "story.hint.tie"
        case .switchTracks: return "story.hint.switch"
        }
    }
}

public struct StoryStageID: Hashable, Codable {
    public let world: StoryWorld
    public let number: Int

    public init(world: StoryWorld, number: Int) {
        self.world = world
        self.number = number
    }

    fileprivate var saveKey: String { "\(world.rawValue)-\(number)" }
}

public struct StoryStage {
    public let id: StoryStageID
    public let objective: StoryObjective
    public let level: Level

    /// Stable first layout remains available for callers and previous level tests.
    public var rooms: [StoryRoom] {
        [StoryRoom(level: level, challenge: .bridgeRepair)] + StoryRoomCatalog.extra(for: id)
    }

    public var isWorldFinale: Bool { id.number == 10 }
    public var isFinale: Bool { id.world == .nightStation && isWorldFinale }
    public var completionStoryKey: String? { isWorldFinale ? "story.world.\(id.world.rawValue).ending" : nil }
    public var titleKey: String { "story.stage.\(id.world.rawValue).\(id.number)" }
}

public enum StoryCampaign {
    public static var first: StoryStage { levels[0] }
    public static func stage(_ id: StoryStageID) -> StoryStage? { levels.first { $0.id == id } }
    public static func next(after id: StoryStageID) -> StoryStage? {
        guard let index = levels.firstIndex(where: { $0.id == id }),
              index + 1 < levels.count else { return nil }
        return levels[index + 1]
    }

    // Route notes are ordered as authored scenes, not random seeds. Each row
    // defines an approach, its pickup platforms and a distinct escape sequence.
    public static let levels: [StoryStage] = [
        StoryStage(id: .init(world: .toyRoom, number: 1), objective: .repairBridge, level: .lostButton)
    ] + (toy + forest + station).map { $0.compile() }

    private struct Landing {
        let width: Int
        let gapAfter: Int
        let height: Int

        init(_ width: Int, _ gapAfter: Int, _ height: Int = 30) {
            self.width = width
            self.gapAfter = gapAfter
            self.height = height
        }
    }

    private struct Draft {
        let id: StoryStageID
        let objective: StoryObjective
        let clue: Int
        let crossing: Int
        let bridgeWidth: Int
        let crates: [Platform]
        let shortcut: MovingPlatform?
        let exits: [Landing]
        let pace: Int

        func compile() -> StoryStage {
            let landing = crossing + bridgeWidth
            var x = landing
            var terrain = [Platform(0, Double(crossing), 30)] + crates
            for region in exits {
                terrain.append(.init(Double(x), Double(x + region.width), Double(region.height)))
                x += region.width + region.gapAfter
            }
            let last = terrain[terrain.count - 1]
            let pickup = crates[crates.count - 1]
            return StoryStage(id: id, objective: objective, level: Level(
                terrain: terrain, bridge: .init(Double(crossing), Double(landing), 30),
                button: .init(Double(clue), 30),
                plank: .init((pickup.x0 + pickup.x1) / 2, pickup.y),
                repair: .init(Double(crossing - 42), 30), destination: .init(last.x1 - 90, last.y),
                movingTerrain: shortcut.map { [$0] } ?? [],
                runSpeed: Double(pace), chaseSpeed: Double(pace - 54)
            ))
        }
    }

    private static func stage(
        _ world: StoryWorld, _ number: Int, _ clue: Int, _ crossing: Int, _ bridge: Int,
        _ crates: [Platform], _ exits: [Landing], speed: Int, ferry: MovingPlatform? = nil
    ) -> Draft {
        let objective: StoryObjective
        switch world {
        case .toyRoom: objective = .repairBridge
        case .pillowForest: objective = .crossCanopy
        case .nightStation: objective = .switchTracks
        }
        return Draft(id: .init(world: world, number: number), objective: objective, clue: clue,
                     crossing: crossing, bridgeWidth: bridge, crates: crates,
                     shortcut: ferry, exits: exits, pace: speed)
    }

    private static func moving(_ from: Double, _ to: Double, _ height: Double,
                               travel: Double, period: Double) -> MovingPlatform {
        MovingPlatform(center: Platform(from, to, height), travel: travel, period: period)
    }

    private static let toy: [Draft] = [
        // Drawer runners: a broad landing gives room to learn a delayed jump.
        stage(.toyRoom, 2, 250, 1170, 120,
              [.init(395, 540, 94), .init(575, 740, 139)],
              [.init(340, 90), .init(460, 105), .init(720, 0)], speed: 276),
        // Under the desk: rising escape platforms teach jumping up, then down.
        stage(.toyRoom, 3, 220, 1240, 100,
              [.init(400, 575, 92), .init(618, 760, 146)],
              [.init(430, 90), .init(300, 95, 54), .init(380, 100, 70), .init(470, 0, 42)], speed: 280),
        // Spool yard: longer gaps alternate with long recovery platforms.
        stage(.toyRoom, 4, 310, 1440, 145,
              [.init(520, 660, 88), .init(706, 860, 135), .init(910, 1070, 178)],
              [.init(390, 115), .init(520, 90), .init(350, 125), .init(530, 0)], speed: 286),
        // Block tower: climb three steps; the return road runs beneath them.
        stage(.toyRoom, 5, 295, 1610, 148,
              [.init(475, 640, 103), .init(690, 845, 158), .init(884, 1055, 210)],
              [.init(460, 100), .init(320, 90, 60), .init(320, 105, 83), .init(510, 0, 57)], speed: 290),
        // Paper lanterns: short landing, then a wide reset window.
        stage(.toyRoom, 6, 385, 1700, 135,
              [.init(620, 765, 96), .init(825, 980, 147), .init(1013, 1165, 189)],
              [.init(420, 120), .init(270, 125, 43), .init(595, 115), .init(470, 115, 65), .init(480, 0, 42)], speed: 294),
        // Curtain ledges: elevated route peaks and returns to floor.
        stage(.toyRoom, 7, 340, 1760, 155,
              [.init(570, 740, 79), .init(777, 938, 144), .init(983, 1140, 192), .init(1185, 1310, 219)],
              [.init(425, 130), .init(320, 105, 60), .init(400, 125, 84), .init(410, 110, 53), .init(510, 0)], speed: 296),
        // Clockwork crossing: the escape starts easy and tightens late.
        stage(.toyRoom, 8, 410, 1920, 145,
              [.init(650, 810, 104), .init(851, 1020, 155), .init(1069, 1215, 210), .init(1260, 1440, 250)],
              [.init(590, 100), .init(370, 130), .init(342, 120, 66), .init(350, 135, 45), .init(450, 0)], speed: 302),
        // Toy-box rim: upward and downward landings alternate.
        stage(.toyRoom, 9, 445, 1970, 168,
              [.init(610, 784, 87), .init(825, 965, 139), .init(1027, 1183, 193), .init(1229, 1395, 248)],
              [.init(465, 130), .init(430, 110, 70), .init(290, 140, 37), .init(450, 135, 66), .init(490, 0, 47)], speed: 306),
        // Above the toy room: all introductory crossing shapes in succession.
        stage(.toyRoom, 10, 480, 2115, 172,
              [.init(740, 920, 94), .init(965, 1105, 148), .init(1146, 1300, 207), .init(1345, 1525, 260)],
              [.init(485, 135), .init(335, 125, 65), .init(310, 140, 85), .init(405, 130, 57), .init(430, 135, 40), .init(560, 0)], speed: 310)
    ]

    private static let forest: [Draft] = [
        stage(.pillowForest, 1, 225, 1340, 140,
              [.init(395, 560, 91), .init(600, 745, 136), .init(782, 945, 170)],
              [.init(510, 110), .init(365, 120, 64), .init(381, 100, 46), .init(590, 0)],
              speed: 291, ferry: moving(225, 345, 86, travel: 25, period: 3.4)),
        stage(.pillowForest, 2, 365, 1510, 155,
              [.init(495, 662, 93), .init(710, 865, 155), .init(906, 1067, 200)],
              [.init(490, 112), .init(280, 115, 39), .init(555, 136, 74), .init(570, 0, 53)],
              speed: 300, ferry: moving(505, 640, 36, travel: 18, period: 3)),
        stage(.pillowForest, 3, 300, 1710, 160,
              [.init(535, 690, 97), .init(740, 875, 143), .init(930, 1095, 190), .init(1130, 1295, 230)],
              [.init(390, 125), .init(480, 135, 61), .init(295, 133, 44), .init(510, 0, 70)],
              speed: 304, ferry: moving(1420, 1532, 91, travel: 40, period: 3.7)),
        stage(.pillowForest, 4, 455, 1745, 160,
              [.init(640, 795, 81), .init(832, 990, 140), .init(1025, 1175, 187), .init(1225, 1370, 215)],
              [.init(510, 119), .init(350, 131, 70), .init(420, 137, 80), .init(285, 112, 57), .init(480, 0)],
              speed: 307, ferry: moving(320, 415, 82, travel: 36, period: 3.2)),
        stage(.pillowForest, 5, 540, 1900, 175,
              [.init(740, 910, 96), .init(945, 1101, 153), .init(1143, 1299, 207), .init(1349, 1506, 259)],
              [.init(365, 132), .init(510, 142, 38), .init(315, 118, 78), .init(445, 140, 49), .init(480, 0, 63)],
              speed: 313, ferry: moving(255, 374, 90, travel: 42, period: 3.6)),
        stage(.pillowForest, 6, 405, 2050, 180,
              [.init(715, 853, 99), .init(910, 1064, 154), .init(1099, 1248, 211), .init(1291, 1459, 252), .init(1500, 1650, 295)],
              [.init(550, 129), .init(330, 125, 72), .init(310, 128, 103), .init(420, 145, 61), .init(620, 0)],
              speed: 316, ferry: moving(485, 590, 85, travel: 46, period: 3.8)),
        stage(.pillowForest, 7, 640, 2155, 182,
              [.init(820, 991, 87), .init(1027, 1193, 141), .init(1240, 1410, 194), .init(1455, 1600, 239), .init(1643, 1810, 285)],
              [.init(442, 133), .init(317, 146, 55), .init(390, 132, 90), .init(360, 139, 62), .init(370, 134, 38), .init(530, 0)],
              speed: 321, ferry: moving(365, 470, 104, travel: 54, period: 4.1)),
        stage(.pillowForest, 8, 525, 2290, 185,
              [.init(845, 1006, 96), .init(1048, 1218, 150), .init(1255, 1413, 211), .init(1459, 1618, 247), .init(1667, 1815, 292)],
              [.init(535, 140), .init(350, 149, 39), .init(325, 125, 75), .init(470, 132, 96), .init(330, 143, 64), .init(550, 0, 43)],
              speed: 324, ferry: moving(600, 720, 95, travel: 56, period: 4.3)),
        stage(.pillowForest, 9, 615, 2400, 190,
              [.init(910, 1080, 88), .init(1118, 1278, 149), .init(1324, 1480, 204), .init(1525, 1680, 259), .init(1719, 1890, 301)],
              [.init(474, 146), .init(302, 145, 66), .init(408, 130, 100), .init(350, 149, 76), .init(442, 142, 45), .init(605, 0)],
              speed: 327, ferry: moving(365, 490, 101, travel: 57, period: 4.4)),
        stage(.pillowForest, 10, 570, 2490, 202,
              [.init(930, 1080, 101), .init(1119, 1278, 157), .init(1330, 1495, 207), .init(1542, 1708, 263), .init(1745, 1930, 319)],
              [.init(447, 147), .init(382, 149, 63), .init(390, 146, 97), .init(335, 151, 70), .init(391, 141, 36), .init(700, 0)],
              speed: 332, ferry: moving(688, 810, 101, travel: 54, period: 4.3))
    ]

    private static let station: [Draft] = [
        stage(.nightStation, 1, 515, 1950, 176,
              [.init(732, 896, 98), .init(938, 1104, 147), .init(1148, 1310, 207)],
              [.init(520, 118), .init(390, 140), .init(333, 135, 59), .init(495, 119, 38), .init(690, 0)], speed: 313),
        stage(.nightStation, 2, 660, 2200, 192,
              [.init(915, 1078, 88), .init(1125, 1280, 144), .init(1323, 1482, 199), .init(1528, 1675, 255)],
              [.init(480, 144), .init(345, 132, 70), .init(482, 145, 47), .init(360, 147, 76), .init(635, 0, 42)], speed: 323),
        stage(.nightStation, 3, 745, 2420, 202,
              [.init(990, 1144, 93), .init(1185, 1344, 149), .init(1392, 1547, 193), .init(1597, 1770, 247)],
              [.init(450, 147), .init(400, 150, 61), .init(410, 131, 92), .init(330, 145, 68), .init(488, 155, 39), .init(600, 0)],
              speed: 329, ferry: moving(570, 710, 90, travel: 49, period: 3.7)),
        stage(.nightStation, 4, 680, 2630, 205,
              [.init(1020, 1172, 99), .init(1220, 1376, 154), .init(1424, 1582, 208), .init(1631, 1786, 260), .init(1838, 2000, 299)],
              [.init(610, 128), .init(330, 155, 55), .init(347, 150, 89), .init(398, 150, 65), .init(443, 149, 37), .init(610, 0)], speed: 334),
        stage(.nightStation, 5, 835, 2595, 213,
              [.init(1060, 1214, 95), .init(1257, 1414, 152), .init(1461, 1619, 213), .init(1654, 1819, 246), .init(1865, 2018, 300)],
              [.init(452, 157), .init(366, 153), .init(476, 145, 39), .init(333, 151, 76), .init(437, 156, 45), .init(640, 0)],
              speed: 337, ferry: moving(535, 682, 98, travel: 54, period: 3.8)),
        stage(.nightStation, 6, 700, 2850, 205,
              [.init(990, 1140, 98), .init(1189, 1350, 156), .init(1393, 1559, 207), .init(1607, 1765, 257), .init(1807, 1970, 310)],
              [.init(575, 150), .init(425, 148, 55), .init(343, 156, 76), .init(435, 163, 102), .init(320, 155, 66), .init(415, 153, 35), .init(670, 0)],
              speed: 339, ferry: moving(805, 902, 83, travel: 38, period: 3.9)),
        stage(.nightStation, 7, 885, 2930, 212,
              [.init(1145, 1305, 96), .init(1347, 1507, 155), .init(1549, 1701, 215), .init(1749, 1910, 266), .init(1955, 2110, 314)],
              [.init(488, 160), .init(362, 155, 62), .init(412, 162, 92), .init(400, 147, 58), .init(305, 165, 35), .init(530, 153, 70), .init(655, 0, 46)], speed: 342),
        stage(.nightStation, 8, 850, 3100, 220,
              [.init(1180, 1340, 98), .init(1380, 1541, 145), .init(1589, 1745, 198), .init(1792, 1950, 248), .init(1994, 2155, 307)],
              [.init(590, 149), .init(338, 167, 64), .init(404, 154, 84), .init(351, 160, 58), .init(487, 168, 31), .init(359, 165, 63), .init(680, 0, 49)],
              speed: 345, ferry: moving(520, 655, 89, travel: 53, period: 4.3)),
        stage(.nightStation, 9, 950, 3280, 226,
              [.init(1270, 1420, 92), .init(1470, 1630, 146), .init(1679, 1839, 204), .init(1885, 2045, 255), .init(2092, 2250, 311)],
              [.init(559, 160), .init(430, 165, 57), .init(340, 163, 88), .init(470, 170, 104), .init(340, 167, 66), .init(450, 155, 43), .init(690, 0)],
              speed: 349, ferry: moving(765, 893, 92, travel: 43, period: 4.2)),
        stage(.nightStation, 10, 1100, 3490, 230,
              [.init(1390, 1545, 95), .init(1587, 1754, 152), .init(1800, 1966, 208), .init(2015, 2175, 264), .init(2216, 2380, 317)],
              [.init(670, 160), .init(352, 169, 66), .init(410, 166, 104), .init(350, 174, 75), .init(404, 174, 43), .init(480, 160, 76), .init(730, 0, 52)],
              speed: 352, ferry: moving(848, 980, 98, travel: 49, period: 4.4))
    ]
}

public struct StoryProgress: Equatable {
    public private(set) var cleared: Set<StoryStageID> = []

    public init() {}

    fileprivate init(stored: [String]) {
        // Only retain a contiguous prefix of known authored stages.
        let known = Set(stored)
        cleared = Set(StoryCampaign.levels.prefix { known.contains($0.id.saveKey) }.map(\.id))
    }

    public func isUnlocked(_ id: StoryStageID) -> Bool {
        guard let index = StoryCampaign.levels.firstIndex(where: { $0.id == id }) else { return false }
        return index == 0 || cleared.contains(StoryCampaign.levels[index - 1].id)
    }

    @discardableResult
    public mutating func complete(_ id: StoryStageID) -> Bool {
        guard isUnlocked(id) else { return false }
        return cleared.insert(id).inserted
    }
}

public struct StoryProgressStore {
    private let storage: UserDefaults
    private let key = "RexAndTeddy.story.progress.v1"

    public init(storage: UserDefaults = .standard) { self.storage = storage }

    public func load() -> StoryProgress {
        StoryProgress(stored: storage.stringArray(forKey: key) ?? [])
    }

    public func save(_ progress: StoryProgress) {
        storage.set(progress.cleared.map(\.saveKey).sorted(), forKey: key)
    }

    public func reset() { storage.removeObject(forKey: key) }
}
