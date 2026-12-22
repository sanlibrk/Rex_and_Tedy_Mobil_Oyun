import XCTest
@testable import RexGameCore

final class EndlessRunTests: XCTestCase {
    func testSeedingAndFairGeometryAcrossTenThousandSegments() {
        let a = RunCourse(seed: 32)
        let b = RunCourse(seed: 32)
        let c = RunCourse(seed: 33)
        let theoreticalMinJump = EndlessRun.initialSpeed * 2 * EndlessRun.jumpSpeed / EndlessRun.gravity
        var different = 0
        var hazards = Set<Int>()
        XCTAssertEqual(a.segment(at: 0).gap, 0)
        for index in 1...10_000 {
            let s = a.segment(at: index)
            XCTAssertEqual(s, b.segment(at: index))
            XCTAssertEqual(s.end, a.segment(at: index + 1).start)
            XCTAssertLessThanOrEqual(s.gap, RunCourse.maximumGap)
            XCTAssertLessThan(s.gap + 60, theoreticalMinJump)
            XCTAssertGreaterThan(s.landingEnd - s.start, 280)
            XCTAssertGreaterThan(s.bonusX, s.start)
            XCTAssertLessThan(s.bonusX, s.landingEnd)
            if let obstacle = s.obstacle {
                hazards.insert(obstacle.kind.rawValue)
                XCTAssertEqual(s.gap, 0)
                XCTAssertEqual(a.segment(at: index - 1).gap, 0)
                XCTAssertGreaterThan(obstacle.x, s.start + 120)
                XCTAssertLessThan(obstacle.x + obstacle.width, s.end - 120)
            }
            if s.gap != c.segment(at: index).gap { different += 1 }
        }
        XCTAssertGreaterThan(different, 1_000)
        XCTAssertEqual(hazards, Set([0, 1, 2]))
    }

    func testRepeatableRunAndUnlimitedFreeRestartForEitherCharacter() {
        for character in RunCharacter.allCases {
            var run = EndlessRun(character: character, seed: 13)
            XCTAssertEqual(run.phase, .ready)
            run.start()
            for _ in 0..<3 {
                for _ in 0..<1_000 { run.tick(1.0 / 60.0) }
                XCTAssertEqual(run.phase, .finished)
                let result = run.score
                run.retry()
                XCTAssertEqual(run.phase, .running)
                XCTAssertEqual(run.score, 0)
                XCTAssertEqual(run.character, character)
                for _ in 0..<1_000 { run.tick(1.0 / 60.0) }
                XCTAssertEqual(run.score, result)
                run.retry()
            }
        }
    }

    func testBothHeroesCanTraverseVariedChallengeCourses() {
        for character in RunCharacter.allCases {
            for seed in [UInt64(0), 13, 21, 32, 59, 123] {
                var run = EndlessRun(character: character, seed: seed)
                run.start()
                var maxSpeed = run.speed
                var usedSkill = false
                for _ in 0..<20_000 {
                    let s = run.course.segment(containing: run.position.x)
                    var jump = s.gap > 0 && run.grounded && run.position.x >= s.landingEnd - 28
                    var skill = false
                    if let obstacle = s.obstacle, run.grounded {
                        let distance = obstacle.x - run.position.x
                        if obstacle.kind == .lowBeam || (obstacle.kind == .tallGate && character == .rex) {
                            skill = run.canUseSkill && distance > 0 && distance <= run.speed * 0.34
                        } else {
                            jump = distance > 0 && distance <= run.speed * 0.48
                        }
                    }
                    run.tick(1.0 / 60.0, jump: jump, skill: skill)
                    usedSkill = usedSkill || run.skillActive
                    maxSpeed = max(maxSpeed, run.speed)
                    if run.phase == .finished || run.position.x > 42_000 { break }
                }
                XCTAssertEqual(run.phase, .running, "\(character) seed \(seed), x=\(run.position.x)")
                XCTAssertGreaterThan(run.position.x, 42_000)
                XCTAssertTrue(usedSkill)
                XCTAssertEqual(maxSpeed, EndlessRun.maximumSpeed)
                XCTAssertGreaterThan(run.score, 3_500)
            }
        }
    }

    func testIgnoringBeamIsFatalButSkillClearsIt() {
        // Seed zero puts a slide beam in the first skill sector.
        for usesSkill in [false, true] {
            var run = EndlessRun(character: .rex, seed: 0)
            run.start()
            let beam = run.course.segment(at: 3).obstacle!
            XCTAssertEqual(beam.kind, .lowBeam)
            for _ in 0..<1_000 {
                let s = run.course.segment(containing: run.position.x)
                let jump = s.gap > 0 && run.grounded && run.position.x >= s.landingEnd - 28
                let d = beam.x - run.position.x
                run.tick(1.0 / 60, jump: jump,
                         skill: usesSkill && run.canUseSkill && d > 0 && d <= run.speed * 0.34)
                if run.phase == .finished || run.position.x > beam.x + beam.width + 30 { break }
            }
            XCTAssertEqual(run.phase, usesSkill ? .running : .finished)
        }
    }

    func testSkillRequiresGroundAndRespectsCooldown() {
        var run = EndlessRun(character: .rex, seed: 2)
        run.start()
        run.tick(1.0 / 60, skill: true)
        XCTAssertTrue(run.skillActive)
        XCTAssertFalse(run.canUseSkill)
        let cooldown = run.skillCooldown
        run.tick(1.0 / 60, jump: true, skill: true)
        XCTAssertFalse(run.skillActive)
        XCTAssertFalse(run.grounded)
        XCTAssertLessThan(run.skillCooldown, cooldown)
        XCTAssertGreaterThan(EndlessRun(character: .teddy, seed: 2).jumpVelocity, run.jumpVelocity)
    }

    func testOneBonusEarnedOnlyOnceAndScoreIsDistancePlusBonus() {
        var run = EndlessRun(character: .rex, seed: 0)
        run.start()
        for _ in 0..<14 { run.tick(1.0 / 60.0) }
        run.tick(1.0 / 60.0, jump: true)
        for _ in 0..<34 { run.tick(1.0 / 60.0) }
        XCTAssertEqual(run.pickups, 1)
        XCTAssertEqual(run.score, Int(run.distance / 12) + 25)
    }

    func testRecordsAreLocalAndSeparateForEachCharacter() {
        let name = "RexGameCoreTests." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: name) else { return XCTFail("Isolated preferences unavailable") }
        defer { defaults.removePersistentDomain(forName: name) }
        let store = EndlessRecordStore(defaults: defaults)
        XCTAssertEqual(store.record(230, for: .rex), 230)
        XCTAssertEqual(store.record(100, for: .rex), 230)
        XCTAssertEqual(store.best(for: .teddy), 0)
        XCTAssertEqual(store.record(91, for: .teddy), 91)
        XCTAssertEqual(EndlessRecordStore(defaults: defaults).best(for: .rex), 230)
        XCTAssertEqual(EndlessRecordStore(defaults: defaults).best(for: .teddy), 91)
    }
}
