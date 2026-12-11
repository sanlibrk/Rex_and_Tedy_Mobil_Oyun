import Foundation
import XCTest
@testable import RexGameCore

final class StoryRatingTests: XCTestCase {
    func testGradeRequiresFinishAndButtonsAndAwardsTimeStarsAtBoundaries() {
        let rule = StoryRatingRules(totalButtons: 7, threeStarTimeLimit: 50, twoStarTimeLimit: 80)
        XCTAssertEqual(rule.minimumButtonsForOneStar, 3)
        XCTAssertEqual(rule.minimumButtonsForTwoStars, 5)
        XCTAssertEqual(rule.rate(activeTime: 30, buttonsCollected: 2).stars, 0)
        XCTAssertEqual(rule.rate(activeTime: 30, buttonsCollected: 7, completed: false).stars, 0)
        XCTAssertEqual(rule.rate(activeTime: 800, buttonsCollected: 3).stars, 1)
        XCTAssertEqual(rule.rate(activeTime: 80, buttonsCollected: 5).stars, 2)
        XCTAssertEqual(rule.rate(activeTime: 80.01, buttonsCollected: 7).stars, 1)
        XCTAssertEqual(rule.rate(activeTime: 50.01, buttonsCollected: 7).stars, 2)
        XCTAssertEqual(rule.rate(activeTime: 50, buttonsCollected: 7).stars, 3)
        XCTAssertEqual(rule.rate(activeTime: 30, buttonsCollected: 8).stars, 0)
        XCTAssertEqual(rule.rate(activeTime: .nan, buttonsCollected: 7).stars, 0)
        XCTAssertEqual(rule.rate(activeTime: 0, buttonsCollected: 7).stars, 0)
    }

    func testFailedGradeDoesNotUnlockAndBestMetricsAreIndependent() throws {
        let first = StoryCampaign.first
        let next = try XCTUnwrap(StoryCampaign.next(after: first.id))
        let rules = first.ratingRules
        XCTAssertGreaterThan(rules.totalButtons, 1)
        var progress = StoryProgress()
        let failed = rules.rate(activeTime: 5, buttonsCollected: rules.minimumButtonsForOneStar - 1)
        XCTAssertFalse(progress.record(failed, for: first.id))
        XCTAssertEqual(progress.bestStars(for: first.id), 0)
        XCTAssertFalse(progress.isUnlocked(next.id))

        let gold = rules.rate(activeTime: rules.threeStarTimeLimit, buttonsCollected: rules.totalButtons)
        let quickBronze = rules.rate(activeTime: 1, buttonsCollected: rules.minimumButtonsForOneStar)
        XCTAssertTrue(progress.record(gold, for: first.id))
        XCTAssertTrue(progress.record(quickBronze, for: first.id))
        XCTAssertEqual(progress.bestStars(for: first.id), 3)
        XCTAssertEqual(progress.bestResult(for: first.id), gold)
        XCTAssertEqual(progress.bestActiveTime(for: first.id), 1)
        XCTAssertEqual(progress.mostButtons(for: first.id), rules.totalButtons)
        XCTAssertTrue(progress.isUnlocked(next.id))
        XCTAssertEqual(progress.bestStars(for: next.id), 0)
    }

    func testLegacyOnlyMigratesContiguousClearAsOneStarWithoutInventingMetrics() throws {
        let suite = "rex-score-migration-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let id = StoryCampaign.first.id
        let next = try XCTUnwrap(StoryCampaign.next(after: id))
        defaults.set(["1-1", "1-9", "2-1", "999"], forKey: "RexAndTeddy.story.progress.v1")
        let store = StoryProgressStore(storage: defaults)
        let migrated = store.load()
        XCTAssertEqual(migrated.bestStars(for: id), 1)
        XCTAssertEqual(migrated.cleared, [id])
        XCTAssertTrue(migrated.isUnlocked(next.id))
        XCTAssertNil(migrated.bestResult(for: id))
        XCTAssertNil(migrated.bestActiveTime(for: id))
        XCTAssertNil(migrated.mostButtons(for: id))
        store.save(migrated)
        XCTAssertNil(defaults.object(forKey: "RexAndTeddy.story.progress.v1"))
        XCTAssertEqual(store.load(), migrated)
    }

