import SpriteKit
import RexGameCore

protocol AdventureSceneHUD: AnyObject {
    func show(phase: Phase)
    func updateRunHUD(buttons: Int, seconds: Int)
    func updatePowerHUD(airJump: Bool, shield: Bool)
    func didLightRoomLamp()
}

final class AdventureScene: SKScene {
    enum Action: Hashable { case left, right, jump, interact, fire }
    weak var hud: AdventureSceneHUD?
    private var game = Adventure()
    private(set) var stage: StoryStage?
    private var activeRooms: [StoryRoom] = []
    private var bankedButtons = 0
    private var bankedActiveTime: Double = 0
    private var lastRunHUD: (buttons: Int, seconds: Int)?
    var stageButtonsCollected: Int { bankedButtons + game.collectedButtonIndices.count }
    var stageActiveTime: Double { bankedActiveTime + game.activePlayTime }
    private var roomIndex = 0
    var roomNumber: Int { roomIndex + 1 }
    var roomCount: Int { max(1, activeRooms.count) }
    var roomObjective: StoryRoomChallenge { game.challenge }
    private var held = Set<Action>()
    private var tapped = Set<Action>()
    private var assistUntil: TimeInterval = 0
    private var assistDirection = 0.0
    private let world = SKNode()
    private var backdropName: String?
    private var backdrop: SKSpriteNode?
    private let button = SKNode()
    private let plank = SKNode()
    private let bridge = SKNode()
    private let shadow = SKNode()
    private var ferryNodes: [SKNode] = []
    private var objectiveNodes: [SKNode] = []
    private var bonusNodes: [SKNode] = []
    private var fire = StoryFireState()
    private var power = StoryPowerState()
    private var fireNodes: [String: SKNode] = [:]
    private var dropNodes: [String: SKNode] = [:]
    private var litLampNodes: [SKNode] = []
    private var rescueShutter: SKNode?
    private var requiredFireTargets: Set<String> = []
    private var lastPowerHUD: (air: Bool, shield: Bool)?
    var hasRequiredLamp: Bool { !requiredFireTargets.isEmpty }
    var isRequiredLampLit: Bool { fire.requiredTargetsResolved(requiredFireTargets) }
    var hasCrates: Bool { !power.crates.isEmpty }
    private var isRescueRoom: Bool { stage?.isFinale == true && roomNumber == roomCount }
    private let teddy = SKSpriteNode(texture: nil, color: .clear, size: .zero)
    private let rex = SKSpriteNode(texture: nil, color: .clear, size: .zero)
    private lazy var rexFrames = ["Rex", "RexRunA", "RexRunB", "RexJump"].map(SKTexture.init(imageNamed:))
    private var lastFrame: TimeInterval?
    private var accumulator = 0.0
    private let step = 1.0 / 60.0
    private var lastPhase: Phase?

    #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
    private var captureReplay: GameCapture.Replay?
    private var captureControls: [[Int]] = []
    private var captureInputIndex = 0
    private var captureRemaining = 0
    private var captureMove = 0.0
    private var capturePowerPickedUp = false
    private var captureDone = false

    func prepareCapture(_ replay: GameCapture.Replay) {
        captureReplay = replay
        configureRoom(index: replay.roomIndex)
    }

    private var isSample: Bool { captureReplay != nil && captureReplay?.roomControls == nil }

    private func loadCapture(index: Int) {
        guard let replay = captureReplay else { return }
        if let rooms = replay.roomControls {
            guard rooms.indices.contains(index) else { GameCapture.mark("missing-room"); return }
            captureControls = rooms[index]
        } else {
            captureControls = replay.controls
        }
        captureInputIndex = 0
        captureRemaining = 0
        captureMove = 0
        capturePowerPickedUp = false
    }

    private func replayInput() -> (move: Double, jump: Bool, interact: Bool, flame: Bool)? {
        guard captureReplay != nil, game.phase != .intro else { return nil }
        guard captureControls.indices.contains(captureInputIndex) else { return (0, false, false, false) }
        let row = captureControls[captureInputIndex]
        guard row.count >= 4, row[0] > 0 else {
            GameCapture.mark("invalid-control")
            return (0, false, false, false)
        }
        if captureRemaining == 0 { captureRemaining = row[0] }
        captureRemaining -= 1
        if captureRemaining == 0 { captureInputIndex += 1 }
        captureMove = Double(row[1])
        return (captureMove, row[2] == 1, row[3] == 1, row.count >= 5 && row[4] == 1)
    }
    #endif

