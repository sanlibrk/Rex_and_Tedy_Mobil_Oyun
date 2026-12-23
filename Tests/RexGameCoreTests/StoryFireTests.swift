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

final class StoryCombatTests: XCTestCase {
    private let dt = 1.0/60
    private func level(enemies: [ClockworkEnemy] = [], ammo: [Position] = []) -> Level {
        Level(terrain: [Platform(0,600,30)], bridge: Platform(0,0,30),
              button: Position(-100,-100), plank: Position(-100,-100), repair: Position(-100,-100),
              destination: Position(560,30), bonusButtons: [], enemies: enemies,firePickups:ammo)
    }

    func testLimitedFireMissConsumesAmmoAndRoadPickupRefillsWithCap() {
        var game = Adventure(level:level(ammo:[Position(155,30)]),challenge:.clues([]))
        game.start()
        XCTAssertEqual(game.fireAmmo,1)
        game.step(dt,input:Controls(flame:true))
        XCTAssertNotNil(game.lastFireShot)
        XCTAssertEqual(game.fireAmmo,0)
        for _ in 0..<90 { game.step(dt,input:Controls(flame:true)) }
        XCTAssertNil(game.lastFireShot)
        XCTAssertEqual(game.fireAmmo,0)
        while game.position.x < 150 { game.step(dt,input:Controls(direction:1)) }
        XCTAssertEqual(game.fireAmmo,1)
        XCTAssertEqual(game.collectedFirePickupIndices,[0])
        XCTAssertTrue(game.replenishFire(99))
        XCTAssertEqual(game.fireAmmo,Adventure.fireAmmoCapacity)
        XCTAssertFalse(game.replenishFire(1))
        game.step(dt,input:Controls(swapHero:true))
        game.step(dt,input:Controls(flame:true))
        XCTAssertNil(game.lastFireShot)
        XCTAssertEqual(game.fireAmmo,Adventure.fireAmmoCapacity)
    }

    func testFireShotActuallyDisablesFirstSupportedToyNotAllToysAndNoRefund() {
        let enemies=[
            ClockworkEnemy(kind:.roller,minX:145,maxX:145,groundY:30),
            ClockworkEnemy(kind:.roller,minX:200,maxX:200,groundY:30)
        ]
        var game=Adventure(level:level(enemies:enemies),challenge:.clues([]))
        game.start(); game.step(dt,input:Controls(flame:true))
        XCTAssertEqual(game.disabledEnemies,[0])
        XCTAssertEqual(game.lastEnemyDisables.first?.cause,.flame)
        XCTAssertEqual(game.lastFireShot?.hitEnemy,0)
        XCTAssertEqual(game.fireAmmo,0)
        XCTAssertFalse(game.disabledEnemies.contains(1))
    }

    func testFirstSceneryHitOccludesEnemyAndNeverDisablesBothInOneShot() {
        let enemy=ClockworkEnemy(kind:.roller,minX:180,maxX:180,groundY:30)
        let prop=StoryFireTarget(id:"crate",kind:.supplyCrate,center:Position(125,54),radius:18)
        var game=Adventure(level:level(enemies:[enemy]),challenge:.clues([]))
        game.start()
        game.step(dt,input:Controls(flame:true,fireTargets:[prop]))
        XCTAssertEqual(game.lastFireShot?.hitPropID,"crate")
        XCTAssertNil(game.lastFireShot?.hitEnemy)
        XCTAssertTrue(game.disabledEnemies.isEmpty)
        XCTAssertLessThan(game.lastFireShot!.end.x,180)
        var scenery=StoryFireState(targets:[prop])
        XCTAssertTrue(scenery.acceptResolvedProp("crate"))
        XCTAssertFalse(scenery.acceptResolvedProp("crate"))
        XCTAssertTrue(game.replenishFire(1))
        for _ in 0..<50 { game.step(dt,input:Controls()) }
        game.step(dt,input:Controls(flame:true,fireTargets:[]))
        XCTAssertEqual(game.lastFireShot?.hitEnemy,0)
        XCTAssertNil(game.lastFireShot?.hitPropID)
        XCTAssertEqual(game.disabledEnemies,[0])
    }

