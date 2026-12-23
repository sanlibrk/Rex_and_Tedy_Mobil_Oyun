import XCTest
@testable import RexGameCore

final class EndlessRunTests: XCTestCase {
    private let dt = 1.0 / 60.0

    /// Fixed-step pilot exercises the real engine with anticipation, not an
    /// invulnerability flag or direct position mutation.
    private func pilot(_ run: inout EndlessRun) {
        let current = run.course.segment(containing: run.position.x)
        let next = run.course.segment(at: current.index + 1)
        var jump = current.gap > 0 && run.grounded && run.position.x >= current.landingEnd - 28
        var skill = false
        // At top speed the next hazard may need a cue just before the seam.
        for s in [current, next] {
            guard let obstacle = s.obstacle, run.grounded else { continue }
            let d = obstacle.x - run.position.x
            guard d > 0 else { continue }
            switch obstacle.kind {
            case .lowBeam, .sweeper:
                skill = skill || (run.canUseSkill && d <= run.speed * 0.34)
            case .tallGate where run.character == .rex:
                skill = skill || (run.canUseSkill && d <= run.speed * 0.34)
            default:
                jump = jump || d <= run.speed * 0.47
            }
        }
        run.tick(dt, jump: jump, skill: skill && !jump)
    }

    func testSeededPhrasesAndFairGeometryAcrossTenThousandSegments() {
        let a = RunCourse(seed: 32)
        let b = RunCourse(seed: 32)
        let c = RunCourse(seed: 33)
        let theoreticalMinJump = EndlessRun.initialSpeed * 2 * EndlessRun.jumpSpeed / EndlessRun.gravity
        var different = 0
        var hazards = Set<Int>()
        var pickups = Set<Int>()
        var zones = Set<Int>()
        var signatures = Set<String>()
        XCTAssertEqual(a.segment(at: 0).gap, 0)
        for index in 1...10_000 {
            let s = a.segment(at: index)
            XCTAssertEqual(s, b.segment(at: index))
            XCTAssertEqual(s.end, a.segment(at: index + 1).start)
            XCTAssertLessThanOrEqual(s.gap, RunCourse.maximumGap)
            XCTAssertLessThan(s.gap + 60, theoreticalMinJump)
            XCTAssertGreaterThan(s.landingEnd - s.start, 280)
            XCTAssertGreaterThan(s.bonusX, s.start)
            XCTAssertLessThan(s.bonusX, s.end)
            XCTAssertGreaterThanOrEqual(s.bonusY, EndlessRun.floor)
            if s.gap > 0 {
                XCTAssertNil(a.segment(at: index + 1).obstacle)
                XCTAssertEqual(a.segment(at: index + 1).gap, 0)
            }
            if let obstacle = s.obstacle {
                hazards.insert(obstacle.kind.rawValue)
                XCTAssertEqual(s.gap, 0)
                XCTAssertEqual(a.segment(at: index - 1).gap, 0)
                XCTAssertGreaterThan(obstacle.x, s.start + 175)
                XCTAssertLessThan(obstacle.x + obstacle.width, s.end - 100)
            }
            zones.insert(s.zone.rawValue)
            pickups.insert(s.pickupKind.rawValue)
            if s != c.segment(at: index) { different += 1 }
            if index % 5 == 0 {
                signatures.insert((index..<(index + 5)).map {
                    let beat = a.segment(at: $0)
                    return beat.gap > 0 ? "pit" : String(beat.obstacle?.kind.rawValue ?? -1)
                }.joined(separator: "|"))
            }
        }
        XCTAssertGreaterThan(different, 1_000)
        XCTAssertEqual(hazards, Set(RunObstacleKind.allCases.map(\.rawValue)))
        XCTAssertEqual(zones, Set(RunZone.allCases.map(\.rawValue)))
        XCTAssertEqual(pickups, Set(RunPickupKind.allCases.map(\.rawValue)))
        XCTAssertGreaterThanOrEqual(signatures.count, 8)
    }

    func testRepeatableRunThreeHeartsAndUnlimitedFreeRestartForEitherCharacter() {
        for character in RunCharacter.allCases {
            var run = EndlessRun(character: character, seed: 13)
            XCTAssertEqual(run.phase, .ready)
            run.start()
            var scores: [Int] = []
            for _ in 0..<3 {
                var observedHearts = [run.hearts]
                for _ in 0..<4_000 where run.phase == .running {
                    let oldDistance = run.distance
                    let oldX = run.position.x
                    let oldHearts = run.hearts
                    run.tick(dt)
                    if run.hearts != oldHearts {
                        observedHearts.append(run.hearts)
                        XCTAssertLessThan(run.distance - oldDistance, 8)
                        XCTAssertGreaterThanOrEqual(run.position.x, oldX)
                    }
                }
                XCTAssertEqual(observedHearts, [3, 2, 1, 0])
                XCTAssertEqual(run.phase, .finished)
                scores.append(run.score)
                run.retry()
                XCTAssertEqual(run.phase, .running)
                XCTAssertEqual(run.score, 0)
                XCTAssertEqual(run.hearts, 3)
                XCTAssertEqual(run.energy, 0)
                XCTAssertFalse(run.shield)
                XCTAssertEqual(run.combo, 0)
                XCTAssertEqual(run.character, character)
            }
            XCTAssertEqual(Set(scores).count, 1)
        }
    }