    override func didMove(to view: SKView) {
        if world.parent == nil { addChild(world); buildStage() }
    }

    func configure(stage: StoryStage) {
        self.stage = stage
        activeRooms = stage.rooms
        resetRunTotals()
        configureRoom(index: 0)
    }

    private func configureRoom(index: Int) {
        roomIndex = index
        let room = activeRooms[index]
        game = Adventure(level: room.level, challenge: room.challenge)
        configureProps()
        #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
        loadCapture(index: index)
        #endif
        lastPhase = nil
        lastFrame = nil
        accumulator = 0
        clearActions()
        guard world.parent != nil else { return }
        world.removeAllChildren()
        [button, plank, bridge, shadow].forEach { $0.removeAllChildren() }
        ferryNodes.removeAll()
        objectiveNodes.removeAll()
        bonusNodes.removeAll()
        fireNodes.removeAll()
        dropNodes.removeAll()
        litLampNodes.removeAll()
        rescueShutter = nil
        buildStage()
    }

    private func buildStage() {
        backgroundColor = color(palette.sky)
        loadThemeBackdrop()
        addBackdrop()
        addTerrain()
        addStoryProps()
        addBonusButtons()
        addFireAndPowerProps()
        if isRescueRoom { addRescueBooth() }
        for texture in rexFrames { texture.filteringMode = .linear }
        rex.size = CGSize(width: 88, height: 88)
        // The art is deliberately padded. Move its anchor so its paws meet the terrain.
        rex.anchorPoint = CGPoint(x: 0.5, y: 0.22)
        rex.zPosition = 5
        world.addChild(rex)
        teddy.texture = SKTexture(imageNamed: "Teddy")
        teddy.size = CGSize(width: 88, height: 88)
        teddy.anchorPoint = CGPoint(x: 0.5, y: 0.22)
        teddy.position = worldPoint(game.level.destination)
        teddy.zPosition = 4
        if stage == nil || (stage?.isFinale == true && roomNumber == roomCount) {
            world.addChild(teddy)
        }
        render(time: 0)
    }

    func suspendForMenu(_ paused: Bool) {
        lastFrame = nil
        accumulator = 0
        clearActions()
        isPaused = paused
    }

    func set(_ action: Action, pressed: Bool) {
        guard !isPaused else { return }
        if pressed {
            if held.insert(action).inserted { tapped.insert(action) }
        } else { held.remove(action) }
    }

    func tap(_ action: Action) {
        guard !isPaused else { return }
        if action == .left || action == .right {
            assistDirection = action == .left ? -1 : 1
            assistUntil = (lastFrame ?? 0) + 0.38
        } else {
            tapped.insert(action)
        }
    }

    func begin() { game.start(); clearActions() }
    func restart() {
        game.retry()
        fire.reset()
        power.reset()
        dropNodes.values.forEach { $0.removeFromParent() }
        dropNodes.removeAll()
        litLampNodes.forEach { $0.removeFromParent() }
        litLampNodes.removeAll()
        clearActions()
    }
    func reset() {
        resetRunTotals()
        if !activeRooms.isEmpty {
            configureRoom(index: 0)
        } else {
            game = Adventure(level: game.level)
            game.start()
            clearActions()
        }
    }

    private func resetRunTotals() {
        bankedButtons = 0
        bankedActiveTime = 0
        lastRunHUD = nil
    }

    private func clearActions() {
        held.removeAll()
        tapped.removeAll()
        assistUntil = 0
    }

    override func didChangeSize(_ oldSize: CGSize) { render(time: lastFrame ?? 0) }

