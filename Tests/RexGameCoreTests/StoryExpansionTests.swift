import Foundation
import XCTest
@testable import RexGameCore

final class StoryExpansionTests: XCTestCase {
    private let tick = 1.0 / 60.0

    func testEachChapterHasDistinctBeatsAndRescuesStrandedToys() throws {
        let stages = StoryCampaign.levels
        XCTAssertEqual(stages.count, 30)
        XCTAssertEqual(Set(stages.map(\.id)).count, 30)
        let extended = stages.flatMap { StoryRoomCatalog.expanded(for: $0.id) }
        XCTAssertGreaterThanOrEqual(extended.count, 90)
        XCTAssertLessThan(extended.count, 110)
        XCTAssertEqual(stages.flatMap(\.rooms).count, extended.count + 1)
        XCTAssertGreaterThan(extended.filter { if case .sentries = $0.challenge { return true }; return false }.count, 10)
        XCTAssertEqual(extended.filter { $0.challenge.isGuardian }.count, 3)
        XCTAssertGreaterThan(extended.filter { $0.challenge.isCargo }.count, 10)
        let crossingRooms = extended.filter { if case .ferry = $0.challenge { return true }; return false }
        let ferries = crossingRooms.flatMap { $0.level.movingTerrain }
        XCTAssertGreaterThanOrEqual(ferries.count, 32)
        XCTAssertTrue(crossingRooms.allSatisfy { $0.level.movingTerrain.count >= 2 })
        XCTAssertTrue(ferries.contains { $0.phaseOffset == 0.5 })
        XCTAssertTrue(ferries.contains { $0.phaseOffset == 0 })
        XCTAssertTrue(ferries.allSatisfy { $0.travel >= 68 })
        for world in [StoryWorld.toyRoom, .pillowForest] {
            XCTAssertTrue(StoryCampaign.stage(.init(world: world, number: 10))?.rooms.last?.challenge.isGuardian == true)
        }
        XCTAssertTrue(stages.allSatisfy { (3...4).contains($0.rooms.count) })
        for stage in stages {
            let kinds = stage.rooms.map { $0.challenge.introKey ?? "chase" }
            XCTAssertEqual(Set(kinds).count, kinds.count, "Repeated mechanic in chapter")
        }
        let signatures = extended.map { room in
            room.level.terrain.map { "\($0.x0),\($0.x1),\($0.y)" }.joined(separator: "/")
        }
        XCTAssertEqual(Set(signatures).count, extended.count)

        let finale = try XCTUnwrap(stages.last)
        let end = try XCTUnwrap(finale.rooms.last)
        guard case .switches(let order) = end.challenge else {
            return XCTFail("The rescue must end at a physical shutter, not just a text panel.")
        }
        XCTAssertGreaterThanOrEqual(order.count, 6)
        XCTAssertGreaterThan(end.level.bridge.x1 - end.level.bridge.x0, 210)
        XCTAssertLessThan(end.level.bridge.x1, end.level.destination.x)
        XCTAssertTrue(end.level.terrain.contains {
            $0.x0 < end.level.destination.x && $0.x1 > end.level.destination.x && $0.y == end.level.destination.y
        })
        let allChases = extended.filter { $0.challenge.isBridgeRepair }
        XCTAssertGreaterThanOrEqual(allChases.count, 7)
        XCTAssertTrue(allChases.allSatisfy { $0.level.chaseSpeed > $0.level.runSpeed })
    }

