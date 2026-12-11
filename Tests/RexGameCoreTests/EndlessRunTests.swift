import XCTest
@testable import RexGameCore

final class EndlessRunTests: XCTestCase {
    func testSeedingAndFairGeometryAcrossTenThousandSegments() {
        let a = RunCourse(seed: 32)
        let b = RunCourse(seed: 32)
        let c = RunCourse(seed: 33)
        let theoreticalMinJump = EndlessRun.initialSpeed * 2 * EndlessRun.jumpSpeed / EndlessRun.gravity
        var different = 0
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
            if s.gap != c.segment(at: index).gap { different += 1 }
        }
        XCTAssertGreaterThan(different, 1_000)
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

    func testTimedJumpsCanTraverseAHundredSegments() {
        var run = EndlessRun(character: .teddy, seed: 21)
        run.start()
        var maxSpeed = run.speed
        for _ in 0..<20_000 {
            let s = run.course.segment(containing: run.position.x)
            let jump = s.gap > 0 && run.grounded && run.position.x >= s.landingEnd - 28
            run.tick(1.0 / 60.0, jump: jump)
            maxSpeed = max(maxSpeed, run.speed)
            guard run.phase != .finished else { break }
        }
        XCTAssertEqual(run.phase, .running)
        XCTAssertGreaterThan(run.position.x, 42_000)
        XCTAssertEqual(maxSpeed, EndlessRun.maximumSpeed)
        XCTAssertGreaterThan(run.score, 3_500)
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
