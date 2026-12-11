import XCTest
@testable import RexGameCore

final class StoryFireTests: XCTestCase {
    private func target(_ id: String, _ kind: StoryFireTarget.Kind,
                        _ x: Double, _ y: Double = 42, radius: Double = 12) -> StoryFireTarget {
        StoryFireTarget(id: id, kind: kind, center: Position(x, y), radius: radius)
    }

    func testBreathOnlyReachesNearestForwardScenery() {
        var state = StoryFireState(targets: [
            target("behind", .lamp, 12),
            target("far", .paper, 148),
            target("front", .cobweb, 75),
            target("high", .lamp, 52, 90)
        ])
        let result = state.breathe(from: Position(40, 42), facing: .right)
        XCTAssertEqual(result?.resolvedTargetID, "front")
        XCTAssertEqual(result?.end, Position(63, 42))
        XCTAssertEqual(state.resolvedTargets, ["front"])

        state.advance(StoryFireState.cooldown)
        XCTAssertEqual(state.breathe(from: Position(40, 42), facing: .right)?.resolvedTargetID, "far")
        state.advance(StoryFireState.cooldown)
        XCTAssertEqual(state.breathe(from: Position(40, 42), facing: .left)?.resolvedTargetID, "behind")
    }

    func testWhiffStillHasCooldownAndDoesNotReachOffscreenTargets() {
        var state = StoryFireState(targets: [target("far", .lamp, 200)])
        XCTAssertEqual(state.breathe(from: Position(0, 42), facing: .right)?.end,
                       Position(StoryFireState.reach, 42))
        XCTAssertTrue(state.resolvedTargets.isEmpty)
        XCTAssertNil(state.breathe(from: Position(160, 42), facing: .right))
        state.advance(0.3)
        state.advance(.nan)
        state.advance(-1)
        XCTAssertGreaterThan(state.remainingCooldown, 0)
        XCTAssertNil(state.breathe(from: Position(160, 42), facing: .right))
        state.advance(1)
        XCTAssertEqual(state.breathe(from: Position(160, 42), facing: .right)?.resolvedTargetID, "far")
    }

    func testSolidWallWinsTieAndDoesNotAffectFutureBreath() {
        var state = StoryFireState(targets: [target("paper", .paper, 80)])
        let blocked = state.breathe(from: Position(40, 42), facing: .right, occludedAt: 28)
        XCTAssertEqual(blocked?.end, Position(68, 42))
        XCTAssertNil(blocked?.resolvedTargetID)
        state.advance(1)
        XCTAssertEqual(state.breathe(from: Position(40, 42), facing: .right, occludedAt: 29)?.resolvedTargetID, "paper")
    }

    func testPracticeAndMasteryTargetsAreIndependentAndResetWithRoom() {
        var state = StoryFireState(targets: [target("practice", .lamp, 50), target("mastery", .cobweb, 120)])
        XCTAssertTrue(state.requiredTargetsResolved([]))
        XCTAssertFalse(state.requiredTargetsResolved(["practice"]))
        state.breathe(from: Position(10, 42), facing: .right)
        XCTAssertTrue(state.requiredTargetsResolved(["practice"]))
        XCTAssertFalse(state.requiredTargetsResolved(["practice", "mastery"]))
        state.advance(1)
        state.breathe(from: Position(30, 42), facing: .right)
        XCTAssertTrue(state.requiredTargetsResolved(["practice", "mastery"]))
        XCTAssertFalse(state.requiredTargetsResolved(["missing"]))
        state.reset()
        XCTAssertTrue(state.resolvedTargets.isEmpty)
        XCTAssertEqual(state.remainingCooldown, 0)
    }

    func testInvalidGeometryAndDuplicateIDsCannotCorruptState() {
        var state = StoryFireState(targets: [
            target("a", .lamp, 50), target("a", .paper, 60),
            target("b", .cobweb, .nan), target("c", .paper, 60, radius: -1),
            target("", .lamp, 55)
        ])
        XCTAssertEqual(state.targets.map(\.id), ["a"])
        XCTAssertNil(state.breathe(from: Position(.infinity, 42), facing: .right))
        XCTAssertNil(state.breathe(from: Position(10, 42), facing: .right, occludedAt: -.infinity))
        XCTAssertEqual(state.remainingCooldown, 0)
        XCTAssertEqual(state.breathe(from: Position(10, 42), facing: .right)?.resolvedTargetID, "a")
    }
}