    func testEveryAddedRoomIsReachableThroughOrdinaryFixedStepInputs() {
        var fastest = Double.infinity
        var slowest = 0.0
        var minimumJumps = Int.max
        var totalJumps = 0
        var ferryLandings = 0
        var ferryWaitTicks = 0
        var defeated = 0
        var count = 0
        for stage in StoryCampaign.levels {
            let route = stage.rooms
            var chapterSeconds = 0.0
            var chapterJumps = 0
            var collectedOnRoute = 0
            var bankedEnemies = 0
            for (index, room) in route.enumerated() {
                let tag = "world=\(stage.id.world.rawValue) chapter=\(stage.id.number) addedRoom=\(index + 1)"
                do {
                    let observed = try traverse(room)
                    XCTAssertEqual(observed.game.phase, .finished, tag)
                    if case .ferry = room.challenge {
                        XCTAssertEqual(observed.ferries, room.level.movingTerrain.count, tag)
                        ferryLandings += observed.ferries
                        ferryWaitTicks += observed.ferryWaitTicks
                    }
                    if index + 1 < route.count {
                        let next = try XCTUnwrap(ChapterCheckpoint.advancing(stage:stage,roomIndex:index,
                            bankedButtons:collectedOnRoute,bankedEnemies:bankedEnemies,bankedActiveTime:chapterSeconds,
                            finished:observed.game,hearts:ChapterHearts(remaining:2),spent:[.moonLeap]))
                        XCTAssertEqual(next.roomIndex,index+1,tag)
                        XCTAssertEqual(next.bankedButtons,collectedOnRoute+observed.game.collectedButtonIndices.count,tag)
                        XCTAssertEqual(next.bankedEnemies,bankedEnemies+observed.game.disabledEnemies.count,tag)
                        XCTAssertEqual(next.activeTime,chapterSeconds+observed.game.activePlayTime,accuracy:0.0001,tag)
                        XCTAssertEqual(next.remainingHearts,2,tag)
                        XCTAssertEqual(next.spentCampaignAbilities,[.moonLeap],tag)
                        XCTAssertNil(next.lossReason,tag)
                    }
                    chapterSeconds += observed.game.elapsed
                    chapterJumps += observed.jumps
                    collectedOnRoute += observed.game.collectedButtonIndices.count
                    bankedEnemies += observed.game.disabledEnemies.count
                    defeated += observed.game.disabledEnemies.count
                    count += 1
                } catch {
                    XCTFail("\(tag) \(error)")
                }
            }
            print("World \(stage.id.world.rawValue) chapter \(stage.id.number): \(String(format: "%.1f", chapterSeconds)) added gameplay seconds, \(chapterJumps) jumps")
            // Even ignoring pickups in the original opening/coda rooms, the
            // ordinary traversal must provide enough buttons to earn a star.
            let rules = stage.ratingRules
            XCTAssertGreaterThanOrEqual(collectedOnRoute, rules.minimumButtonsForOneStar, "Chapter \(stage.id) minimum route pickups")
            fastest = min(fastest, chapterSeconds)
            slowest = max(slowest, chapterSeconds)
            totalJumps += chapterJumps
            minimumJumps = min(minimumJumps, chapterJumps)
        }
        print("Verified \(count) added rooms; \(totalJumps) jumps; \(ferryLandings) ferry landings; \(ferryWaitTicks) actual waiting ticks; added chapter ranges \(String(format: "%.1f–%.1f", fastest, slowest)) seconds.")
        // Measured engine time for one clean solution, not wall-clock testing
        // or a public promise about how fast a player completes the chapters.
        XCTAssertGreaterThanOrEqual(fastest, 15)
        XCTAssertLessThan(slowest, 240)
        XCTAssertGreaterThanOrEqual(minimumJumps, 1)
        XCTAssertGreaterThanOrEqual(ferryLandings, 32)
        XCTAssertGreaterThan(ferryWaitTicks, 120, "Timed crossings must require real waiting, not just ordinary jumps")
        XCTAssertGreaterThanOrEqual(defeated, 5)
    }

