import SpriteKit
import RexGameCore

protocol AdventureSceneHUD: AnyObject {
    func show(phase: Phase)
}

final class AdventureScene: SKScene {
    enum Action: Hashable { case left, right, jump, interact }
    weak var hud: AdventureSceneHUD?
    private var game = Adventure()
    private(set) var stage: StoryStage?
    private var activeRooms: [StoryRoom] = []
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
    private let teddy = SKSpriteNode(texture: nil, color: .clear, size: .zero)
    private let rex = SKSpriteNode(texture: nil, color: .clear, size: .zero)
    private lazy var rexFrames = ["Rex", "RexRunA", "RexRunB", "RexJump"].map(SKTexture.init(imageNamed:))
    private var lastFrame: TimeInterval?
    private var accumulator = 0.0
    private let step = 1.0 / 60.0
    private var lastPhase: Phase?

    #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
    private enum CaptureInput {
        case drive(Double)
        case jump(Double)
        case wait(Int)
        case waitForFerry
        case interact
    }
    private var captureInputs: [CaptureInput] = []
    private var captureIndex = 0
    private var captureFrames = 0
    private var captureDirection = 0.0

    func prepareCapture(room: Int) {
        guard activeRooms.indices.contains(room) else { return }
        configureRoom(index: room)
        let level = game.level
        switch game.challenge {
        case .bridgeRepair:
            // Same first-room walkthrough as AdventureTests.
            captureInputs = [.drive(245), .jump(1), .drive(354), .wait(50), .jump(1), .drive(526),
                             .wait(50), .drive(822), .wait(45), .interact,
                             .drive(1388), .jump(1), .drive(1763), .jump(1), .drive(2300)]
        case .ferry:
            // Same boarding and disembarking positions as StoryRoomsTests.
            let ferry = level.movingTerrain[0]
            captureInputs = [.drive(level.terrain[0].x1 - 31), .jump(1),
                             .drive((ferry.center.x0 + ferry.center.x1) / 2), .waitForFerry, .jump(1),
                             .drive(level.terrain[1].x0 + 73), .drive(level.destination.x)]
        case .switches(let targets):
            captureInputs = targets.flatMap { [.drive($0.x), .interact, .wait(32)] }
            captureInputs.append(.drive(level.destination.x))
        case .clues:
            break
        }
    }

    private func captureStep() -> Controls? {
        guard !captureInputs.isEmpty, game.phase != .intro else { return nil }
        while captureIndex < captureInputs.count {
            switch captureInputs[captureIndex] {
            case .drive(let goal):
                if captureFrames == 0 { captureDirection = game.position.x < goal ? 1 : -1 }
                if (game.position.x - goal) * captureDirection < 0 {
                    captureFrames += 1
                    return Controls(direction: captureDirection)
                }
            case .jump(let direction):
                captureIndex += 1
                return Controls(direction: direction, jump: true)
            case .wait(let n):
                if captureFrames < n {
                    captureFrames += 1
                    return Controls()
                }
            case .waitForFerry:
                if !game.rodeMovingSupport && captureFrames < 70 {
                    captureFrames += 1
                    return Controls()
                }
            case .interact:
                captureIndex += 1
                return Controls(interact: true)
            }
            captureIndex += 1
            captureFrames = 0
            captureDirection = 0
        }
        return Controls()
    }
    #endif


    override func didMove(to view: SKView) {
        if world.parent == nil { addChild(world); buildStage() }
    }

    func configure(stage: StoryStage) {
        self.stage = stage
        activeRooms = stage.rooms
        configureRoom(index: 0)
    }

    private func configureRoom(index: Int) {
        roomIndex = index
        let room = activeRooms[index]
        game = Adventure(level: room.level, challenge: room.challenge)
        lastPhase = nil
        lastFrame = nil
        accumulator = 0
        clearActions()
        guard world.parent != nil else { return }
        world.removeAllChildren()
        [button, plank, bridge, shadow].forEach { $0.removeAllChildren() }
        ferryNodes.removeAll()
        objectiveNodes.removeAll()
        buildStage()
    }

    private func buildStage() {
        backgroundColor = color(palette.sky)
        loadThemeBackdrop()
        addBackdrop()
        addTerrain()
        addStoryProps()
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
    func restart() { game.retry(); clearActions() }
    func reset() {
        if !activeRooms.isEmpty {
            configureRoom(index: 0)
        } else {
            game = Adventure(level: game.level)
            game.start()
            clearActions()
        }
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
            let formerY = game.position.y
            let wasGrounded = game.grounded
            let playerInput = Controls(direction: direction != 0 ? direction : (currentTime < assistUntil ? assistDirection : 0),
                                       jump: tapped.contains(.jump), interact: tapped.contains(.interact))
            #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
            let input = captureStep() ?? playerInput
            #else
            let input = playerInput
            #endif
            game.step(step, input: input)
            if wasGrounded && game.position.y > formerY && !game.grounded {
                DispatchQueue.main.async { [weak self] in if self?.isPaused == false { GameAudio.shared.play(.jump) } }
            }
            tapped.removeAll()
            accumulator -= step
            // A room is a free checkpoint, and only the last room unlocks the next stage.
            if game.phase == .finished && roomNumber < roomCount {
                configureRoom(index: roomIndex + 1)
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
        var running = game.phase == .escape || held.contains(.left) != held.contains(.right) || time < assistUntil
        #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
        running = running || captureDirection != 0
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
        shadow.position.x = CGFloat(game.collapseX)
        if lastPhase != game.phase {
            lastPhase = game.phase
            hud?.show(phase: game.phase)
            #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
            if !captureInputs.isEmpty && game.phase == .finished { GameCapture.mark("finished") }
            if !captureInputs.isEmpty && game.phase == .lost { GameCapture.mark("lost") }
            #endif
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

    private func disk(_ parent: SKNode, x: CGFloat, y: CGFloat, radius: CGFloat,
                      fill: UInt32, z: CGFloat = 0) {
        let shape = SKShapeNode(circleOfRadius: radius)
        shape.fillColor = color(fill)
        shape.strokeColor = .clear
        shape.position = CGPoint(x: x, y: y)
        shape.zPosition = z
        parent.addChild(shape)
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
        box(shadow, x: -35, y: -20, w: 90, h: 112, radius: 12, fill: 0x4B3042)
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
