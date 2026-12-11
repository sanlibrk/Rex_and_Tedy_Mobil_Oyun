import XCTest
@testable import RexGameCore

final class AdventureTests: XCTestCase {
    private func ticks(_ count: Int, _ input: Controls = Controls(), _ game: inout Adventure) {
        for _ in 0..<count { game.step(1.0 / 60.0, input: input) }
    }

    private func advance(_ game: inout Adventure, to target: Double, jump: Bool = false) {
        if jump { ticks(1, Controls(direction: 1, jump: true), &game) }
        for _ in 0..<800 where game.position.x < target && game.phase != .lost && game.phase != .finished {
            ticks(1, Controls(direction: 1), &game)
        }
    }

    private func reachBridge(_ game: inout Adventure) {
        game.start()
        advance(&game, to: 245)
        advance(&game, to: 354, jump: true)
        ticks(50, Controls(), &game)
        advance(&game, to: 526, jump: true)
        ticks(50, Controls(), &game)
        advance(&game, to: 822)
        ticks(1, Controls(interact: true), &game)
    }

    func testCompleteAdventureFromStartToTeddy() {
        var game = Adventure()
        XCTAssertEqual(game.phase, .intro)
        reachBridge(&game)
        XCTAssertEqual(game.phase, .escape)
        advance(&game, to: 1388)
        advance(&game, to: 1650, jump: true)
        advance(&game, to: 1763)
        advance(&game, to: 2020, jump: true)
        advance(&game, to: 2300)
        XCTAssertEqual(game.phase, .finished)
    }

    func testMissedJumpCanAlwaysRetryForFree() {
        var game = Adventure()
        reachBridge(&game)
        ticks(230, Controls(), &game)
        XCTAssertEqual(game.phase, .lost)
        game.retry()
        XCTAssertEqual(game.phase, .findButton)
        XCTAssertEqual(game.position, Position(66, 30))
    }

    func testNoRewardByDefaultAndFailedCompletionDoesNotSpendReward() {
        var policy = SecondChancePolicy()
        var game = Adventure()
        XCTAssertFalse(policy.canOffer(providerAvailable: false))
        XCTAssertFalse(policy.applyReward(true, to: &game))
        reachBridge(&game)
        ticks(230, Controls(), &game)
        XCTAssertFalse(policy.applyReward(false, to: &game))
        XCTAssertTrue(policy.applyReward(true, to: &game))
        XCTAssertEqual(game.phase, .escape)
        ticks(230, Controls(), &game)
        XCTAssertFalse(policy.applyReward(true, to: &game))
    }

    func testNonFiniteOrPausedFramesCannotMovePlayer() {
        var game = Adventure()
        game.step(1, input: Controls(direction: 1))
        XCTAssertEqual(game.position, Position(66, 30))
        game.start()
        game.step(.infinity, input: Controls(direction: 1))
        XCTAssertEqual(game.position, Position(66, 30))
    }
}