    func testBothHeroesCanTraverseMixedCoursesAtMaximumSpeedWithoutDamage() {
        for character in RunCharacter.allCases {
            for seed in [UInt64(0), 13, 21, 32, 59, 123, UInt64.max] {
                var run = EndlessRun(character: character, seed: seed)
                run.start()
                var usedSkill = false
                var damageEvents = 0
                for _ in 0..<20_000 {
                    let oldSerial = run.feedbackSerial
                    pilot(&run)
                    usedSkill = usedSkill || run.skillActive
                    if run.feedbackSerial != oldSerial && [.damage, .shieldSpent].contains(run.feedback) { damageEvents += 1 }
                    if run.phase == .finished || run.position.x > 42_000 { break }
                }
                XCTAssertEqual(run.phase, .running, "\(character) seed \(seed), x=\(run.position.x)")
                XCTAssertGreaterThan(run.position.x, 42_000)
                XCTAssertTrue(usedSkill)
                XCTAssertEqual(run.speed, EndlessRun.maximumSpeed)
                XCTAssertEqual(damageEvents, 0, "\(character) seed \(seed)")
                XCTAssertGreaterThan(run.clearedHazards, 20)
                XCTAssertGreaterThanOrEqual(run.multiplier, 4)
                XCTAssertGreaterThan(run.score, Int(run.distance / 12))
            }
        }
    }

    func testRexChargeAndTeddyGlideAreDifferentAbilities() {
        var rex = EndlessRun(character: .rex, seed: 2)
        var teddy = EndlessRun(character: .teddy, seed: 2)
        rex.start()
        teddy.start()
        rex.tick(dt, skill: true)
        XCTAssertTrue(rex.skillActive)
        XCTAssertFalse(rex.canUseSkill)
        let cooldown = rex.skillCooldown
        rex.tick(dt, jump: true, skill: true)
        XCTAssertFalse(rex.skillActive)
        XCTAssertFalse(rex.grounded)
        XCTAssertLessThan(rex.skillCooldown, cooldown)
        XCTAssertGreaterThan(teddy.jumpVelocity, rex.jumpVelocity)
        teddy.tick(dt, jump: true)
        for _ in 0..<32 { teddy.tick(dt) }
        XCTAssertFalse(teddy.grounded)
        XCTAssertTrue(teddy.canUseSkill)
        teddy.tick(dt, skill: true)
        XCTAssertGreaterThan(teddy.glideTime, 0)
        XCTAssertFalse(teddy.canUseSkill)
        rex.tick(dt, skill: true)
        XCTAssertEqual(rex.glideTime, 0)
    }

    func testCrystalEnergyHasARealShieldRewardAndCleanStreakBreaksOnImpact() {
        var run = EndlessRun(character: .rex, seed: 21)
        run.start()
        for _ in 0..<10_000 where !run.shield && run.phase == .running { pilot(&run) }
        XCTAssertTrue(run.shield)
        XCTAssertEqual(run.hearts, 3)
        XCTAssertGreaterThan(run.combo, 0)
        XCTAssertGreaterThan(run.score, Int(run.distance / 12))
        for _ in 0..<2_000 where run.shield && run.phase == .running {
            run.tick(dt)
        }
        XCTAssertFalse(run.shield)
        XCTAssertEqual(run.hearts, 3)
        XCTAssertEqual(run.combo, 0)
        XCTAssertEqual(run.feedback, .shieldSpent)
        for _ in 0..<3_000 where run.hearts == 3 && run.phase == .running { run.tick(dt) }
        XCTAssertEqual(run.hearts, 2)
        XCTAssertEqual(run.feedback, .damage)
        for _ in 0..<10_000 where run.hearts == 2 && run.phase == .running { pilot(&run) }
        XCTAssertEqual(run.hearts, 3, "Crystal energy restores a lost heart.")
        XCTAssertEqual(run.phase, .running)
    }