    func testMasteryChaptersCanActuallyEarnRequiredStarsThroughFixedStepRoutes() throws {
        for milestone in StoryMilestone.allCases {
            let stage = try XCTUnwrap(StoryCampaign.stage(milestone.earnedAfter))
            var time = 0.0
            var buttons = 0
            for (i,room) in stage.rooms.enumerated() {
                let player = try traverse(room, mastery: true)
                XCTAssertEqual(player.game.phase,.finished)
                if milestone.requiredStars == 3 {
                    XCTAssertEqual(player.game.collectedButtonIndices.count,player.game.bonusButtons.count,
                                   "Mastery chapter \(stage.id) room \(i+1)")
                }
                time += player.game.activePlayTime
                buttons += player.game.collectedButtonIndices.count
            }
            let grade = stage.ratingRules.rate(activeTime:time,buttonsCollected:buttons)
            print("Mastery \(milestone.rawValue): \(grade.stars) stars; \(buttons)/\(stage.ratingRules.totalButtons) buttons; \(time)s")
            XCTAssertGreaterThanOrEqual(grade.stars,milestone.requiredStars)
        }
    }

    func testMissedLaterJumpIsRecoverableAndEarlyRepairHasEscapeMargin() throws {
        let stage = try XCTUnwrap(StoryCampaign.stage(.init(world: .nightStation, number: 9)))
        let chase = try XCTUnwrap(stage.rooms.first { $0.challenge.isBridgeRepair })
        var player = Player(game: Adventure(level: chase.level, challenge: chase.challenge))
        player.game.start()
        try completeChase(&player, repairBefore: 44)
        XCTAssertEqual(player.game.phase, .finished)
        XCTAssertGreaterThan(player.game.position.x - player.game.collapseX, 8)
        XCTAssertLessThan(player.game.position.x - player.game.collapseX, 45)

        // The late chapter now has a timed moving crossing instead of a
        // fixed ledge route. Walking into its gap still must cost a heart.
        let steep = try XCTUnwrap(stage.rooms.first {
            if case .ferry = $0.challenge { return true }
            return false
        })
        XCTAssertGreaterThanOrEqual(steep.level.movingTerrain.count, 2)
        var attempt = Adventure(level: steep.level, challenge: steep.challenge)
        attempt.start()
        for _ in 0..<220 where attempt.phase != .lost {
            attempt.step(tick, input: Controls(direction: 1))
        }
        XCTAssertEqual(attempt.phase, .lost)
        attempt.retry()
        XCTAssertEqual(attempt.position, steep.level.spawn)
        XCTAssertEqual(attempt.completedTargets, 0)
    }

    /// Run with REX_REPLAY_DIR=/some/writable/directory to export fixture arrays:
    /// [number of ticks, direction (-1…1), jump (0/1), interact (0/1)].
    /// Each compact run replays on the real game's 60 Hz fixed-step input API.
    func testPreviewRoutesCanBeExportedAndReplayed() throws {
        let forest = try XCTUnwrap(StoryCampaign.stage(.init(world: .pillowForest, number: 7)))
        let chase = try XCTUnwrap(forest.rooms.dropFirst().firstIndex(where: { $0.challenge.isBridgeRepair }))
        let finale = try XCTUnwrap(StoryCampaign.levels.last)
        let clips = [
            ("tutorial", StoryCampaign.first, 0),
            ("chase", forest, chase),
            ("shutter", finale, finale.rooms.count - 1)
        ]
        for (name, stage, index) in clips {
            let room = stage.rooms[index]
            let solution = try traverse(room, record: true)
            var manual = Adventure(level: room.level, challenge: room.challenge)
            manual.start()
            for chunk in solution.trace {
                for _ in 0..<chunk[0] {
                    manual.step(tick, input: Controls(direction: Double(chunk[1]), jump: chunk[2] == 1, interact: chunk[3] == 1))
                }
            }
            XCTAssertEqual(manual.phase, .finished, name)
            XCTAssertEqual(manual.position, solution.game.position, name)
            XCTAssertEqual(manual.completedTargets, solution.game.completedTargets, name)
            XCTAssertEqual(manual.elapsed, solution.game.elapsed, accuracy: 0.000_1, name)
            if let folder = ProcessInfo.processInfo.environment["REX_REPLAY_DIR"] {
                let url = URL(fileURLWithPath: folder, isDirectory: true)
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                let payload = PreviewRoute(world: stage.id.world.rawValue, chapter: stage.id.number, roomIndex: index, controls: solution.trace)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                try encoder.encode(payload).write(to: url.appendingPathComponent(name + ".json"))
            }
        }
    }