    func testButtonsActuallyCollectOnceAndRespawnOnRoomRetryWhileClockKeepsFailures() {
        let level = Level(terrain: [Platform(0, 360, 30), Platform(510, 690, 30)],
                          bridge: .init(360, 510, 30),
                          button: .init(155, 30), plank: .init(545, 30),
                          repair: .init(570, 30), destination: .init(650, 30),
                          bonusButtons: [.init(155, 30), .init(255, 30), .init(258, 30)])
        var game = Adventure(level: level)
        let dt = 1.0 / 60
        XCTAssertEqual(game.bonusButtons, [.init(255, 30)])
        game.step(dt, input: .init(direction: 1))
        XCTAssertEqual(game.activePlayTime, 0)
        XCTAssertTrue(game.collectedButtonIndices.isEmpty)
        game.start()
        while game.position.x < 245 && game.phase != .lost {
            game.step(dt, input: .init(direction: 1))
        }
        XCTAssertEqual(game.phase, .findPlank) // the mandatory cue is separate
        XCTAssertEqual(game.collectedButtonIndices, [0])
        for _ in 0..<10 { game.step(dt, input: .init()) }
        XCTAssertEqual(game.collectedButtonIndices.count, 1)
        for _ in 0..<120 where game.phase != .lost { game.step(dt, input: .init(direction: 1)) }
        XCTAssertEqual(game.phase, .lost)
        let failedTime = game.activePlayTime
        game.step(1, input: .init())
        XCTAssertEqual(game.activePlayTime, failedTime)
        game.retry()
        XCTAssertTrue(game.collectedButtonIndices.isEmpty)
        XCTAssertEqual(game.elapsed, 0)
        XCTAssertEqual(game.activePlayTime, failedTime)
        game.step(dt, input: .init(direction: 1))
        XCTAssertGreaterThan(game.activePlayTime, failedTime)
    }

    func testAllAuthoredChaptersHaveScoringButtonsAndDistinctTimeLimits() {
        let stages = StoryCampaign.levels
        for stage in stages {
            let rules = stage.ratingRules
            XCTAssertGreaterThan(rules.totalButtons, 0)
            XCTAssertGreaterThan(rules.minimumButtonsForOneStar, 0)
            XCTAssertGreaterThan(rules.twoStarTimeLimit, rules.threeStarTimeLimit)
        }
        XCTAssertGreaterThan(Set(stages.map { $0.ratingRules.threeStarTimeLimit }).count, 5)
    }

    func testExitGateAndAirJumpAreOptInAndPerStep() {
        let level = flatLevel()
        let dt = 1.0 / 60
        var game = Adventure(level: level, challenge: .clues([]))
        game.start()
        game.step(dt, input: .init(jump: true, airJump: true))
        XCTAssertFalse(game.didAirJump) // normal jump was available
        game.step(dt, input: .init())
        game.step(dt, input: .init(jump: true, airJump: true))
        XCTAssertTrue(game.didAirJump)
        game.step(dt, input: .init())
        XCTAssertFalse(game.didAirJump)
        for _ in 0..<155 { game.step(dt, input: .init(direction: 1, allowExit: false)) }
        XCTAssertNotEqual(game.phase, .finished)
        for _ in 0..<50 where game.phase != .finished { game.step(dt, input: .init(direction: -1)) }
        XCTAssertEqual(game.phase, .finished)
    }

    func testShieldAbsorbsAChaserHitButNotThePit() {
        var game = Adventure(level: flatLevel())
        game.start()
        let dt = 1.0 / 60
        for _ in 0..<120 { game.step(dt, input: .init(direction: 1, interact: true, allowExit: false)) }
        XCTAssertEqual(game.phase, .escape)
        var shieldActive = true
        for _ in 0..<150 where shieldActive {
            game.step(dt, input: .init(allowExit: false, shield: shieldActive))
            if game.didConsumeShield { shieldActive = false }
            if game.phase == .lost { break }
        }
        XCTAssertFalse(shieldActive)
        XCTAssertEqual(game.phase, .escape)
        game.step(dt, input: .init(allowExit: false))
        XCTAssertFalse(game.didConsumeShield)
        let gap = Level(terrain: [Platform(0, 360, 30)], bridge: .init(500, 620, 30),
                        button: .init(75, 30), plank: .init(96, 30),
                        repair: .init(132, 30), destination: .init(650, 30),
                        bonusButtons: [])
        var falling = Adventure(level: gap)
        falling.start()
        for _ in 0..<200 where falling.phase != .lost {
            falling.step(dt, input: .init(direction: 1, interact: true, shield: true))
        }
        XCTAssertEqual(falling.phase, .lost)
        XCTAssertFalse(falling.didConsumeShield)
    }

    private func flatLevel() -> Level {
        Level(terrain: [Platform(0, 800, 30)], bridge: .init(400, 500, 30),
              button: .init(75, 30), plank: .init(96, 30),
              repair: .init(132, 30), destination: .init(570, 30), bonusButtons: [])
    }
}