    func testGroundCrystalScoresWithoutRandomJumpAndCannotBeFarmed() {
        var run = EndlessRun(character: .rex, seed: 0)
        run.start()
        for _ in 0..<48 { run.tick(dt) }
        XCTAssertEqual(run.pickups, 1)
        XCTAssertEqual(run.energy, 1)
        XCTAssertEqual(run.score, Int(run.distance / 12) + RunPickupKind.ground.points)
        for _ in 0..<10 { run.tick(dt) }
        XCTAssertEqual(run.pickups, 1)
    }

    func testLiveRecordsSurviveEveryLossRetryAndStoreRecreation() {
        let name = "RexGameCoreTests." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: name) else { return XCTFail("Isolated preferences unavailable") }
        defer { defaults.removePersistentDomain(forName: name) }
        let store = EndlessRecordStore(defaults: defaults)
        var maxima: [RunCharacter: Int] = [:]
        for character in [RunCharacter.rex, .teddy] {
            var run = EndlessRun(character: character, seed: 13)
            var tracker = EndlessBestScore(character: character, store: store)
            run.start()
            var losses = 0
            for _ in 0..<12_000 where run.phase == .running {
                let oldHearts = run.hearts
                run.tick(dt)
                _ = tracker.observe(run.score)
                if run.hearts < oldHearts {
                    losses += 1
                    XCTAssertNotNil(run.lastImpact)
                    if run.phase == .running {
                        XCTAssertNotEqual(run.lastImpact, run.position, "Impact and safe return must be distinct")
                    }
                    XCTAssertEqual(EndlessRecordStore(defaults: defaults).best(for: character), run.score)
                }
            }
            XCTAssertEqual(losses, 3)
            XCTAssertEqual(run.phase, .finished)
            XCTAssertGreaterThan(run.score, 0)
            maxima[character] = run.score
            let best = run.score
            run.retry()
            XCTAssertEqual(run.score, 0)
            XCTAssertEqual(tracker.observe(run.score), best)
            XCTAssertEqual(EndlessBestScore(character: character, store: EndlessRecordStore(defaults: defaults)).best, best)
        }
        XCTAssertEqual(store.best(for: .rex), maxima[.rex])
        XCTAssertEqual(store.best(for: .teddy), maxima[.teddy])
    }

    func testRecordDatePersistsWithScoreOnlyOnStrictImprovementAndMigratesLegacy() {
        let name = "RexGameCoreTests." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: name) else { return XCTFail("Isolated preferences unavailable") }
        defer { defaults.removePersistentDomain(forName: name) }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var current = start
        defaults.set(200, forKey: "endless.best.v2.rex")
        let store = EndlessRecordStore(defaults: defaults, now: { current })
        var rex = EndlessBestScore(character: .rex, store: store)
        var teddy = EndlessBestScore(character: .teddy, store: store)
        XCTAssertEqual(rex.best, 200)
        XCTAssertNil(rex.bestDate)
        XCTAssertNil(teddy.bestDate)
        XCTAssertEqual(rex.observe(200), 200)
        XCTAssertNil(rex.bestDate, "Don't manufacture a date for an old score")
        XCTAssertEqual(rex.observe(201), 201)
        XCTAssertEqual(rex.bestDate, start)
        current = start.addingTimeInterval(7200)
        XCTAssertEqual(rex.observe(201), 201)
        XCTAssertEqual(rex.observe(90), 201)
        XCTAssertEqual(rex.bestDate, start)
        XCTAssertEqual(teddy.observe(42), 42)
        XCTAssertEqual(teddy.bestDate, current)
        let reopened = EndlessRecordStore(defaults: defaults)
        XCTAssertEqual(reopened.best(for: .rex), 201)
        XCTAssertEqual(reopened.bestDate(for: .rex), start)
        XCTAssertEqual(reopened.bestDate(for: .teddy), current)
        XCTAssertEqual(rex.observe(202), 202)
        XCTAssertEqual(reopened.best(for: .rex), 202)
        XCTAssertEqual(reopened.bestDate(for: .rex), current)
    }

    func testRecordsAreLocalAndSeparateForEachCharacterAndLegacyScoreIsNotCompared() {
        let name = "RexGameCoreTests." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: name) else { return XCTFail("Isolated preferences unavailable") }
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(9_999, forKey: "endless.best.v1.rex")
        let store = EndlessRecordStore(defaults: defaults)
        XCTAssertEqual(store.best(for: .rex), 0)
        XCTAssertEqual(store.record(230, for: .rex), 230)
        XCTAssertEqual(store.record(100, for: .rex), 230)
        XCTAssertEqual(store.best(for: .teddy), 0)
        XCTAssertEqual(store.record(91, for: .teddy), 91)
        XCTAssertEqual(EndlessRecordStore(defaults: defaults).best(for: .teddy), 91)
        XCTAssertEqual(defaults.integer(forKey: "endless.best.v1.rex"), 9_999)
    }
}