    override func update(_ currentTime: TimeInterval) {
        guard !isPaused else { return }
        let elapsed = lastFrame.map { currentTime - $0 } ?? 0
        lastFrame = currentTime
        accumulator += min(max(elapsed, 0), 1.0 / 15.0)
        while accumulator >= step {
            let direction = Double((held.contains(.right) ? 1 : 0) - (held.contains(.left) ? 1 : 0))
            let before = game.position
            let wasGrounded = game.grounded
            let playerMove = direction != 0 ? direction : (currentTime < assistUntil ? assistDirection : 0)
            #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
            let replay = replayInput()
            let move = replay?.move ?? playerMove
            let jumps = replay?.jump ?? tapped.contains(.jump)
            let interacts = replay?.interact ?? tapped.contains(.interact)
            let flames = replay?.flame ?? tapped.contains(.fire)
            #else
            let move = playerMove
            let jumps = tapped.contains(.jump)
            let interacts = tapped.contains(.interact)
            let flames = tapped.contains(.fire)
            #endif
            let active = game.phase != .intro && game.phase != .lost && game.phase != .finished
            if active {
                fire.advance(step)
                power.advance(step)
                if flames { breathe(direction: move != 0 ? move : game.facing) }
            }
            let beforeCount = game.collectedButtonIndices.count
            game.step(step, input: Controls(direction: move, jump: jumps,
                                            interact: interacts, allowExit: isRequiredLampLit,
                                            airJump: power.airJumpRemaining > 0, shield: power.shieldRemaining > 0))
            if game.didAirJump { power.consumeAirJump() }
            if game.didConsumeShield { power.consumeShield() }
            if active && game.phase != .lost {
                if let drop = power.stomp(from: before, to: game.position) { reveal(drop) }
                if let item = power.collect(near: Position(game.position.x, game.position.y + 24)) {
                    dropNodes.removeValue(forKey: item.crateID)?.removeFromParent()
                    #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
                    if item.brokenUsing == .flame { capturePowerPickedUp = true }
                    #endif
                    playCue(.pickup)
                }
            }
            if game.collectedButtonIndices.count > beforeCount { playCue(.pickup) }
            if (wasGrounded || game.didAirJump) && game.position.y > before.y && !game.grounded {
                DispatchQueue.main.async { [weak self] in if self?.isPaused == false { GameAudio.shared.play(.jump) } }
            }
            tapped.removeAll()
            accumulator -= step
            #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
            if let _ = captureReplay, !captureDone {
                if game.phase == .lost {
                    captureDone = true
                    GameCapture.mark("lost:room=\(roomNumber)")
                } else if game.phase == .finished && isSample {
                    captureDone = true
                    if GameCapture.clip == "tutorial" && !capturePowerPickedUp {
                        GameCapture.mark("missing-flame-pickup")
                    } else {
                        GameCapture.mark("room-cleared:room=\(roomNumber);buttons=\(stageButtonsCollected);flame-pickup=\(capturePowerPickedUp)")
                    }
                }
            }
            if isSample && game.phase == .finished {
                render(time: currentTime)
                return
            }
            #endif
            // A room is a free checkpoint, and only the last room unlocks the next stage.
            if game.phase == .finished && roomNumber < roomCount {
                bankedButtons += game.collectedButtonIndices.count
                bankedActiveTime += game.activePlayTime
                let carriedMovement = held.intersection([.left, .right])
                configureRoom(index: roomIndex + 1)
                held = carriedMovement
                return
            }
        }
        render(time: currentTime)
    }

    private func render(time: TimeInterval) {
        guard world.parent != nil, size.height > 0, size.width > 0 else { return }
        layoutThemeBackdrop()
        let scale = min(size.height / 425, size.width / 560)
        let viewWidth = size.width / scale
        let idealHeroScreenX = viewWidth * 0.34
        let leftEdge = max(0, min(CGFloat(game.level.farEdge) + 90 - viewWidth, CGFloat(game.position.x) - idealHeroScreenX))
        let cameraRise = max(0, CGFloat(game.position.y) - 168)
        world.setScale(scale)
        world.position = CGPoint(x: -leftEdge * scale, y: size.height * 0.26 - cameraRise * scale)
        for (ferry, node) in zip(game.level.movingTerrain, ferryNodes) {
            let bounds = ferry.platform(at: game.elapsed)
            node.position = CGPoint(x: CGFloat((bounds.x0 + bounds.x1) / 2), y: CGFloat(bounds.y))
        }
        rex.position = worldPoint(game.position)
        rex.xScale = CGFloat(game.facing)
        let playerRunning = game.phase == .escape || held.contains(.left) != held.contains(.right) || time < assistUntil
        #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
        let running = playerRunning || captureMove != 0
        #else
        let running = playerRunning
        #endif
        let visibleAnimation = game.phase != .lost && game.phase != .finished
        let frame = !game.grounded && visibleAnimation ? 3 : ((running && visibleAnimation) ? 1 + Int(abs(time) * 10) % 2 : 0)
        rex.texture = rexFrames[frame]
        button.isHidden = !roomObjective.isBridgeRepair || (game.phase != .findButton && game.phase != .intro)
        plank.isHidden = !roomObjective.isBridgeRepair || game.phase != .findPlank
        bridge.isHidden = !game.crossingOpen
        shadow.isHidden = game.phase != .escape
        for (index, marker) in objectiveNodes.enumerated() {
            let collected = index < game.completedTargets
            marker.alpha = collected ? 0.32 : (index == game.completedTargets ? 1 : 0.6)
            marker.setScale(collected ? 0.9 : 1)
        }
        for (index, marker) in bonusNodes.enumerated() {
            marker.isHidden = game.collectedButtonIndices.contains(index)
        }
        shadow.position.x = CGFloat(game.collapseX)
        let pursuerFloor = game.level.terrain.filter { $0.x0 <= game.collapseX && $0.x1 >= game.collapseX }
            .map(\.y).min() ?? game.level.spawn.y
        shadow.position.y = CGFloat(pursuerFloor)
        for (id, node) in fireNodes {
            node.isHidden = power.isBroken(id) || (fire.isResolved(id) && id != "signal-lamp")
        }
        if let shutter = rescueShutter { shutter.isHidden = game.crossingOpen }
        let charge = (air: power.airJumpRemaining > 0, shield: power.shieldRemaining > 0)
        if lastPowerHUD?.air != charge.air || lastPowerHUD?.shield != charge.shield {
            lastPowerHUD = charge
            hud?.updatePowerHUD(airJump: charge.air, shield: charge.shield)
        }
        let counters = (buttons: stageButtonsCollected, seconds: Int(stageActiveTime))
        if lastRunHUD?.buttons != counters.buttons || lastRunHUD?.seconds != counters.seconds {
            lastRunHUD = counters
            hud?.updateRunHUD(buttons: counters.buttons, seconds: counters.seconds)
        }
        if lastPhase != game.phase {
            lastPhase = game.phase
            #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
            // Room samples are not full stages. Do not show or persist a
            // manufactured star result just because a sample reached its exit.
            if isSample && game.phase == .finished { return }
            #endif
            hud?.show(phase: game.phase)
        }
    }

