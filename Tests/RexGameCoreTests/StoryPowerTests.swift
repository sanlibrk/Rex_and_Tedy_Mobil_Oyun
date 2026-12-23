import XCTest
@testable import RexGameCore

final class StoryPowerTests: XCTestCase {
    private func crate(_ id: String = "crate", _ reward: StoryPowerReward = .airJump,
                       _ x: Double = 90, _ y: Double = 50) -> StorySupplyCrate {
        StorySupplyCrate(id: id, center: Position(x, y), reward: reward)
    }

    func testStompRequiresDescendingSweptTopContact() {
        var state = StoryPowerState(crates: [crate()])
        XCTAssertNil(state.stomp(from: Position(90, 50), to: Position(90, 80)))
        XCTAssertNil(state.stomp(from: Position(20, 80), to: Position(20, 50)))
        XCTAssertNil(state.stomp(from: Position(90, 63), to: Position(90, 51)))
        XCTAssertEqual(state.stomp(from: Position(60, 90), to: Position(100, 50))?.brokenUsing, .stomp)
        XCTAssertEqual(state.drops.first?.position, Position(90, 68))
        XCTAssertTrue(state.isBroken("crate"))
        XCTAssertNil(state.stomp(from: Position(90, 90), to: Position(90, 50)))
    }

    func testSweptStompChoosesHighestCrate() {
        var state = StoryPowerState(crates: [crate("lower"), crate("upper", .shield, 90, 82)])
        XCTAssertEqual(state.stomp(from: Position(90, 120), to: Position(90, 55))?.crateID, "upper")
        XCTAssertFalse(state.isBroken("lower"))
    }

    func testFlameDropsOneRewardButDoesNotGrantItRemotely() {
        var state = StoryPowerState(crates: [crate("shield", .shield)])
        XCTAssertNil(state.breakCrate("missing", using: .flame))
        XCTAssertEqual(state.breakCrate("shield", using: .flame)?.reward, .shield)
        XCTAssertFalse(state.consumeShield())
        XCTAssertNil(state.breakCrate("shield", using: .flame))
        XCTAssertNil(state.collect(near: Position(50, 58)))
        XCTAssertEqual(state.collect(near: Position(90, 58))?.brokenUsing, .flame)
        XCTAssertTrue(state.drops.isEmpty)
        XCTAssertTrue(state.consumeShield())
        XCTAssertFalse(state.consumeShield())
    }

    func testAirJumpHasOneChargeAndExpires() {
        var state = StoryPowerState(crates: [crate("first"), crate("second")])
        state.breakCrate("first", using: .flame)
        state.collect(near: Position(90, 60))
        state.advance(.nan)
        XCTAssertEqual(state.airJumpRemaining, StoryPowerState.airJumpLifetime)
        XCTAssertTrue(state.consumeAirJump())
        XCTAssertFalse(state.consumeAirJump())
        state.breakCrate("second", using: .stomp)
        state.collect(near: Position(90, 60))
        state.advance(StoryPowerState.airJumpLifetime)
        XCTAssertFalse(state.consumeAirJump())
    }

    func testDistinctButtonsChargeOnePowerAndCannotBeFarmedByStandingStill() {
        var state = StoryPowerState()
        XCTAssertFalse(state.chargeAfterButtons(previous: 1, current: 2, reward: .shield))
        XCTAssertTrue(state.chargeAfterButtons(previous: 2, current: 3, reward: .shield))
        XCTAssertTrue(state.consumeShield())
        XCTAssertFalse(state.chargeAfterButtons(previous: 3, current: 3, reward: .shield))
        XCTAssertFalse(state.consumeShield())
        XCTAssertTrue(state.chargeAfterButtons(previous: 5, current: 7, reward: .airJump))
        XCTAssertTrue(state.consumeAirJump())
        XCTAssertFalse(state.consumeAirJump())
    }

    func testSameRewardRefreshesInsteadOfStackingAndResetClearsRoom() {
        var state = StoryPowerState(crates: [crate("a", .shield), crate("b", .shield), crate("c")])
        state.breakCrate("a", using: .flame)
        state.collect(near: Position(90, 68))
        state.advance(3)
        state.breakCrate("b", using: .stomp)
        state.collect(near: Position(90, 68))
        XCTAssertEqual(state.shieldRemaining, StoryPowerState.shieldLifetime)
        XCTAssertTrue(state.consumeShield())
        XCTAssertFalse(state.consumeShield())
        state.breakCrate("c", using: .stomp)
        state.reset()
        XCTAssertTrue(state.brokenCrateIDs.isEmpty)
        XCTAssertTrue(state.drops.isEmpty)
        XCTAssertFalse(state.consumeAirJump())
    }
}

extension StoryPowerTests {
    func testEmberCrateDropWaitsUntilAmmoCanBeAcceptedWithoutGrantingShield() {
        let crate=StorySupplyCrate(id:"embers",center:Position(90,50),reward:.ember)
        var state=StoryPowerState(crates:[crate])
        XCTAssertEqual(state.breakCrate("embers",using:.stomp)?.reward,.ember)
        XCTAssertNil(state.collect(near:Position(90,68),allowEmber:false))
        XCTAssertEqual(state.drops.count,1)
        XCTAssertEqual(state.collect(near:Position(90,68),allowEmber:true)?.reward,.ember)
        XCTAssertFalse(state.consumeShield())
        XCTAssertFalse(state.consumeAirJump())
    }
}