    private struct PreviewRoute: Encodable {
        let world: Int
        let chapter: Int
        let roomIndex: Int
        let controls: [[Int]]
    }

    private struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ message: String, _ game: Adventure) {
            description = "\(message): phase \(game.phase), x \(String(format: "%.1f", game.position.x)), y \(String(format: "%.1f", game.position.y)), t \(String(format: "%.2f", game.elapsed))"
        }
    }

    private struct Player {
        var game: Adventure
        var jumps = 0
        var ferries = 0
        var ferryWaitTicks = 0
        var record = false
        var mastery = false
        var trace: [[Int]] = []
        var terminal: Bool { game.phase == .lost || game.phase == .finished }
    }

    private func traverse(_ room: StoryRoom, record: Bool = false, mastery: Bool = false) throws -> Player {
        var player = Player(game: Adventure(level: room.level, challenge: room.challenge), record: record, mastery: mastery)
        player.game.start()
        if room.challenge.isBridgeRepair {
            try completeChase(&player)
            return player
        }
        if !room.challenge.sentryLanes.isEmpty {
            try completeSentryRoom(&player, room: room)
            return player
        }
        if room.challenge.isCargo {
            try completeCargo(&player, room: room)
            return player
        }
        if room.challenge.relayGates.contains(where: { $0.requiresFlame }) {
            try completeTeamWorkshop(&player, room: room)
            return player
        }
        let banks = room.level.terrain.filter { candidate in
            !room.level.terrain.contains {
                $0.x0 < candidate.x0 && $0.x1 > candidate.x1
            }
        }.sorted { $0.x0 < $1.x0 }
        var bankIndex = 0
        if player.mastery { try collectBankButtons(&player, bank:banks[0]) }
        if case .clues(let order) = room.challenge {
            for (index, marker) in order.enumerated() {
                let bank = try containing(marker, banks)
                try follow(&player, banks, from: &bankIndex, to: bank)
                try walk(&player, to: marker.x)
                guard player.mastery ? player.game.completedTargets >= index + 1 : player.game.completedTargets == index + 1
                else { throw Failure("Clue not found in order", player.game) }
            }
        }
        if case .switches(let order) = room.challenge {
            for (index, marker) in order.enumerated() {
                let bank = try containing(marker, banks)
                try follow(&player, banks, from: &bankIndex, to: bank)
                try walk(&player, to: marker.x)
                step(&player, interact: true)
                guard player.game.completedTargets == index + 1 else { throw Failure("Lever not activated", player.game) }
                XCTAssertEqual(player.game.crossingOpen, index + 1 == order.count)
            }
        }
        if case .relay(let gates) = room.challenge {
            for (index, gate) in gates.enumerated() {
                let bank = try containing(gate.position, banks)
                try follow(&player, banks, from: &bankIndex, to: bank)
                try walk(&player, to: gate.position.x)
                if player.game.activeHero != gate.hero {
                    step(&player, swapHero: true)
                }
                step(&player, interact: true)
                guard player.game.completedTargets == index + 1 else { throw Failure("Teammate gate not activated", player.game) }
                XCTAssertEqual(player.game.crossingOpen, index + 1 == gates.count)
            }
        }
        try follow(&player, banks, from: &bankIndex, to: banks.count - 1)
        try walk(&player, to: room.level.destination.x)
        guard player.game.phase == .finished else { throw Failure("Exit not reached", player.game) }
        return player
    }

    private func completeTeamWorkshop(_ player: inout Player, room: StoryRoom) throws {
        let ground = room.level.terrain[0]
        for (index, gate) in room.challenge.relayGates.enumerated() {
            if gate.requiresFlame {
                try walk(&player, to: gate.position.x - 70)
                try land(&player, expected: ground)
                if player.game.activeHero != .rex { step(&player, swapHero: true) }
                // Interact alone cannot cheat the fire signal.
                step(&player, interact: true)
                XCTAssertEqual(player.game.completedTargets, index)
                for _ in 0..<110 where player.game.fireAmmo == 0 { step(&player) }
                step(&player, flame: true)
            } else {
                try walk(&player, to: gate.position.x)
                try land(&player, expected: ground)
                if player.game.activeHero != .teddy { step(&player, swapHero: true) }
                step(&player, jump: true)
                let shelf = try XCTUnwrap(room.level.terrain.first {
                    $0.y == gate.position.y && $0.x0 <= gate.position.x && gate.position.x <= $0.x1
                })
                try land(&player, expected: shelf)
                step(&player, interact: true)
                if player.mastery {
                    let underneath = player.game.bonusButtons.filter {
                        $0.y == ground.y && abs($0.x-gate.position.x) < 80
                    }
                    try walk(&player,to:shelf.x1+18)
                    try land(&player,expected:ground)
                    for button in underneath { try walk(&player,to:button.x) }
                }
            }
            guard player.game.completedTargets == index + 1 else {
                throw Failure("Complementary skill did not activate gate", player.game)
            }
        }
        try walk(&player, to: room.level.destination.x)
        guard player.game.phase == .finished else { throw Failure("Workshop exit not reached", player.game) }
    }

    private func completeCargo(_ player: inout Player, room: StoryRoom) throws {
        for (index, station) in room.challenge.cargoStations.enumerated() {
            let startsLeft = station.plate.x > station.origin.x
            try walk(&player, to: station.origin.x - 55)
            if !startsLeft {
                try leap(&player, to: station.origin.x + 55)
                try land(&player, expected: room.level.terrain[0])
            }
            try walk(&player, to: station.plate.x + (startsLeft ? -18 : 18))
            guard player.game.cargoCompleted.contains(index) else { throw Failure("Crate did not settle", player.game) }
        }
        guard player.game.crossingOpen else { throw Failure("Pressure plates did not open bridge", player.game) }
        try walk(&player, to: room.level.destination.x)
        guard player.game.phase == .finished else { throw Failure("Cargo exit not reached", player.game) }
    }

    private func completeSentryRoom(_ player: inout Player, room: StoryRoom) throws {
        let lanes = room.challenge.sentryLanes
        let gates = room.challenge.relayGates
        for (index, lane) in lanes.enumerated() {
            try walk(&player, to: lane.start - 22)
            let target = lane.end + 22
            let duration = (target - player.game.position.x + 4) / 210 + 0.08
            var waited = 0
            while !lane.clearWindow(at: player.game.elapsed, for: duration), !player.terminal,
                  waited < Int(lane.period / tick) + 5 {
                step(&player); waited += 1
            }
            guard lane.clearWindow(at: player.game.elapsed, for: duration) else {
                throw Failure("No safe crossing window", player.game)
            }
            try walk(&player, to: target)
            if gates.indices.contains(index) {
                let gate = gates[index]
                try walk(&player, to: gate.position.x)
                if player.game.activeHero != gate.hero { step(&player, swapHero: true) }
                step(&player, interact: true)
                guard player.game.completedTargets == index + 1 else {
                    throw Failure("Guardian relay not activated", player.game)
                }
            }
        }
        if room.challenge.isGuardian && !player.game.crossingOpen {
            throw Failure("Guardian did not open the final bridge", player.game)
        }
        try walk(&player, to: room.level.destination.x)
        guard player.game.phase == .finished else { throw Failure("Sentry exit not reached", player.game) }
    }

    private func containing(_ position: Position, _ banks: [Platform]) throws -> Int {
        try XCTUnwrap(banks.firstIndex { $0.x0 < position.x && position.x < $0.x1 && $0.y == position.y })
    }

    private func follow(_ player: inout Player, _ banks: [Platform], from index: inout Int, to goal: Int) throws {
        while index != goal && !player.terminal {
            let next = index + (goal > index ? 1 : -1)
            let current = banks[index]
            let target = banks[next]
            let right = next > index
            let edge = right ? current.x1 : current.x0
            let otherEdge = right ? target.x0 : target.x1
            let direction = right ? 1.0 : -1.0
            let gap = abs(otherEdge - edge)
            if right, let ferry = player.game.level.movingTerrain.first(where: { $0.center.x0 > edge && $0.center.x1 < otherEdge }) {
                try board(&player, from: current, to: target, using: ferry)
            } else if player.game.crossingOpen && player.game.level.bridge.x0 == min(edge, otherEdge)
                && player.game.level.bridge.x1 == max(edge, otherEdge) {
                try walk(&player, to: otherEdge + 25 * direction)
            } else {
                try walk(&player, to: edge - 27 * direction)
                try leap(&player, to: otherEdge + min(26, gap / 4) * direction)
                try land(&player, expected: target)
            }
            index = next
            if player.mastery { try collectBankButtons(&player, bank: banks[index]) }
        }
    }

    private func collectBankButtons(_ player: inout Player, bank: Platform) throws {
        let points = player.game.bonusButtons.enumerated().filter { i,p in
            !player.game.collectedButtonIndices.contains(i) && p.x >= bank.x0+16 && p.x <= bank.x1-16
        }.sorted { $0.element.y < $1.element.y }
        for (i,point) in points where !player.game.collectedButtonIndices.contains(i) {
            if point.y == bank.y {
                try walk(&player,to:point.x)
                continue
            }
            guard let shelf = player.game.level.terrain.first(where: {
                $0.y == point.y && $0.x0 >= bank.x0 && $0.x1 <= bank.x1 &&
                $0.x0 <= point.x && $0.x1 >= point.x
            }) else { continue }
            try walk(&player,to:point.x)
            step(&player,jump:true)
            try land(&player,expected:shelf)
            let exit = shelf.x1+12 <= bank.x1-12 ? shelf.x1+12 : shelf.x0-12
            try walk(&player,to:exit)
            try land(&player,expected:bank)
        }
    }

    private func jumpTime(rise: Double) -> Double {
        // Candidate windows only. The real engine, not this estimate, decides
        // whether the collision lands and whether the room can complete.
        (479 + sqrt(479 * 479 - 2100 * rise)) / 1050
    }

    private func board(_ player: inout Player, from bank: Platform, to target: Platform, using ferry: MovingPlatform) throws {
        try walk(&player, to: bank.x1 - 24)
        let flight = jumpTime(rise: ferry.center.y - bank.y)
        var boardAt: Double?
        for _ in 0..<Int(ferry.period / tick) + 5 {
            let future = ferry.platform(at: player.game.elapsed + flight)
            let x = min(future.x1 - 23, max(future.x0 + 23, (ferry.center.x0 + ferry.center.x1) / 2))
            if 40 < x - player.game.position.x && x - player.game.position.x < 210 * flight - 15 {
                boardAt = x
                break
            }
            player.ferryWaitTicks += 1
            step(&player)
        }
        guard let boardAt else { throw Failure("No ferry boarding window", player.game) }
        try leap(&player, to: boardAt)
        for _ in 0..<75 where !player.game.grounded && !player.terminal { step(&player) }
        guard player.game.grounded, abs(player.game.position.y - ferry.center.y) < 0.01
        else { throw Failure("Missed ferry", player.game) }
        player.ferries += 1
        let disembark = target.x0 + 24
        let exitFlight = jumpTime(rise: target.y - ferry.center.y)
        for _ in 0..<Int(ferry.period / tick) + 5 {
            if disembark - player.game.position.x < 210 * exitFlight - 12 { break }
            player.ferryWaitTicks += 1
            step(&player)
            guard player.game.grounded else { throw Failure("Ferry did not carry the player", player.game) }
        }
        try leap(&player, to: disembark)
        try land(&player, expected: target)
    }

    private func completeChase(_ player: inout Player, repairBefore: Double = 0) throws {
        let level = player.game.level
        try walk(&player, to: level.button.x + 18)
        let stairs = level.terrain.filter { $0.x0 > 0 && $0.x1 < level.bridge.x0 && $0.y > 30 }
            .sorted { $0.x0 < $1.x0 }
        for (i, stair) in stairs.enumerated() {
            try walk(&player, to: i == 0 ? stair.x0 - 58 : stairs[i - 1].x1 - 20)
            try leap(&player, to: stair.x0 + 43)
            try land(&player, expected: stair)
        }
        try walk(&player, to: level.plank.x)
        try walk(&player, to: level.repair.x - repairBefore)
        try land(&player, expected: level.terrain[0])
        step(&player, interact: true)
        guard player.game.phase == .escape else { throw Failure("Chase did not start", player.game) }
        let escapes = level.terrain.filter { $0.x0 >= level.bridge.x1 }.sorted { $0.x0 < $1.x0 }
        for (landing, next) in zip(escapes, escapes.dropFirst())
        where landing.x1 < next.x0 || landing.y < next.y {
            try walk(&player, to: landing.x1 - level.runSpeed * 0.24)
            step(&player, jump: true)
        }
        try walk(&player, to: level.destination.x)
        guard player.game.phase == .finished else { throw Failure("Could not finish chase", player.game) }
    }

    private func walk(_ player: inout Player, to target: Double) throws {
        let direction = player.game.position.x < target ? 1.0 : -1.0
        for _ in 0..<1800 {
            if player.terminal || (player.game.position.x - target) * direction >= 0 { break }
            let closeToy = player.game.level.enemies.enumerated().first { i,e in
                let p=e.position(at:player.game.elapsed)
                let ahead=(p.x-player.game.position.x)*direction
                return !player.game.disabledEnemies.contains(i) && player.game.grounded &&
                    abs(e.groundY-player.game.position.y)<5 && ahead > 43 && ahead < 75 &&
                    (target-p.x)*direction >= -10
            }
            if let (_,enemy) = closeToy {
                let p=enemy.position(at:player.game.elapsed)
                let aimReady=player.game.fireAmmo>0 && player.game.fireCooldownRemaining<=0 &&
                    p.y <= player.game.position.y+21
                if !aimReady && player.game.facing == direction { step(&player); continue }
            }
            step(&player, direction: direction)
        }
        guard player.game.phase != .lost, player.game.phase == .finished
            || (player.game.position.x - target) * direction >= 0 else { throw Failure("Could not travel to \(target)", player.game) }
    }

    private func leap(_ player: inout Player, to target: Double) throws {
        step(&player, direction: player.game.position.x < target ? 1 : -1, jump: true)
        try walk(&player, to: target)
    }

    private func land(_ player: inout Player, expected: Platform) throws {
        for _ in 0..<86 where !player.game.grounded && !player.terminal { step(&player) }
        if player.game.phase == .finished { return }
        guard player.game.grounded, abs(player.game.position.y - expected.y) < 0.01,
              player.game.position.x >= expected.x0, player.game.position.x <= expected.x1
        else { throw Failure("Could not land on \(expected)", player.game) }
    }

    private func step(_ player: inout Player, direction: Double = 0, jump: Bool = false, interact: Bool = false, swapHero: Bool = false, flame: Bool = false) {
        if jump { player.jumps += 1 }
        if player.record {
            XCTAssertFalse(swapHero || flame, "Legacy exported replay routes do not include relay rooms")
            let sample = [1, Int(direction), jump ? 1 : 0, interact ? 1 : 0]
            if let last = player.trace.last, last.dropFirst().elementsEqual(sample.dropFirst()) {
                player.trace[player.trace.count - 1][0] += 1
            } else {
                player.trace.append(sample)
            }
        }
        let facing = direction == 0 ? player.game.facing : direction
        let autoFire = !player.record && player.game.activeHero == .rex && player.game.grounded &&
            player.game.fireAmmo > 0 && player.game.fireCooldownRemaining <= 0 &&
            player.game.level.enemies.enumerated().contains { i,enemy in
                let p=enemy.position(at:player.game.elapsed)
                let ahead=(p.x-player.game.position.x)*facing
                return !player.game.disabledEnemies.contains(i) && ahead >= 25 && ahead <= 140 &&
                    abs(enemy.groundY-player.game.position.y)<5 && p.y <= player.game.position.y+21 && p.y+ClockworkEnemy.height>=player.game.position.y+27
            }
        player.game.step(tick, input: Controls(direction: direction, jump: jump, interact: interact,
                                              swapHero: swapHero, flame: flame || autoFire))
    }
}

