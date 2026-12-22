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

    func testLostBridgeRunCanRetryForFreeOnEveryAttempt() {
        var game = Adventure()
        for _ in 0..<2 {
            reachBridge(&game)
            XCTAssertEqual(game.phase, .escape)
            ticks(230, Controls(), &game)
            XCTAssertEqual(game.phase, .lost)

            game.retry()
            XCTAssertEqual(game.phase, .findButton)
            XCTAssertEqual(game.position, game.level.spawn)
            XCTAssertFalse(game.crossingOpen)
        }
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

final class RelayRoomTests: XCTestCase {
    private let dt = 1.0 / 60
    func testThirtyChaptersContainDistinctTeamRelayAndFinalRescueStaysIntact() {
        for stage in StoryCampaign.levels {
            let relayRooms = stage.rooms.filter { $0.challenge.isRelay }
            XCTAssertEqual(relayRooms.count, 1, "Chapter \(stage.id)")
            guard let relay = relayRooms.first, case .relay(let gates) = relay.challenge else {
                XCTFail("Missing team relay"); continue
            }
            XCTAssertGreaterThanOrEqual(gates.count, 3)
            XCTAssertTrue(gates.contains { $0.hero == .rex })
            XCTAssertTrue(gates.contains { $0.hero == .teddy })
        }
        XCTAssertFalse(StoryCampaign.levels.last!.rooms.last!.challenge.isRelay)
    }
    func testWrongHeroCannotOperateGateAndSwappingRequiresGround() {
        let level = Level(terrain: [Platform(0, 500, 30), Platform(750, 1100, 30)],
                          bridge: Platform(500, 750, 30), button: Position(-100, -100),
                          plank: Position(-100, -100), repair: Position(-100, -100),
                          destination: Position(1000, 30), spawn: Position(60, 30))
        let gates = [RelayGate(Position(60, 30), .teddy), RelayGate(Position(190, 30), .rex)]
        var game = Adventure(level: level, challenge: .relay(gates))
        game.start()
        game.step(dt, input: Controls(interact: true))
        XCTAssertEqual(game.completedTargets, 0)
        XCTAssertFalse(game.crossingOpen)
        game.step(dt, input: Controls(swapHero: true))
        XCTAssertEqual(game.activeHero, .teddy)
        game.step(dt, input: Controls(interact: true))
        XCTAssertEqual(game.completedTargets, 1)
        game.step(dt, input: Controls(jump: true))
        game.step(dt, input: Controls(swapHero: true))
        XCTAssertEqual(game.activeHero, .teddy)
        for _ in 0..<80 { game.step(dt, input: Controls()) }
        for _ in 0..<37 { game.step(dt, input: Controls(direction: 1)) }
        game.step(dt, input: Controls(interact: true))
        XCTAssertEqual(game.completedTargets, 1)
        game.step(dt, input: Controls(swapHero: true))
        game.step(dt, input: Controls(interact: true))
        XCTAssertEqual(game.completedTargets, 2)
        XCTAssertTrue(game.crossingOpen)
    }
    func testTeddyJumpIsHigherAndOriginalAdventureCannotSwap() {
        let gates = [RelayGate(Position(190,30), .teddy)]
        var rex = Adventure(challenge: .relay(gates))
        var teddy = Adventure(challenge: .relay(gates))
        rex.start(); teddy.start()
        teddy.step(dt, input: Controls(swapHero: true))
        rex.step(dt, input: Controls(jump: true))
        teddy.step(dt, input: Controls(jump: true))
        var rexPeak = rex.position.y, teddyPeak = teddy.position.y
        for _ in 0..<70 {
            rex.step(dt, input: Controls()); teddy.step(dt, input: Controls())
            rexPeak = max(rexPeak, rex.position.y); teddyPeak = max(teddyPeak, teddy.position.y)
        }
        XCTAssertGreaterThan(teddyPeak, rexPeak + 15)
        var legacy = Adventure()
        legacy.start(); legacy.step(dt, input: Controls(swapHero: true))
        XCTAssertEqual(legacy.activeHero, .rex)
    }
}
