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

    func testPriorCampaignStarsSurviveWithoutIncomparableScoreRecords() throws {
        let name = "Rex.ScoreRevision." + UUID().uuidString
        let db = try XCTUnwrap(UserDefaults(suiteName:name))
        defer { db.removePersistentDomain(forName:name) }
        let data = Data("""
        {"1-1":{"stars":3,"result":{"stars":3,"buttonsCollected":120,"activeTime":99},"fastest":99,"maxButtons":120}}
        """.utf8)
        db.set(data, forKey:"RexAndTeddy.story.progress.v2")
        let store = StoryProgressStore(storage:db)
        let migrated = store.load()
        XCTAssertEqual(migrated.bestStars(for:StoryCampaign.first.id), 3)
        XCTAssertNil(migrated.bestResult(for: StoryCampaign.first.id))
        XCTAssertNil(migrated.mostButtons(for: StoryCampaign.first.id))
        store.save(migrated)
        XCTAssertEqual(store.load(), migrated)
        XCTAssertNil(db.data(forKey:"RexAndTeddy.story.progress.v2"))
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

final class ChapterCheckpointTests: XCTestCase {
    func testExactlyThreeChapterLivesAndNoUnderflow() {
        var lives = ChapterHearts()
        XCTAssertEqual(lives.remaining, 3)
        XCTAssertTrue(lives.lose())
        XCTAssertEqual(lives.remaining, 2)
        XCTAssertTrue(lives.lose())
        XCTAssertEqual(lives.remaining, 1)
        XCTAssertTrue(lives.lose())
        XCTAssertTrue(lives.exhausted)
        XCTAssertFalse(lives.lose())
        XCTAssertEqual(lives.remaining, 0)
        lives.restartChapter()
        XCTAssertEqual(lives.remaining, 3)
    }

    func testCheckpointPersistsLivesAndRoomAndReopeningDoesNotRefill() throws {
        let suite = "Rex.CheckpointTests." + UUID().uuidString
        let db = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { db.removePersistentDomain(forName: suite) }
        let stage = StoryCampaign.first
        let store = ChapterCheckpointStore(storage: db)
        let possible = stage.rooms[0].level.collectibleButtons(for: stage.rooms[0].challenge).count
        let checkpoint = ChapterCheckpoint(stageID: stage.id, roomIndex: 1, bankedButtons: possible,
                                           activeTime: 67.5, remainingHearts: 1)
        XCTAssertTrue(checkpoint.isValid)
        store.save(checkpoint)
        let reopened = ChapterCheckpointStore(storage: try XCTUnwrap(UserDefaults(suiteName: suite)))
        XCTAssertEqual(reopened.load(for: stage.id), checkpoint)
        XCTAssertEqual(reopened.latest(), checkpoint)
        let thirdDeath = ChapterCheckpoint(stageID: stage.id, roomIndex: 0, bankedButtons: 0,
                                           activeTime: 0, remainingHearts: 0)
        reopened.save(thirdDeath)
        XCTAssertEqual(store.load(for: stage.id), thirdDeath)
        XCTAssertEqual(store.latest()?.remainingHearts, 0)
        store.clear(for: stage.id)
        XCTAssertNil(reopened.latest())
    }

    func testOldRoomIndexDoesNotResumeInDifferentRevisedRoom() throws {
        let name = "Rex.CheckpointRevision." + UUID().uuidString
        let db = try XCTUnwrap(UserDefaults(suiteName:name))
        defer { db.removePersistentDomain(forName:name) }
        let data = Data("""
        {"records":{"1-1":{"schema":1,"stageID":{"world":1,"number":1},"roomIndex":1,"bankedButtons":1,"activeTime":12,"remainingHearts":2}},"latest":{"world":1,"number":1}}
        """.utf8)
        db.set(data,forKey:"RexAndTeddy.story.checkpoints.v1")
        XCTAssertNil(ChapterCheckpointStore(storage:db).latest())
    }

    func testInvalidCheckpointsCannotGrantProgressOrLives() throws {
        let suite = "Rex.CheckpointTests." + UUID().uuidString
        let db = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { db.removePersistentDomain(forName: suite) }
        let stage = StoryCampaign.first
        let store = ChapterCheckpointStore(storage: db)
        let valid = ChapterCheckpoint(stageID: stage.id, roomIndex: 0, bankedButtons: 0,
                                      activeTime: 12, remainingHearts: 2)
        store.save(valid)
        for bad in [
            ChapterCheckpoint(stageID: stage.id, roomIndex: -1, bankedButtons: 0, activeTime: 0, remainingHearts: 3),
            ChapterCheckpoint(stageID: stage.id, roomIndex: 0, bankedButtons: 1, activeTime: 0, remainingHearts: 3),
            ChapterCheckpoint(stageID: stage.id, roomIndex: 1, bankedButtons: 0, activeTime: .infinity, remainingHearts: 3),
            ChapterCheckpoint(stageID: stage.id, roomIndex: 0, bankedButtons: 0, activeTime: 0, remainingHearts: 4),
            ChapterCheckpoint(stageID: stage.id, roomIndex: 1, bankedButtons: 0, activeTime: 0, remainingHearts: 0)
        ] {
            XCTAssertFalse(bad.isValid)
            store.save(bad)
            XCTAssertEqual(store.latest(), valid)
        }
        db.set(Data("corrupt".utf8), forKey: "RexAndTeddy.story.checkpoints.v1")
        XCTAssertNil(store.latest())
    }
}

final class StoryMilestoneTests: XCTestCase {
    private func bronzeAll() -> StoryProgress {
        var progress = StoryProgress()
        for stage in StoryCampaign.levels {
            let rules = stage.ratingRules
            let result = rules.rate(activeTime: rules.twoStarTimeLimit + 1,
                                    buttonsCollected: rules.minimumButtonsForOneStar)
            XCTAssertEqual(result.stars, 1)
            XCTAssertTrue(progress.record(result, for: stage.id))
        }
        return progress
    }

    private func earn(_ ability: StoryMilestone, in progress: inout StoryProgress, stars: Int) {
        guard let stage = StoryCampaign.stage(ability.earnedAfter) else { return XCTFail("Missing earned chapter") }
        let rules = stage.ratingRules
        let result = stars == 3
            ? rules.rate(activeTime: rules.threeStarTimeLimit, buttonsCollected: rules.totalButtons)
            : rules.rate(activeTime: rules.threeStarTimeLimit + 0.5, buttonsCollected: rules.minimumButtonsForTwoStars)
        XCTAssertEqual(result.stars, stars)
        XCTAssertTrue(progress.record(result, for: stage.id))
    }

    func testMasteryNotBronzeUnlocksAbilitiesAndReplayKeepsMainStoryAccessible() throws {
        var progress = bronzeAll()
        XCTAssertEqual(progress.cleared.count, 30)
        XCTAssertTrue(progress.earnedAbilities.isEmpty)
        XCTAssertEqual(StoryMilestone.allCases.map(\.requiredStars), [2,2,3])
        earn(.moonLeap, in: &progress, stars: 2)
        XCTAssertEqual(progress.earnedAbilities, [.moonLeap])
        earn(.emberGuard, in: &progress, stars: 2)
        XCTAssertEqual(progress.earnedAbilities, [.moonLeap, .emberGuard])
        earn(.moonCompass, in: &progress, stars: 2)
        XCTAssertFalse(StoryMilestone.moonCompass.unlocked(in: progress))
        earn(.moonCompass, in: &progress, stars: 3)
        XCTAssertEqual(progress.earnedAbilities, Set(StoryMilestone.allCases))
        let name = "Rex.StoryMilestones." + UUID().uuidString
        let db = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { db.removePersistentDomain(forName: name) }
        StoryProgressStore(storage: db).save(progress)
        XCTAssertEqual(StoryProgressStore(storage: db).load().earnedAbilities, progress.earnedAbilities)
    }

    func testChapterChargesAreEarnedUsedOnceAndPersistAcrossCheckpointRetry() throws {
        var progress = bronzeAll()
        earn(.moonLeap, in: &progress, stars: 2)
        earn(.emberGuard, in: &progress, stars: 2)
        var empty = StoryAbilityReserve(progress: StoryProgress())
        XCTAssertFalse(empty.consume(.moonLeap))
        XCTAssertTrue(empty.available.isEmpty)
        var reserves = StoryAbilityReserve(progress: progress)
        XCTAssertEqual(reserves.available, [.moonLeap,.emberGuard])
        XCTAssertTrue(reserves.consume(.moonLeap))
        XCTAssertFalse(reserves.consume(.moonLeap))
        XCTAssertFalse(reserves.consume(.moonCompass))
        let name = "Rex.StoryReserve." + UUID().uuidString
        let db = try XCTUnwrap(UserDefaults(suiteName:name))
        defer { db.removePersistentDomain(forName:name) }
        let stage = try XCTUnwrap(StoryCampaign.stage(.init(world:.pillowForest, number: 3)))
        let checkpoint = ChapterCheckpoint(stageID:stage.id, roomIndex:1, bankedButtons:0,
                                           activeTime:14, remainingHearts:2,
                                           spentCampaignAbilities:reserves.spent)
        let store = ChapterCheckpointStore(storage:db)
        store.save(checkpoint)
        let save = try XCTUnwrap(store.load(for:stage.id))
        var resumed = StoryAbilityReserve(progress:progress, spent:save.spentCampaignAbilities)
        XCTAssertFalse(resumed.canUse(.moonLeap))
        XCTAssertTrue(resumed.canUse(.emberGuard))
        XCTAssertTrue(resumed.consume(.emberGuard))
        XCTAssertTrue(resumed.available.isEmpty)
        resumed.restartChapter()
        XCTAssertEqual(resumed.available,[.moonLeap,.emberGuard])
        XCTAssertEqual(ChapterHearts(remaining:save.remainingHearts).remaining,2)
        let invalid = ChapterCheckpoint(stageID:stage.id, roomIndex:1, bankedButtons:0,
                                       activeTime:14, remainingHearts:2, spentCampaignAbilities:[.moonCompass])
        XCTAssertFalse(invalid.isValid)
        let noEarned = StoryAbilityReserve(progress:StoryProgress(), spent:[.moonLeap,.emberGuard])
        XCTAssertTrue(noEarned.available.isEmpty)
    }

    func testExistingSchemaTwoCheckpointWithoutReserveDataRemainsValid() throws {
        let legacy = Data("""
        {"schema":2,"stageID":{"world":1,"number":1},"roomIndex":1,"bankedButtons":1,"activeTime":12,"remainingHearts":2}
        """.utf8)
        let save = try JSONDecoder().decode(ChapterCheckpoint.self, from:legacy)
        XCTAssertTrue(save.isValid)
        XCTAssertTrue(save.spentCampaignAbilities.isEmpty)
        XCTAssertEqual(save.remainingHearts,2)
    }
}

extension ChapterCheckpointTests {
    func testExhaustedCheckpointPreservesCauseButNeverOldRoomProgressOnReopen() throws {
        let name="Rex.ThirdHeart." + UUID().uuidString
        let db=try XCTUnwrap(UserDefaults(suiteName:name))
        defer { db.removePersistentDomain(forName:name) }
        let stage=StoryCampaign.first
        let store=ChapterCheckpointStore(storage:db)
        var hearts=ChapterHearts()
        XCTAssertTrue(hearts.lose())
        let first=ChapterCheckpoint(stageID:stage.id,roomIndex:1,bankedButtons:1,
                                    activeTime:30,remainingHearts:hearts.remaining,
                                    spentCampaignAbilities:[.moonLeap],lossReason:.trap)
        XCTAssertTrue(first.isValid); store.save(first)
        XCTAssertEqual(store.latest()?.roomIndex,1)
        XCTAssertEqual(store.latest()?.remainingHearts,2)
        XCTAssertEqual(store.latest()?.lossReason,.trap)
        XCTAssertTrue(hearts.lose()); XCTAssertTrue(hearts.lose())
        let exhausted=ChapterCheckpoint(stageID:stage.id,roomIndex:0,bankedButtons:0,activeTime:0,
                                        remainingHearts:hearts.remaining,lossReason:.service)
        store.save(exhausted)
        let relaunched=try XCTUnwrap(ChapterCheckpointStore(storage:db).latest())
        XCTAssertEqual(relaunched.remainingHearts,0)
        XCTAssertEqual(relaunched.roomIndex,0)
        XCTAssertEqual(relaunched.bankedButtons,0)
        XCTAssertEqual(relaunched.bankedEnemies,0)
        XCTAssertEqual(relaunched.lossReason,.service)
        XCTAssertTrue(relaunched.spentCampaignAbilities.isEmpty)
        let invalid=ChapterCheckpoint(stageID:stage.id,roomIndex:1,bankedButtons:1,activeTime:30,
                                       remainingHearts:0,lossReason:.service)
        XCTAssertFalse(invalid.isValid)
        store.save(invalid)
        XCTAssertEqual(store.latest(),relaunched)
        let rules=stage.ratingRules
        var progress=StoryProgress()
        XCTAssertTrue(progress.record(rules.rate(activeTime:1,buttonsCollected:rules.totalButtons),for:stage.id))
        let progressStore=StoryProgressStore(storage:db)
        progressStore.save(progress)
        XCTAssertEqual(progressStore.load().bestStars(for:stage.id),3)
        XCTAssertEqual(store.latest()?.remainingHearts,0)
    }

    func testCannotAdvanceCheckpointFromUnfinishedActualRoom() {
        let stage=StoryCampaign.first
        let game=Adventure(level:stage.rooms[0].level,challenge:stage.rooms[0].challenge)
        XCTAssertNil(ChapterCheckpoint.advancing(stage:stage,roomIndex:0,bankedButtons:0,
            bankedEnemies:0,bankedActiveTime:0,finished:game,hearts:ChapterHearts(),spent:[]))
    }
}