    func testDescendingStompDisablesToyAndAwardsOneEmberSideContactLoses() {
        let enemy=ClockworkEnemy(kind:.roller,minX:170,maxX:170,groundY:30)
        var stomp=Adventure(level:level(enemies:[enemy]),challenge:.clues([]))
        stomp.start()
        stomp.step(dt,input:Controls(direction:1,jump:true))
        while stomp.position.x < 168 { stomp.step(dt,input:Controls(direction:1)) }
        for _ in 0..<80 where stomp.disabledEnemies.isEmpty && stomp.phase != .lost {
            stomp.step(dt,input:Controls())
        }
        XCTAssertEqual(stomp.disabledEnemies,[0])
        XCTAssertEqual(stomp.lastEnemyDisables.first?.cause,.stomp)
        XCTAssertEqual(stomp.fireAmmo,2)
        XCTAssertNotEqual(stomp.phase,.lost)
        var side=Adventure(level:level(enemies:[enemy]),challenge:.clues([]))
        side.start()
        for _ in 0..<90 where side.phase != .lost { side.step(dt,input:Controls(direction:1)) }
        XCTAssertEqual(side.phase,.lost)
        XCTAssertTrue(side.disabledEnemies.isEmpty)
    }

    func testSpringToyHasGroundedWarningAndVisibleHop() {
        let spring=ClockworkEnemy(kind:.spring,minX:150,maxX:170,groundY:30,period:2)
        XCTAssertEqual(spring.position(at:0).y,30)
        XCTAssertTrue(spring.winding(at:1.1))
        XCTAssertGreaterThan(spring.position(at:1.65).y,48)
        XCTAssertEqual(spring.position(at:2).y,30,accuracy:0.001)
    }

    func testMandatoryFlamePuzzleCannotSoftlockOnMissAndDoesNotRefillWhileFull() {
        let gate=RelayGate(Position(240,30),.rex,requiresFlame:true)
        var game=Adventure(level:level(),challenge:.relay([gate]))
        game.start(); game.step(dt,input:Controls(flame:true))
        XCTAssertEqual(game.fireAmmo,0)
        XCTAssertEqual(game.completedTargets,0)
        // Waiting away from the pedestal must not generate combat ammo.
        for _ in 0..<120 { game.step(dt,input:Controls()) }
        XCTAssertEqual(game.fireAmmo,0)
        while game.position.x < 165 { game.step(dt,input:Controls(direction:1)) }
        for _ in 0..<100 { game.step(dt,input:Controls()) }
        XCTAssertEqual(game.fireAmmo,1)
        for _ in 0..<120 { game.step(dt,input:Controls()) }
        XCTAssertEqual(game.fireAmmo,1)
        game.step(dt,input:Controls(flame:true))
        XCTAssertEqual(game.completedTargets,1)
        XCTAssertTrue(game.crossingOpen)
        XCTAssertNil(game.requiredFireRefillPoint)
        for _ in 0..<120 { game.step(dt,input:Controls()) }
        XCTAssertEqual(game.fireAmmo,0)
    }

    func testAuthoredCombatUsesBothTypesOnSupportedTerrainWithoutEveryRoomFight() {
        let rooms=StoryCampaign.levels.flatMap(\.rooms)
        let fights=rooms.filter { !$0.level.enemies.isEmpty }
        XCTAssertGreaterThan(fights.count,8)
        XCTAssertLessThan(fights.count,rooms.count/2)
        XCTAssertTrue(fights.flatMap { $0.level.enemies }.contains { $0.kind == .spring })
        XCTAssertTrue(fights.flatMap { $0.level.enemies }.contains { $0.kind == .roller })
        for room in fights {
            for enemy in room.level.enemies {
                XCTAssertTrue(room.level.terrain.contains { $0.y == enemy.groundY &&
                    $0.x0 + ClockworkEnemy.halfWidth <= enemy.minX &&
                    $0.x1 - ClockworkEnemy.halfWidth >= enemy.maxX })
            }
            XCTAssertFalse(room.level.firePickups.isEmpty)
        }
    }
}
