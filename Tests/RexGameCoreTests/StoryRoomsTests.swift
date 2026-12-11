import XCTest
@testable import RexGameCore

final class StoryRoomsTests: XCTestCase {
    private let dt = 1.0 / 60.0

    func testExactlyThirtyStagesWithSixtyFiveRoomLayouts() {
        XCTAssertEqual(StoryCampaign.levels.count, 30)
        XCTAssertEqual(StoryCampaign.first.rooms.count, 1)
        XCTAssertEqual(StoryCampaign.first.rooms[0].level.terrain, Level.lostButton.terrain)
        let extra = StoryCampaign.levels.flatMap { Array($0.rooms.dropFirst()) }
        XCTAssertEqual(extra.count, 35)
        XCTAssertEqual(StoryCampaign.levels.flatMap(\.rooms).count, 65)
        for stage in StoryCampaign.levels where [4, 10].contains(stage.id.number) {
            XCTAssertEqual(stage.rooms.count, 3)
        }
        let geometries = extra.map { room in
            room.level.terrain.map { segment in [segment.x0, segment.x1, segment.y].map { String($0) }.joined(separator: ":") }.joined(separator: "|")
        }
        XCTAssertEqual(Set(geometries).count, 35)
    }

    func testAllAdditionalRoomsCompleteWithNativePhysicsAndControls() {
        for stage in StoryCampaign.levels {
            for (index, room) in stage.rooms.dropFirst().enumerated() {
                var game = Adventure(level: room.level, challenge: room.challenge)
                let tag = "world=\(stage.id.world.rawValue) level=\(stage.id.number) room=\(index + 2)"
                game.start()
                switch room.challenge {
                case .clues:
                    let steps = room.level.terrain.filter { $0.y > 30 }.sorted { $0.x0 < $1.x0 }
                    for (i, step) in steps.enumerated() {
                        drive(&game, to: i == 0 ? step.x0 - 58 : steps[i - 1].x1 - 20)
                        drive(&game, to: (step.x0 + step.x1) / 2, jump: true)
                        wait(&game, frames: 66)
                        XCTAssertTrue(game.grounded, tag)
                        XCTAssertEqual(game.position.y, step.y, accuracy: 0.001, tag)
                    }
                    XCTAssertEqual(game.completedTargets, steps.count, tag)
                case .switches(let positions):
                    XCTAssertFalse(game.crossingOpen, tag)
                    for (i, position) in positions.enumerated() {
                        drive(&game, to: position.x)
                        game.step(dt, input: Controls(interact: true))
                        XCTAssertEqual(game.completedTargets, i + 1, tag)
                    }
                    XCTAssertTrue(game.crossingOpen, tag)
                case .ferry:
                    let edge = room.level.terrain[0].x1
                    let bank = room.level.terrain[1].x0
                    let ferry = room.level.movingTerrain[0]
                    drive(&game, to: edge - 31)
                    drive(&game, to: (ferry.center.x0 + ferry.center.x1) / 2, jump: true)
                    for _ in 0..<70 where !game.rodeMovingSupport && game.phase != .lost {
                        game.step(dt, input: Controls())
                    }
                    XCTAssertTrue(game.rodeMovingSupport, tag)
                    drive(&game, to: bank + 73, jump: true)
                case .bridgeRepair:
                    XCTFail("An additional room should use a dedicated mechanic: " + tag)
                }
                drive(&game, to: room.level.destination.x)
                XCTAssertEqual(game.phase, .finished, tag)
            }
        }
    }

    func testIncorrectLeverDoesNotOpenBridgeAndFreeRetryRestartsRoom() {
        let id = StoryStageID(world: .toyRoom, number: 4)
        guard let room = StoryCampaign.stage(id)?.rooms.last,
              case let .switches(positions) = room.challenge else {
            return XCTFail("This room should contain ordered levers")
        }
        var game = Adventure(level: room.level, challenge: room.challenge)
        game.start()
        drive(&game, to: positions[1].x)
        game.step(dt, input: Controls(interact: true))
        XCTAssertFalse(game.crossingOpen)
        XCTAssertEqual(game.completedTargets, 0)
        drive(&game, to: room.level.bridge.x0 + 65)
        wait(&game, frames: 70)
        XCTAssertEqual(game.phase, .lost)
        game.retry()
        XCTAssertEqual(game.phase, .repairBridge)
        XCTAssertEqual(game.position, room.level.spawn)
        XCTAssertEqual(game.completedTargets, 0)
        XCTAssertFalse(game.crossingOpen)
    }

    private func drive(_ game: inout Adventure, to x: Double, jump: Bool = false) {
        let direction = game.position.x < x ? 1.0 : -1.0
        if jump { game.step(dt, input: Controls(direction: direction, jump: true)) }
        for _ in 0..<1800 {
            if (game.position.x - x) * direction >= 0 || game.phase == .lost || game.phase == .finished { break }
            game.step(dt, input: Controls(direction: direction))
        }
    }

    private func wait(_ game: inout Adventure, frames: Int) {
        for _ in 0..<frames { game.step(dt, input: Controls()) }
    }
}