    private func worldPoint(_ point: Position) -> CGPoint { CGPoint(x: CGFloat(point.x), y: CGFloat(point.y)) }

    private func color(_ hex: UInt32) -> SKColor {
        SKColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    @discardableResult
    private func box(_ parent: SKNode, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat,
                     radius: CGFloat, fill: UInt32, z: CGFloat = 0) -> SKShapeNode {
        let shape = SKShapeNode(rectOf: CGSize(width: w, height: h), cornerRadius: radius)
        shape.fillColor = color(fill)
        shape.strokeColor = .clear
        shape.position = CGPoint(x: x, y: y)
        shape.zPosition = z
        parent.addChild(shape)
        return shape
    }

    @discardableResult
    private func disk(_ parent: SKNode, x: CGFloat, y: CGFloat, radius: CGFloat,
                      fill: UInt32, z: CGFloat = 0) -> SKShapeNode {
        let shape = SKShapeNode(circleOfRadius: radius)
        shape.fillColor = color(fill)
        shape.strokeColor = .clear
        shape.position = CGPoint(x: x, y: y)
        shape.zPosition = z
        parent.addChild(shape)
        return shape
    }

    private var palette: (sky: UInt32, horizon: UInt32, ground: UInt32, ledge: UInt32, trim: UInt32) {
        switch stage?.id.world {
        case .pillowForest: return (0x252847, 0x414065, 0x5A536D, 0x79709A, 0xD8ADC3)
        case .nightStation: return (0x17282D, 0x28434C, 0x655047, 0x846144, 0xE2B86B)
        default: return (0x182D47, 0x213E5D, 0x614451, 0x996044, 0xE9AA6D)
        }
    }

    private func loadThemeBackdrop() {
        let name: String
        switch stage?.id.world {
        case .pillowForest: name = "PillowForestBackdrop"
        case .nightStation: name = "NightStationBackdrop"
        default: name = "ToyRoomBackdrop"
        }
        guard name != backdropName else { return }
        backdrop?.removeFromParent()
        backdrop = nil
        backdropName = name
        let texture = SKTexture(imageNamed: name)
        let pixels = texture.size()
        // The optional background packs are landscape 16:9. The square
        // SpriteKit missing image intentionally falls through to the original scenery.
        guard pixels.height > 0, pixels.width / pixels.height >= 1.6,
              pixels.width / pixels.height <= 1.95 else { return }
        texture.filteringMode = .linear
        let node = SKSpriteNode(texture: texture)
        node.zPosition = -24
        node.color = color(0x10192D)
        node.colorBlendFactor = 0.39
        addChild(node)
        backdrop = node
        layoutThemeBackdrop()
    }

    private func layoutThemeBackdrop() {
        guard let node = backdrop, let texture = node.texture else { return }
        let pixels = texture.size()
        guard size.width > 0, size.height > 0, pixels.width > 0, pixels.height > 0 else { return }
        let cover = max(size.width / pixels.width, size.height / pixels.height)
        node.size = CGSize(width: pixels.width * cover, height: pixels.height * cover)
        node.position = CGPoint(x: size.width / 2, y: size.height / 2)
    }

    private func addBackdrop() {
        let length = CGFloat(game.level.farEdge) + 120
        if backdrop != nil {
            // Keep the lower playfield solid and gap silhouettes unmistakable.
            box(world, x: length / 2, y: -72, w: length, h: 202, radius: 0, fill: 0x121E31, z: -6)
            return
        }
        box(world, x: length / 2, y: 165, w: length, h: 385, radius: 0, fill: palette.horizon, z: -9)
        let count = Int(length / 106)
        for i in 0..<count {
            let x = CGFloat(i * 106 + 24)
            let y = CGFloat(165 + (i * 71) % 250)
            disk(world, x: x, y: y, radius: CGFloat(1 + i % 3), fill: i % 4 == 0 ? 0xF8DB9D : 0x91AFCE, z: -8)
        }
        disk(world, x: min(length * 0.22, 670), y: 264, radius: 33, fill: 0xEAD9AF, z: -9)
        for i in 0..<Int(length / 300 + 1) {
            let fill: UInt32 = stage?.id.world == .pillowForest
                ? (i % 2 == 0 ? 0x595779 : 0x4C486E)
                : (stage?.id.world == .nightStation ? 0x35535D : (i % 2 == 0 ? 0x344D6E : 0x2B4566))
            box(world, x: CGFloat(i * 300 + 100), y: 83, w: 220, h: CGFloat(90 + (i * 29) % 92), radius: 42, fill: fill, z: -7)
        }
        box(world, x: length / 2, y: -72, w: length, h: 202, radius: 0, fill: 0x121E31, z: -6)
    }

    private func addTerrain() {
        for terrain in game.level.terrain {
            let x0 = CGFloat(terrain.x0), x1 = CGFloat(terrain.x1), y = CGFloat(terrain.y)
            let width = x1 - x0
            box(world, x: (x0 + x1) / 2, y: y - 23, w: width, h: 46, radius: 7,
                fill: terrain.y > 30 ? palette.ledge : palette.ground, z: 0)
            box(world, x: (x0 + x1) / 2, y: y - 4, w: width, h: 8, radius: 4, fill: palette.trim, z: 1)
            if terrain.y == 30 {
                let ties = Int(width / 27)
                for i in 0..<ties {
                    box(world, x: x0 + 14 + CGFloat(i * 27), y: y + 4, w: 5, h: 12, radius: 1, fill: 0xB88365, z: -1)
                }
            }
        }

        for ferry in game.level.movingTerrain {
            let node = SKNode()
            let width = CGFloat(ferry.center.x1 - ferry.center.x0)
            box(node, x: 0, y: -9, w: width, h: 18, radius: 8, fill: palette.ledge, z: 1)
            box(node, x: 0, y: -3, w: width, h: 6, radius: 3, fill: 0xA9D0C4, z: 2)
            world.addChild(node)
            ferryNodes.append(node)
        }
        world.addChild(bridge)
        world.addChild(shadow)
        // A visible original winding engine replaces the old anonymous collapse bar.
        box(shadow, x: -28, y: 25, w: 69, h: 32, radius: 9, fill: 0x9F5247)
        box(shadow, x: -48, y: 48, w: 32, h: 28, radius: 5, fill: 0xBD7454)
        box(shadow, x: -7, y: 44, w: 12, h: 21, radius: 3, fill: 0x5D4655)
        for wheel in [-49.0, -13.0] {
            disk(shadow, x: wheel, y: 10, radius: 13, fill: 0x222638)
            disk(shadow, x: wheel, y: 10, radius: 5, fill: 0xF1B85E)
        }
        disk(shadow, x: 5, y: 29, radius: 10, fill: 0xFEBC60)
        disk(shadow, x: 6, y: 29, radius: 4, fill: 0xFFF1B4)
        shadow.zPosition = 2
        let span = CGFloat(game.level.bridge.x1 - game.level.bridge.x0)
        let pieceCount = max(Int((span / 15).rounded(.up)), 0)
        let pieceWidth = span / CGFloat(max(pieceCount, 1))
        for ix in 0..<pieceCount {
            let x = CGFloat(game.level.bridge.x0) + (CGFloat(ix) + 0.5) * pieceWidth
            let odd: UInt32 = stage?.objective == .crossCanopy ? 0x816F9A : 0xD89355
            let even: UInt32 = stage?.objective == .crossCanopy ? 0xCEACCE : 0xECB763
            box(bridge, x: x, y: CGFloat(game.level.bridge.y) - 8, w: pieceWidth - 1,
                h: 16, radius: 2, fill: ix % 2 == 0 ? even : odd, z: 1)
        }
        bridge.isHidden = true
    }

    private func configureProps() {
        requiredFireTargets = []
        let start = game.level.spawn
        let support = game.level.terrain
            .filter { abs($0.y - start.y) < 3 && $0.x0 <= start.x && $0.x1 > start.x + 78 }
            .max { $0.x1 < $1.x1 }
        var crates: [StorySupplyCrate] = []
        var targets: [StoryFireTarget] = []
        if let support {
            if case .switches = roomObjective, (roomIndex + (stage?.id.number ?? 0)).isMultiple(of: 3), !isRescueRoom {
                let x = min(start.x + 94, support.x1 - 22)
                targets.append(.init(id: "signal-lamp", kind: .lamp, center: Position(x, support.y + 25)))
                requiredFireTargets.insert("signal-lamp")
            } else {
                let x = min(start.x + 96, support.x1 - 23)
                let reward: StoryPowerReward = roomObjective.isBridgeRepair ? .shield : .airJump
                let supply = StorySupplyCrate(id: "supply", center: Position(x, support.y + 18), reward: reward)
                crates.append(supply)
                targets.append(.init(id: supply.id, kind: .supplyCrate, center: supply.center, radius: 23))
            }
        }
        // A later pickup preserves usefulness after a long platform section.
        if roomObjective.isBridgeRepair {
            let repair = game.level.repair
            if game.level.terrain.contains(where: { abs($0.y - repair.y) < 1 && $0.x0 + 16 <= repair.x - 62 && $0.x1 - 16 >= repair.x - 62 }),
               !crates.contains(where: { abs($0.center.x - (repair.x - 62)) < 58 }) {
                let supply = StorySupplyCrate(id: "chase-supply", center: Position(repair.x - 62, repair.y + 18), reward: .shield)
                crates.append(supply)
                targets.append(.init(id: supply.id, kind: .supplyCrate, center: supply.center, radius: 23))
            }
        }
        fire = StoryFireState(targets: targets)
        power = StoryPowerState(crates: crates)
        lastPowerHUD = nil
    }

    private func addFireAndPowerProps() {
        for target in fire.targets {
            let prop = SKNode()
            prop.position = worldPoint(target.center)
            prop.zPosition = 4
            if target.kind == .lamp {
                box(prop, x: 0, y: -15, w: 11, h: 28, radius: 4, fill: 0x815B62)
                box(prop, x: 0, y: 1, w: 34, h: 22, radius: 5, fill: 0xCDD7EA)
                disk(prop, x: 0, y: 1, radius: 8, fill: 0x64708B)
            } else {
                box(prop, x: 0, y: 0, w: 38, h: 36, radius: 4, fill: 0xB57849)
                box(prop, x: 0, y: 0, w: 36, h: 6, radius: 2, fill: 0xF3CC8E).zRotation = .pi / 4
                box(prop, x: 0, y: 0, w: 36, h: 6, radius: 2, fill: 0xE9B673).zRotation = -.pi / 4
                disk(prop, x: 0, y: 0, radius: 4, fill: 0xFEDE83)
            }
            fireNodes[target.id] = prop
            world.addChild(prop)
        }
    }

    private func breathe(direction: Double) {
        let facing: StoryFireFacing = direction < 0 ? .left : .right
        let origin = Position(game.position.x + 19 * facing.rawValue, game.position.y + 24)
        guard let burst = fire.breathe(from: origin, facing: facing, occludedAt: fireOcclusion(from: origin, facing: facing),
                                      excluding: power.brokenCrateIDs) else { return }
        let flame = SKNode()
        flame.position = worldPoint(burst.origin)
        flame.zPosition = 7
        let rawDistance = abs(burst.end.x - burst.origin.x)
        let length = CGFloat(max(5, rawDistance))
        let colorSign = CGFloat(facing.rawValue)
        box(flame, x: length / 2 * colorSign, y: 0, w: length, h: 12, radius: 6, fill: 0xFF6F46)
        box(flame, x: length / 2 * colorSign, y: 0, w: max(3, length * 0.9), h: 5, radius: 2, fill: 0xFFE398)
        world.addChild(flame)
        flame.run(.sequence([.fadeOut(withDuration: 0.18), .removeFromParent()]))
        playCue(.fire)
        if let hit = burst.resolvedTargetID {
            if hit == "signal-lamp", let lamp = fireNodes[hit] {
                litLampNodes.append(disk(lamp, x: 0, y: 2, radius: 13, fill: 0xFFBB53, z: 2))
                hud?.didLightRoomLamp()
            } else if let drop = power.breakCrate(hit, using: .flame) {
                reveal(drop)
            }
        }
    }

    private func playCue(_ cue: GameAudio.Cue) {
        DispatchQueue.main.async { [weak self] in
            if self?.isPaused == false { GameAudio.shared.play(cue) }
        }
    }

    private func fireOcclusion(from origin: Position, facing: StoryFireFacing) -> Double? {
        var surfaces = game.level.terrain + game.level.movingTerrain.map { $0.platform(at: game.elapsed) }
        if game.crossingOpen { surfaces.append(game.level.bridge) }
        return surfaces.compactMap { platform -> Double? in
            guard abs(platform.y - origin.y) < 7 else { return nil }
            let edge = facing == .right ? platform.x0 : platform.x1
            let distance = (edge - origin.x) * facing.rawValue
            return distance >= 0 ? distance : nil
        }.min()
    }

    private func reveal(_ drop: StoryPowerDrop) {
        guard dropNodes[drop.crateID] == nil else { return }
        let marker = SKNode()
        marker.position = worldPoint(drop.position)
        marker.zPosition = 6
        disk(marker, x: 0, y: 0, radius: 13, fill: drop.reward == .shield ? 0x85C9FD : 0xB6E487)
        let glyph = SKLabelNode(text: drop.reward == .shield ? "◈" : "↑")
        glyph.fontSize = 14
        glyph.fontColor = color(0x182C48)
        glyph.verticalAlignmentMode = .center
        marker.addChild(glyph)
        dropNodes[drop.crateID] = marker
        world.addChild(marker)
    }

    private func addRescueBooth() {
        let origin = game.level.destination
        let booth = SKNode()
        booth.position = worldPoint(origin)
        box(booth, x: 4, y: 60, w: 108, h: 118, radius: 9, fill: 0x674D62, z: -1)
        box(booth, x: 4, y: 46, w: 78, h: 90, radius: 5, fill: 0x282443, z: 0)
        box(booth, x: 4, y: 116, w: 119, h: 16, radius: 6, fill: 0xDF9A68, z: 2)
        let shutter = SKNode()
        shutter.zPosition = 6
        for x in stride(from: -35.0, through: 42.0, by: 13) {
            box(shutter, x: x, y: 42, w: 5, h: 84, radius: 2, fill: 0xE8B982)
        }
        box(shutter, x: 4, y: 48, w: 82, h: 7, radius: 3, fill: 0xC28B63)
        booth.addChild(shutter)
        rescueShutter = shutter
        world.addChild(booth)
    }

    private func addBonusButtons() {
        bonusNodes = game.bonusButtons.map { position in
            let marker = SKNode()
            marker.position = worldPoint(position)
            marker.position.y += 16
            marker.zPosition = 4
            let rim = SKShapeNode(circleOfRadius: 12)
            rim.fillColor = color(0xFEBF47)
            rim.strokeColor = color(0xFFF0AF)
            rim.lineWidth = 2
            marker.addChild(rim)
            for x in [CGFloat(-3), CGFloat(3)] {
                for y in [CGFloat(-3), CGFloat(3)] { disk(marker, x: x, y: y, radius: 1.45, fill: 0x8F521F) }
            }
            world.addChild(marker)
            return marker
        }
    }

    private func addStoryProps() {
        let start = SKNode()
        start.position = CGPoint(x: 113, y: 31)
        start.zPosition = -2
        world.addChild(start)
        box(start, x: 0, y: 13, w: 86, h: 15, radius: 7, fill: 0xB35E56)
        box(start, x: -11, y: 27, w: 49, h: 21, radius: 10, fill: 0xC67361)
        box(start, x: 18, y: 43, w: 40, h: 45, radius: 5, fill: 0xDB8867)
        box(start, x: 18, y: 45, w: 18, h: 16, radius: 4, fill: 0xFFD88D)
        disk(start, x: 23, y: 7, radius: 10, fill: 0x27354C)
        disk(start, x: -26, y: 7, radius: 10, fill: 0x27354C)

        let portalX = CGFloat(game.level.destination.x) + 60
        let portalY = CGFloat(game.level.destination.y) - 30
        box(world, x: portalX, y: portalY + 82, w: 200, h: 150, radius: 74, fill: 0x455578, z: -4)
        box(world, x: portalX, y: portalY + 62, w: 140, h: 123, radius: 62, fill: 0x151F36, z: -3)
        disk(world, x: portalX + 40, y: portalY + 103, radius: 12, fill: 0xFECE7D, z: -2)
        disk(world, x: portalX + 40, y: portalY + 103, radius: 5, fill: 0xFDF0B3, z: -1)
        if let stage = stage, stage.isWorldFinale, roomNumber == roomCount {
            addChapterEnding(for: stage.id.world, x: portalX, y: portalY)
        }
        if roomObjective.isBridgeRepair && stage?.objective == .switchTracks {
            let x = CGFloat(game.level.repair.x)
            box(world, x: x, y: 51, w: 12, h: 42, radius: 4, fill: 0xBB7D54, z: 2)
            box(world, x: x, y: 73, w: 26, h: 11, radius: 5, fill: 0xFED780, z: 3)
        }

        let buttonPosition = worldPoint(game.level.button)
        button.position = CGPoint(x: buttonPosition.x, y: buttonPosition.y + 18)
        button.zPosition = 3
        disk(button, x: 0, y: 0, radius: 14, fill: 0xFACA77)
        for x in [CGFloat(-4), CGFloat(4)] {
            for y in [CGFloat(-4), CGFloat(4)] { disk(button, x: x, y: y, radius: 1.8, fill: 0x986749) }
        }
        world.addChild(button)

        let plankPosition = worldPoint(game.level.plank)
        plank.position = CGPoint(x: plankPosition.x, y: plankPosition.y + 16)
        plank.zPosition = 3
        box(plank, x: 0, y: 0, w: 43, h: 15, radius: 5, fill: 0xF2BC69).zRotation = .pi / 12
        disk(plank, x: -15, y: -3, radius: 2, fill: 0x90634A)
        disk(plank, x: 15, y: 3, radius: 2, fill: 0x90634A)
        world.addChild(plank)
        addRoomTargets()
    }

    /// Visual chapter marker in the final room, readable without relying on speech or color alone.
    private func addChapterEnding(for theme: StoryWorld, x: CGFloat, y: CGFloat) {
        switch theme {
        case .toyRoom:
            // Teddy's ribbon decorates the door to the next world.
            box(world, x: x - 48, y: y + 132, w: 22, h: 13, radius: 4, fill: 0xF1B4AF, z: -1).zRotation = .pi / 4
            box(world, x: x - 31, y: y + 132, w: 22, h: 13, radius: 4, fill: 0xF1B4AF, z: -1).zRotation = -.pi / 4
            disk(world, x: x - 40, y: y + 132, radius: 5, fill: 0xDA907F, z: -1)
        case .pillowForest:
            // A row of cushioned clouds outlines the station lights ahead.
            for i in 0..<5 {
                let cx = x - 88 + CGFloat(i * 43)
                let cy = y + 127 + CGFloat((i % 2) * 18)
                box(world, x: cx, y: cy, w: 49, h: 28, radius: 12, fill: 0x9F93B2, z: -3)
                disk(world, x: cx, y: cy - 18, radius: 3, fill: 0xFEE3A0, z: -1)
            }
        case .nightStation:
            // Platform welcome lights line the final approach to Teddy.
            for i in 0..<6 {
                let lx = x - 210 + CGFloat(i * 49)
                box(world, x: lx, y: y + 55, w: 5, h: 54, radius: 2, fill: 0x8F8372, z: -2)
                disk(world, x: lx, y: y + 83, radius: 7, fill: 0xF8CF76, z: -1)
            }
        }
    }

    private func addRoomTargets() {
        for point in game.targets {
            let marker = SKNode()
            marker.position = worldPoint(point)
            marker.zPosition = 4
            switch roomObjective {
            case .switches:
                // A high-contrast handle with distinct silhouette, not color alone.
                box(marker, x: 0, y: 21, w: 12, h: 42, radius: 5, fill: 0xA191B5)
                box(marker, x: 2, y: 37, w: 32, h: 12, radius: 6, fill: 0xF6D074).zRotation = .pi / 7
                disk(marker, x: 0, y: 16, radius: 5, fill: 0x6C526E)
            default:
                box(marker, x: 0, y: 22, w: 19, h: 19, radius: 3, fill: 0xF8CD66).zRotation = .pi / 4
                disk(marker, x: 0, y: 22, radius: 4, fill: 0x653A62)
            }
            world.addChild(marker)
            objectiveNodes.append(marker)
        }
    }
}
