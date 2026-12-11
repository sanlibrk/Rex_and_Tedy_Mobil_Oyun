import Foundation
import XCTest
@testable import RexGameCore

final class StoryCampaignTests: XCTestCase {
    private let dt = 1.0 / 60.0

    func testCatalogHasThirtyUniqueAuthoredRoutesAndSingleFinale() {
        let stages = StoryCampaign.levels
        XCTAssertEqual(stages.count, 30)
        XCTAssertEqual(Set(stages.map(\.id)).count, 30)
        for world in StoryWorld.allCases {
            XCTAssertEqual(stages.filter { $0.id.world == world }.map { $0.id.number }, Array(1...10))
        }

        let fingerprints = Set(stages.map {
            $0.level.terrain.map { "\($0.x0),\($0.x1),\($0.y)" }.joined(separator: ";")
        })
        XCTAssertEqual(fingerprints.count, 30)
        XCTAssertEqual(stages.filter(\.isFinale).map(\.id), [stages[29].id])
        XCTAssertNil(StoryCampaign.next(after: stages[29].id))
        XCTAssertEqual(StoryCampaign.first.level.terrain, Level.lostButton.terrain)
        XCTAssertTrue(stages.filter { $0.id.world == .pillowForest }.allSatisfy { !$0.level.movingTerrain.isEmpty })
    }

    func testTheCampaignUnlocksInOrderAndCanBeResumedOrResetOffline() throws {
        let suite = "rex-story-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("keep", forKey: "non-game.setting")
        let store = StoryProgressStore(storage: defaults)
        let ids = StoryCampaign.levels.map(\.id)
        var progress = store.load()
        XCTAssertTrue(progress.isUnlocked(ids[0]))
        XCTAssertFalse(progress.isUnlocked(ids[1]))
        let lockedRules = StoryCampaign.levels[1].ratingRules
        let lockedResult = lockedRules.rate(activeTime: 1, buttonsCollected: lockedRules.totalButtons)
        XCTAssertFalse(progress.record(lockedResult, for: ids[1]))
        XCTAssertFalse(progress.record(lockedResult, for: .init(world: .toyRoom, number: -1)))

        for (index, id) in ids.enumerated() {
            let rules = StoryCampaign.levels[index].ratingRules
            let earned = rules.rate(activeTime: 1, buttonsCollected: rules.totalButtons)
            XCTAssertTrue(progress.record(earned, for: id))
            XCTAssertFalse(progress.record(earned, for: id))
            if index + 1 < ids.count {
                XCTAssertEqual(StoryCampaign.next(after: id)?.id, ids[index + 1])
                XCTAssertTrue(progress.isUnlocked(ids[index + 1]))
            }
        }
        store.save(progress)
        XCTAssertEqual(store.load(), progress)
        store.reset()
        XCTAssertEqual(store.load(), StoryProgress())
        XCTAssertEqual(defaults.string(forKey: "non-game.setting"), "keep")
    }

    func testAStoredHoleDoesNotAccidentallyUnlockLaterWorlds() throws {
        let suite = "rex-story-corruption-test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(["1-1", "1-3", "2-1", "3-9", "3-400"], forKey: "RexAndTeddy.story.progress.v1")
        let progress = StoryProgressStore(storage: defaults).load()
        XCTAssertEqual(progress.cleared, [StoryCampaign.first.id])
        XCTAssertTrue(progress.isUnlocked(.init(world: .toyRoom, number: 2)))
        XCTAssertFalse(progress.isUnlocked(.init(world: .toyRoom, number: 3)))
    }

    func testAllNewStagesCanBeClearedThroughTheActualFixedStepEngine() {
        // World I, stage 1 retains its existing dedicated route smoke test.
        for stage in StoryCampaign.levels.dropFirst() {
            var game = Adventure(level: stage.level)
            let tag = "world \(stage.id.world.rawValue), stage \(stage.id.number)"
            game.start()
            advance(&game, to: stage.level.button.x + 20)
            XCTAssertEqual(game.phase, .findPlank, tag)

            let steps = stage.level.terrain.filter { $0.y > 30 && $0.x0 < stage.level.bridge.x0 }
                .sorted(by: { $0.x0 < $1.x0 })
            for (index, platform) in steps.enumerated() {
                let takeoff = index == 0 ? platform.x0 - 58 : steps[index - 1].x1 - 20
                advance(&game, to: takeoff)
                advance(&game, to: platform.x0 + 46, jump: true)
                wait(&game, frames: 66)
                XCTAssertTrue(game.grounded, tag)
                XCTAssertEqual(game.position.y, platform.y, accuracy: 0.001, tag)
            }

            advance(&game, to: stage.level.plank.x)
            XCTAssertEqual(game.phase, .repairBridge, tag)
            advance(&game, to: stage.level.repair.x - 5)
            wait(&game, frames: 65)
            game.step(dt, input: Controls(interact: true))
            XCTAssertEqual(game.phase, .escape, tag)

            let escapeLandings = stage.level.terrain.filter { $0.x0 >= stage.level.bridge.x1 }
                .sorted(by: { $0.x0 < $1.x0 })
            for landing in escapeLandings.dropLast() {
                advance(&game, to: landing.x1 - stage.level.runSpeed * 0.23)
                game.step(dt, input: Controls(direction: 1, jump: true))
            }
            advance(&game, to: stage.level.destination.x)
            XCTAssertEqual(game.phase, .finished, tag)
        }
    }

    func testMovingSupportOscillatesAtTheSamePhaseInEachCycle() {
        let ferry = MovingPlatform(center: .init(90, 160, 72), travel: 30, period: 4)
        XCTAssertEqual(ferry.platform(at: 0), Platform(90, 160, 72))
        XCTAssertEqual(ferry.platform(at: 1).x0, 120, accuracy: 0.001)
        XCTAssertEqual(ferry.platform(at: 3).x0, 60, accuracy: 0.001)
        XCTAssertEqual(ferry.platform(at: 4).x0, 90, accuracy: 0.001)
    }

    private func advance(_ game: inout Adventure, to target: Double, jump: Bool = false) {
        if jump { game.step(dt, input: Controls(direction: 1, jump: true)) }
        for _ in 0..<1700 {
            if game.position.x >= target || game.phase == .lost || game.phase == .finished { break }
            game.step(dt, input: Controls(direction: 1))
        }
    }

    private func wait(_ game: inout Adventure, frames: Int) {
        for _ in 0..<frames { game.step(dt, input: Controls()) }
    }
}
