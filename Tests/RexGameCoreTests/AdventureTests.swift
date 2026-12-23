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
    func testTeamWorkshopUsesPhysicalSkillsInAllThreeWorlds() {
        for world in StoryWorld.allCases {
            let relayRooms = StoryCampaign.levels.filter { $0.id.world == world }
                .flatMap(\.rooms).filter { if case .relay = $0.challenge { return true }; return false }
            XCTAssertGreaterThanOrEqual(relayRooms.count, 4)
            for room in relayRooms {
                let gates = room.challenge.relayGates
                XCTAssertTrue(gates.contains { $0.hero == .rex && $0.requiresFlame })
                XCTAssertTrue(gates.contains { $0.hero == .teddy && $0.position.y - room.level.spawn.y >= 120 })
                XCTAssertGreaterThanOrEqual(gates.count, 3)
            }
        }
        XCTAssertFalse(StoryCampaign.levels.last!.rooms.last!.challenge.isRelay)
    }

    func testRexCannotReachHighTeddySwitchAndNeedsFlameForHisSignal() {
        let shelf = Platform(130, 250, 154)
        let level = Level(terrain: [Platform(0, 650, 30), shelf, Platform(900, 1100, 30)],
                          bridge: Platform(650, 900, 30), button: Position(-100, -100),
                          plank: Position(-100, -100), repair: Position(-100, -100),
                          destination: Position(1030, 30), spawn: Position(190, 30))
        var game = Adventure(level: level, challenge: .relay([
            RelayGate(Position(190,154), .teddy),
            RelayGate(Position(420,30), .rex, requiresFlame: true)
        ]))
        game.start()
        game.step(dt, input: Controls(jump: true))
        for _ in 0..<80 { game.step(dt, input: Controls()) }
        XCTAssertEqual(game.position.y, 30)
        game.step(dt, input: Controls(swapHero: true))
        game.step(dt, input: Controls(jump: true))
        for _ in 0..<80 { game.step(dt, input: Controls()) }
        XCTAssertEqual(game.position.y, 154)
        game.step(dt, input: Controls(interact: true))
        XCTAssertEqual(game.completedTargets, 1)
        while game.position.x < 350 { game.step(dt, input: Controls(direction: 1)) }
        for _ in 0..<80 { game.step(dt, input: Controls()) }
        game.step(dt, input: Controls(flame: true))
        XCTAssertEqual(game.completedTargets, 1)
        game.step(dt, input: Controls(swapHero: true))
        game.step(dt, input: Controls(interact: true))
        XCTAssertEqual(game.completedTargets, 1)
        game.step(dt, input: Controls(flame: true))
        XCTAssertEqual(game.completedTargets, 2)
        XCTAssertTrue(game.crossingOpen)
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

final class SentryLaneTests: XCTestCase {
    private let dt = 1.0 / 60
    func testTelegraphedLaneIsHarmlessUntilDangerAndAllowsHighRoute() {
        let lane = SentryLane(start: 200, end: 300, safeDuration: 1.4,
                              warningDuration: 0.3, dangerDuration: 0.9, bypassHeight: 118)
        XCTAssertEqual(lane.signal(at: 0.2), .safe)
        XCTAssertEqual(lane.signal(at: 1.55), .warning)
        XCTAssertEqual(lane.signal(at: 1.9), .danger)
        XCTAssertFalse(lane.hits(Position(250, 30), at: 1.55))
        XCTAssertTrue(lane.hits(Position(250, 30), at: 1.9))
        XCTAssertFalse(lane.hits(Position(250, 120), at: 1.9))
        XCTAssertFalse(lane.hits(Position(199, 30), at: 1.9))
        XCTAssertTrue(lane.clearWindow(at: 0.25, for: 1.0))
        XCTAssertFalse(lane.clearWindow(at: 1.5, for: 0.5))
    }

    func testShieldProtectsExactlyOneSentryCorridorWithoutRepeatedFrameConsumption() {
        let first = SentryLane(start: 110, end: 180, safeDuration: 0.2,
                               warningDuration: 0.1, dangerDuration: 2, offset: 0.5)
        let second = SentryLane(start: 230, end: 270, safeDuration: 0.2,
                                warningDuration: 0.1, dangerDuration: 2, offset: 0.5)
        let level = Level(terrain: [Platform(0, 420, 30)], bridge: Platform(0,0,30),
                          button: Position(-100,-100), plank: Position(-100,-100),
                          repair: Position(-100,-100), destination: Position(380,30))
        var game = Adventure(level: level, challenge: .sentries([first,second]))
        game.start()
        var hits = 0
        for _ in 0..<180 where game.phase != .lost && game.phase != .finished {
            game.step(dt, input: Controls(direction: 1, shield: hits == 0))
            if game.didConsumeShield { hits += 1 }
        }
        XCTAssertEqual(hits, 1)
        XCTAssertEqual(game.phase, .lost)
        XCTAssertGreaterThanOrEqual(game.position.x, second.start)
    }

    func testActiveLaneCostsAnAttemptButRetryRestartsTheRoomClock() {
        let lane = SentryLane(start: 100, end: 180, safeDuration: 1.4,
                              dangerDuration: 1, offset: 1.8)
        let level = Level(terrain: [Platform(0, 400, 30)], bridge: Platform(0, 0, 30),
                          button: Position(-100,-100), plank: Position(-100,-100),
                          repair: Position(-100,-100), destination: Position(340,30))
        var game = Adventure(level: level, challenge: .sentries([lane]))
        game.start()
        for _ in 0..<30 where game.phase != .lost {
            game.step(dt, input: Controls(direction: 1))
        }
        XCTAssertEqual(game.phase, .lost)
        game.retry()
        XCTAssertEqual(game.elapsed, 0)
        XCTAssertEqual(game.position, level.spawn)
        XCTAssertEqual(game.phase, .findButton)
    }
}

final class CargoRoomTests: XCTestCase {
    private let dt = 1.0 / 60
    func testTeddyCannotPushHeavyCargoButRexCan() {
        let station = CargoStation(origin: Position(160,30), plate: Position(285,30),
                                   minX: 100, maxX: 320)
        let level = Level(terrain: [Platform(0, 400, 30), Platform(650,1000,30)],
                          bridge: Platform(400,650,30), button: Position(-100,-100),
                          plank: Position(-100,-100), repair: Position(-100,-100),
                          destination: Position(900,30))
        var game = Adventure(level: level, challenge: .cargo([station]))
        game.start()
        game.step(dt, input: Controls(swapHero: true))
        for _ in 0..<100 { game.step(dt, input: Controls(direction: 1)) }
        XCTAssertEqual(game.cargoPositions[0], station.origin)
        XCTAssertFalse(game.crossingOpen)
        game.step(dt, input: Controls(swapHero: true))
        for _ in 0..<120 { game.step(dt, input: Controls(direction: 1)) }
        XCTAssertTrue(game.crossingOpen)
    }

    func testCratePushLatchesMatchingPlateAndRetryResets() {
        let station = CargoStation(origin: Position(160, 30), plate: Position(290, 30),
                                   minX: 100, maxX: 320)
        let level = Level(terrain: [Platform(0, 400, 30), Platform(650, 1000, 30)],
                          bridge: Platform(400,650,30), button: Position(-100,-100), plank: Position(-100,-100),
                          repair: Position(-100,-100), destination: Position(900,30))
        var game = Adventure(level: level, challenge: .cargo([station]))
        game.start()
        XCTAssertFalse(game.crossingOpen)
        for _ in 0..<300 where !game.crossingOpen && game.phase != .lost {
            game.step(dt, input: Controls(direction: 1))
        }
        XCTAssertEqual(game.cargoPositions[0], station.plate)
        XCTAssertEqual(game.cargoCompleted, [0])
        XCTAssertTrue(game.crossingOpen)
        // A settled crate cannot undo the opened pressure plate.
        for _ in 0..<10 { game.step(dt, input: Controls(direction: -1)) }
        XCTAssertEqual(game.cargoPositions[0], station.plate)
    }
}

final class EarnedAbilityPhysicsTests: XCTestCase {
    private let dt = 1.0 / 60.0
    private func flat(bonuses: [Position] = []) -> Level {
        Level(terrain: [Platform(0,500,30)], bridge: Platform(0,0,30),
              button: Position(-100,-100), plank: Position(-100,-100), repair: Position(-100,-100),
              destination: Position(450,30), bonusButtons: bonuses)
    }

    func testEarnedMoonLeapIsActualTeddyAirJumpNotRexJump() {
        var rex = Adventure(level:flat(), challenge:.clues([]))
        rex.start()
        rex.step(dt,input:Controls(jump:true))
        rex.step(dt,input:Controls())
        rex.step(dt,input:Controls(jump:true,reserveAirJump:true))
        XCTAssertFalse(rex.didAirJump)
        var teddy = Adventure(level:flat(), challenge:.clues([]))
        teddy.start()
        teddy.step(dt,input:Controls(swapHero:true))
        teddy.step(dt,input:Controls(jump:true))
        teddy.step(dt,input:Controls())
        teddy.step(dt,input:Controls(jump:true,reserveAirJump:true))
        XCTAssertTrue(teddy.didAirJump)
        teddy.step(dt,input:Controls())
        teddy.step(dt,input:Controls(jump:true,reserveAirJump:false))
        XCTAssertFalse(teddy.didAirJump)
    }

    func testEarnedGuardActuallyBlocksOneHitForRexOnly() {
        let hazard = SentryLane(start:100,end:180,safeDuration:0.2,
                               warningDuration:0.1,dangerDuration:2,offset:0.5)
        let nextHazard = SentryLane(start:230,end:270,safeDuration:0.2,
                                   warningDuration:0.1,dangerDuration:2,offset:0.5)
        var rex = Adventure(level:flat(),challenge:.sentries([hazard,nextHazard]))
        rex.start()
        var consumed = false
        for _ in 0..<180 where rex.phase != .lost && rex.phase != .finished {
            rex.step(dt,input:Controls(direction:1,reserveShield:!consumed))
            if rex.didConsumeShield { consumed = true }
        }
        XCTAssertTrue(consumed)
        XCTAssertEqual(rex.phase,.lost)
        XCTAssertGreaterThanOrEqual(rex.position.x,nextHazard.start)
        var teddy = Adventure(level:flat(),challenge:.sentries([hazard]))
        teddy.start()
        teddy.step(dt,input:Controls(swapHero:true))
        for _ in 0..<60 where teddy.phase != .lost {
            teddy.step(dt,input:Controls(direction:1,reserveShield:true))
        }
        XCTAssertEqual(teddy.phase,.lost)
        XCTAssertFalse(teddy.didConsumeShield)
    }

    func testMoonCompassWidensOnlyOptionalButtonPickup() {
        let level = flat(bonuses:[Position(190,30)])
        let challenge = StoryRoomChallenge.clues([Position(310,30)])
        var ordinary = Adventure(level:level,challenge:challenge)
        var compass = Adventure(level:level,challenge:challenge,buttonAttraction:true)
        ordinary.start(); compass.start()
        while ordinary.position.x < 155 {
            ordinary.step(dt,input:Controls(direction:1))
            compass.step(dt,input:Controls(direction:1))
        }
        XCTAssertTrue(ordinary.collectedButtonIndices.isEmpty)
        XCTAssertEqual(compass.collectedButtonIndices,[0])
        while compass.position.x < 279 { compass.step(dt,input:Controls(direction:1)) }
        XCTAssertEqual(compass.completedTargets,0)
        while compass.position.x < 288 { compass.step(dt,input:Controls(direction:1)) }
        XCTAssertEqual(compass.completedTargets,1)
    }

    func testActualAuthoredRescueRoomsRejectSwappingButTeamReturnsAfterRescue() throws {
        let ids: [(StoryStageID,Int)] = [
            (.init(world:.toyRoom,number:1),0),
            (.init(world:.pillowForest,number:7),1),
            (.init(world:.nightStation,number:10),3)
        ]
        for (id,index) in ids {
            let stage = try XCTUnwrap(StoryCampaign.stage(id))
            XCTAssertTrue(stage.isTeddyRescueRoom(index))
            var game = try XCTUnwrap(stage.adventure(roomIndex:index))
            game.start()
            game.step(dt,input:Controls(swapHero:true))
            XCTAssertEqual(game.activeHero,.rex)
            XCTAssertFalse(game.canSwapHero)
            if index + 1 < stage.rooms.count {
                XCTAssertTrue(try XCTUnwrap(stage.adventure(roomIndex:index+1)).canSwapHero)
            }
        }
    }
}

final class ChaseRailLogicTests: XCTestCase {
    private let dt = 1.0/60
    private func level(chaseSpeed:Double=320,withGap:Bool=false) -> Level {
        Level(terrain: withGap ? [Platform(0,260,30), Platform(365,475,30), Platform(535,800,30)] : [Platform(0,1000,30)],
              bridge: Platform(260,365,30), button:Position(75,30), plank:Position(96,30),
              repair:Position(132,30), destination:Position(730,30),
              runSpeed:260,chaseSpeed:chaseSpeed,bonusButtons:[],firePickups:[])
    }

    func testMotorUsesContinuousLowerRailAcrossPlayerGapsAndStartsOnlyOnRepair() throws {
        var game = Adventure(level:level(withGap:true))
        let rail=try XCTUnwrap(game.chaseRail)
        XCTAssertLessThan(rail.y,30)
        XCTAssertGreaterThanOrEqual(rail.pressureTop,30+180)
        for x in [260.0,310,365,475,500,535,730] {
            XCTAssertTrue(rail.supportsFront(at:x))
            XCTAssertEqual(rail.motorFront(at:x),Position(x,rail.y))
        }
        let parked=try XCTUnwrap(game.chaseMotorFront)
        XCTAssertFalse(game.isChaseMotorActive)
        game.start()
        for _ in 0..<30 { game.step(dt,input:Controls()) }
        XCTAssertEqual(game.chaseMotorFront,parked)
        XCTAssertFalse(game.isChaseMotorActive)
        for _ in 0..<45 where game.phase != .escape {
            game.step(dt,input:Controls(direction:1,interact:true))
        }
        XCTAssertEqual(game.phase,.escape)
        XCTAssertTrue(game.isChaseMotorActive)
        let x=game.collapseX
        game.step(dt,input:Controls())
        XCTAssertGreaterThan(game.collapseX,x)
        XCTAssertEqual(game.chaseMotorFront,Position(game.collapseX,rail.y))
    }

    func testShieldStallsMotorInsteadOfTeleportingItBackward() {
        var game=Adventure(level:level(chaseSpeed:370))
        game.start()
        for _ in 0..<50 where game.phase != .escape {
            game.step(dt,input:Controls(direction:1,interact:true,allowExit:false))
        }
        XCTAssertEqual(game.phase,.escape)
        var consumed=false
        for _ in 0..<150 where !consumed && game.phase != .lost {
            let x=game.collapseX
            game.step(dt,input:Controls(allowExit:false,shield:true))
            XCTAssertGreaterThanOrEqual(game.collapseX,x)
            consumed=game.didConsumeShield
        }
        XCTAssertTrue(consumed)
        XCTAssertGreaterThan(game.motorStallRemaining,0)
        let stoppedX=game.collapseX
        for _ in 0..<12 { game.step(dt,input:Controls(allowExit:false)) }
        XCTAssertEqual(game.collapseX,stoppedX,accuracy:0.0001)
        XCTAssertEqual(game.phase,.escape)
        XCTAssertFalse(game.didConsumeShield)
        XCTAssertGreaterThan(game.position.x,stoppedX)
    }

    func testActualExitTriggerRespectsRequiredObjectiveAndSharedVisibleRadius() {
        let world=Level(terrain:[Platform(0,450,30)],bridge:Platform(0,0,30),
                        button:Position(-100,-100),plank:Position(-100,-100),repair:Position(-100,-100),
                        destination:Position(350,30),bonusButtons:[],firePickups:[])
        var game=Adventure(level:world,challenge:.clues([Position(140,30)]))
        XCTAssertFalse(game.exitReady())
        game.start()
        while game.position.x < 320 { game.step(dt,input:Controls(direction:1,allowExit:false)) }
        XCTAssertTrue(game.isAtExit())
        XCTAssertEqual(game.exitHalfWidth,42)
        XCTAssertTrue(game.exitReady())
        XCTAssertFalse(game.exitReady(allowExit:false))
        XCTAssertNotEqual(game.phase,.finished)
        game.step(dt,input:Controls())
        XCTAssertEqual(game.phase,.finished)
        XCTAssertNil(game.chaseRail)
    }
}

final class AdventureLossReasonTests: XCTestCase {
    private let dt=1.0/60
    func testPitReasonAndRetryClearOnlyCurrentRoomFailure() {
        let level=Level(terrain:[Platform(0,190,30),Platform(500,800,30)],bridge:Platform(0,0,30),
                        button:Position(-100,-100),plank:Position(-100,-100),repair:Position(-100,-100),
                        destination:Position(730,30),bonusButtons:[],firePickups:[])
        var game=Adventure(level:level,challenge:.clues([]))
        game.start()
        for _ in 0..<180 where game.phase != .lost { game.step(dt,input:Controls(direction:1)) }
        XCTAssertEqual(game.phase,.lost); XCTAssertEqual(game.lossReason,.pit)
        let time=game.activePlayTime
        game.retry()
        XCTAssertEqual(game.position,level.spawn)
        XCTAssertNil(game.lossReason)
        XCTAssertEqual(game.activePlayTime,time)
    }

    func testEnemyAndTimedTrapReportDifferentActualReasons() {
        let level=Level(terrain:[Platform(0,500,30)],bridge:Platform(0,0,30),
                        button:Position(-100,-100),plank:Position(-100,-100),repair:Position(-100,-100),
                        destination:Position(450,30),bonusButtons:[],
                        enemies:[ClockworkEnemy(kind:.roller,minX:150,maxX:150,groundY:30)],firePickups:[])
        var foe=Adventure(level:level,challenge:.clues([]))
        foe.start()
        for _ in 0..<90 where foe.phase != .lost { foe.step(dt,input:Controls(direction:1)) }
        XCTAssertEqual(foe.lossReason,.enemy)
        let trap=SentryLane(start:110,end:130,safeDuration:0.2,warningDuration:0.1,dangerDuration:2,offset:0.5)
        let flat=Level(terrain:[Platform(0,500,30)],bridge:Platform(0,0,30),button:Position(-100,-100),
                       plank:Position(-100,-100),repair:Position(-100,-100),destination:Position(450,30),
                       bonusButtons:[],firePickups:[])
        var warning=Adventure(level:flat,challenge:.sentries([trap]))
        warning.start()
        for _ in 0..<90 where warning.phase != .lost { warning.step(dt,input:Controls(direction:1)) }
        XCTAssertEqual(warning.lossReason,.trap)
    }

    func testCaughtByPoweredServiceMotorReportsPressureReason() {
        let level=Level(terrain:[Platform(0,1000,30)],bridge:Platform(0,0,30),
                        button:Position(75,30),plank:Position(96,30),repair:Position(130,30),
                        destination:Position(960,30),runSpeed:250,chaseSpeed:600,
                        bonusButtons:[],firePickups:[])
        var game=Adventure(level:level)
        game.start()
        for _ in 0..<240 where game.phase != .lost { game.step(dt,input:Controls(direction:1,interact:true,allowExit:false)) }
        XCTAssertEqual(game.phase,.lost)
        XCTAssertEqual(game.lossReason,.service)
    }
}