final class StorefrontFixtureTests: XCTestCase {
    private struct Envelope: Codable {
        let records: [String: ChapterCheckpoint]
        let latest: StoryStageID
    }

    func testExportSyntheticCheckpointsForNativeStorefrontCapture() throws {
        let ids: [(StoryWorld, Int, (StoryRoomChallenge) -> Bool)] = [
            (.toyRoom, 1, { if case .relay = $0 { return true }; return false }),
            (.toyRoom, 2, { $0.isCargo }),
            (.toyRoom, 3, { if case .sentries = $0 { return true }; return false }),
            (.toyRoom, 4, { if case .clues = $0 { return true }; return false }),
            (.toyRoom, 10, { $0.isGuardian }),
            (.pillowForest, 1, { if case .ferry = $0 { return true }; return false }),
            (.nightStation, 4, { $0.isBridgeRepair }),
            (.nightStation, 10, { _ in false })
        ]
        var checkpoints: [String: ChapterCheckpoint] = [:]
        for (world, chapter, matches) in ids {
            let id = StoryStageID(world: world, number: chapter)
            let stage = try XCTUnwrap(StoryCampaign.stage(id))
            let index = stage.isFinale ? stage.rooms.count - 1 :
                try XCTUnwrap(stage.rooms.indices.dropFirst().first { matches(stage.rooms[$0].challenge) })
            let count = stage.rooms.prefix(index).reduce(0) { total, room in
                total + room.level.collectibleButtons(for: room.challenge).count / 2
            }
            let save = ChapterCheckpoint(stageID: id, roomIndex: index, bankedButtons: count,
                                         activeTime: Double(index * 14), remainingHearts: 3)
            XCTAssertTrue(save.isValid)
            checkpoints[id.saveKey] = save
        }
        XCTAssertEqual(checkpoints.count, 8)
        let combatID = StoryStageID(world: .toyRoom, number: 4)
        let combatSave = try XCTUnwrap(checkpoints[combatID.saveKey])
        let combatStage = try XCTUnwrap(StoryCampaign.stage(combatID))
        XCTAssertEqual(combatSave.roomIndex, 2)
        XCTAssertFalse(combatStage.rooms[combatSave.roomIndex].level.enemies.isEmpty)
        XCTAssertFalse(combatStage.rooms[combatSave.roomIndex].level.firePickups.isEmpty)
        let first = StoryCampaign.first.id
        let checkpointData = try JSONEncoder().encode(Envelope(records: checkpoints, latest: first))
        let progress = Dictionary(uniqueKeysWithValues: StoryCampaign.levels.map { ($0.id.saveKey, ["stars": 1]) })
        let progressData = try JSONEncoder().encode(progress)
        if let folder = ProcessInfo.processInfo.environment["REX_STOREFRONT_FIXTURES"] {
            let path = URL(fileURLWithPath: folder, isDirectory: true)
            try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
            try checkpointData.write(to: path.appendingPathComponent("checkpoints.json"), options: .atomic)
            try progressData.write(to: path.appendingPathComponent("progress.json"), options: .atomic)
        }
    }
}
