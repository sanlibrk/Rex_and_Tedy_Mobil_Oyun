import SpriteKit
import RexGameCore

protocol AdventureSceneHUD: AnyObject {
    func show(phase: Phase)
}

final class AdventureScene: SKScene {
    enum Action: Hashable { case left, right, jump, interact }
    weak var hud: AdventureSceneHUD?
    private var game = Adventure()
    private var held = Set<Action>()
    private var tapped = Set<Action>()
    private var assistUntil: TimeInterval = 0
    private var assistDirection = 0.0
    private let world = SKNode()
    private let button = SKNode()
    private let plank = SKNode()
    private let bridge = SKNode()
    private let shadow = SKNode()
    private let teddy = SKSpriteNode(texture: nil, color: .clear, size: .zero)
    private let rex = SKSpriteNode(texture: nil, color: .clear, size: .zero)
    private lazy var rexFrames = ["Rex", "RexRunA", "RexRunB", "RexJump"].map(SKTexture.init(imageNamed:))
    private var lastFrame: TimeInterval?
    private var accumulator = 0.0
    private let step = 1.0 / 60.0
    private var lastPhase: Phase?

    override func didMove(to view: SKView) {
        guard world.parent == nil else { return }
        backgroundColor = color(0x182D47)
        addChild(world)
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
        world.addChild(teddy)
        render(time: 0)
    }

    func set(_ action: Action, pressed: Bool) {
        if pressed {
            if held.insert(action).inserted { tapped.insert(action) }
        } else { held.remove(action) }
    }

    func tap(_ action: Action) {
        if action == .left || action == .right {
            assistDirection = action == .left ? -1 : 1
            assistUntil = (lastFrame ?? 0) + 0.38
        } else {
            tapped.insert(action)
        }
    }

    func begin() { game.start(); clearActions() }
    func restart() { game.retry(); clearActions() }
    func reset() { game = Adventure(); game.start(); clearActions() }

    private func clearActions() {
        held.removeAll()
        tapped.removeAll()
        assistUntil = 0
    }

    override func didChangeSize(_ oldSize: CGSize) { render(time: lastFrame ?? 0) }

    override func update(_ currentTime: TimeInterval) {
        let elapsed = lastFrame.map { currentTime - $0 } ?? 0
        lastFrame = currentTime
        accumulator += min(max(elapsed, 0), 1.0 / 15.0)
        while accumulator >= step {
            let direction = Double((held.contains(.right) ? 1 : 0) - (held.contains(.left) ? 1 : 0))
            game.step(step, input: Controls(direction: direction != 0 ? direction : (currentTime < assistUntil ? assistDirection : 0),
                                            jump: tapped.contains(.jump), interact: tapped.contains(.interact)))
            tapped.removeAll()
            accumulator -= step
        }
        render(time: currentTime)
    }

    private func render(time: TimeInterval) {
        guard world.parent != nil, size.height > 0, size.width > 0 else { return }
        let scale = min(size.height / 425, size.width / 560)
        let viewWidth = size.width / scale
        let idealHeroScreenX = viewWidth * 0.34
        let leftEdge = max(0, min(2530 - viewWidth, CGFloat(game.position.x) - idealHeroScreenX))
        world.setScale(scale)
        world.position = CGPoint(x: -leftEdge * scale, y: size.height * 0.26)
        rex.position = worldPoint(game.position)
        rex.xScale = CGFloat(game.facing)
        let running = game.phase == .escape || held.contains(.left) != held.contains(.right) || time < assistUntil
        let visibleAnimation = game.phase != .lost && game.phase != .finished
        let frame = !game.grounded && visibleAnimation ? 3 : ((running && visibleAnimation) ? 1 + Int(abs(time) * 10) % 2 : 0)
        rex.texture = rexFrames[frame]
        button.isHidden = game.phase != .findButton && game.phase != .intro
        plank.isHidden = game.phase != .findPlank
        bridge.isHidden = game.phase != .escape && game.phase != .finished
        shadow.isHidden = game.phase != .escape
        shadow.position.x = CGFloat(game.collapseX)
        if lastPhase != game.phase {
            lastPhase = game.phase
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

    private func disk(_ parent: SKNode, x: CGFloat, y: CGFloat, radius: CGFloat,
                      fill: UInt32, z: CGFloat = 0) {
        let shape = SKShapeNode(circleOfRadius: radius)
        shape.fillColor = color(fill)
        shape.strokeColor = .clear
        shape.position = CGPoint(x: x, y: y)
        shape.zPosition = z
        parent.addChild(shape)
    }

    private func addBackdrop() {
        box(world, x: 1250, y: 85, w: 2520, h: 220, radius: 0, fill: 0x213E5D, z: -9)
        for i in 0..<33 {
            let x = CGFloat(i * 83 + 24)
            let y = CGFloat(160 + (i * 71) % 162)
            disk(world, x: x, y: y, radius: CGFloat(1 + i % 3), fill: i % 4 == 0 ? 0xF8DB9D : 0x91AFCE, z: -8)
        }
        disk(world, x: 478, y: 264, radius: 33, fill: 0xEAD9AF, z: -9)
        for i in 0..<9 {
            box(world, x: CGFloat(i * 300 + 100), y: 83, w: 220, h: CGFloat(90 + (i * 29) % 92), radius: 42, fill: i % 2 == 0 ? 0x344D6E : 0x2B4566, z: -7)
        }
        box(world, x: 1250, y: -72, w: 2520, h: 202, radius: 0, fill: 0x121E31, z: -6)
    }

    private func addTerrain() {
        for terrain in game.level.terrain {
            let x0 = CGFloat(terrain.x0), x1 = CGFloat(terrain.x1), y = CGFloat(terrain.y)
            let width = x1 - x0
            box(world, x: (x0 + x1) / 2, y: y - 23, w: width, h: 46, radius: 7,
                fill: terrain.y > 30 ? 0x996044 : 0x614451, z: 0)
            box(world, x: (x0 + x1) / 2, y: y - 4, w: width, h: 8, radius: 4, fill: 0xE9AA6D, z: 1)
            if terrain.y == 30 {
                let ties = Int(width / 27)
                for i in 0..<ties {
                    box(world, x: x0 + 14 + CGFloat(i * 27), y: y + 4, w: 5, h: 12, radius: 1, fill: 0xB88365, z: -1)
                }
            }
        }

        world.addChild(bridge)
        world.addChild(shadow)
        box(shadow, x: -35, y: -20, w: 90, h: 112, radius: 12, fill: 0x4B3042)
        shadow.zPosition = 2
        for ix in 0..<8 {
            let x = CGFloat(game.level.bridge.x0) + 7.5 + CGFloat(ix * 15)
            box(bridge, x: x, y: 22, w: 14, h: 16, radius: 2, fill: ix % 2 == 0 ? 0xECB763 : 0xD89355, z: 1)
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

        box(world, x: 2360, y: 82, w: 200, h: 150, radius: 74, fill: 0x455578, z: -4)
        box(world, x: 2360, y: 62, w: 140, h: 123, radius: 62, fill: 0x151F36, z: -3)
        disk(world, x: 2400, y: 103, radius: 12, fill: 0xFECE7D, z: -2)
        disk(world, x: 2400, y: 103, radius: 5, fill: 0xFDF0B3, z: -1)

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
    }
}
