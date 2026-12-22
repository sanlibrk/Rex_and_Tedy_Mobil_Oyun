import SpriteKit
import RexGameCore

final class EndlessScene: SKScene {
    var onChange: ((EndlessPhase, Int) -> Void)?
    private var run: EndlessRun
    private let terrain = SKNode()
    private let runner = SKSpriteNode(texture: nil, color: .clear, size: .zero)
    private var textures: [SKTexture] = []
    private var segments: [Int: SKNode] = [:]
    private var bonuses: [Int: SKShapeNode] = [:]
    private var lastTime: TimeInterval?
    private var lastPhase = EndlessPhase.ready
    private var lastScore = -1
    private var lastSegment = -1
    private var lastVisibleCount = 0
    private var accumulator = 0.0
    private var jumpQueued = false
    private var skillQueued = false
    private var hazards: [Int: SKNode] = [:]
    var onSkillAvailability: ((Bool) -> Void)?
    private var lastSkillAvailability: Bool?

    init(character: RunCharacter, seed: UInt64) {
        run = EndlessRun(character: character, seed: seed)
        super.init(size: CGSize(width: 960, height: 440))
    }

    required init?(coder: NSCoder) { return nil }

    override func didMove(to view: SKView) {
        guard terrain.parent == nil else { return }
        backgroundColor = shade(0x182D47)
        addChild(terrain)
        let prefix = run.character == .rex ? "Rex" : "Teddy"
        textures = [prefix, prefix + "RunA", prefix + "RunB", prefix + "Jump"].map(SKTexture.init(imageNamed:))
        for texture in textures { texture.filteringMode = .linear }
        runner.anchorPoint = CGPoint(x: 0.50, y: 0.22)
        runner.size = CGSize(width: 88, height: 88)
        runner.zPosition = 5
        addChild(runner)
        display(time: 0)
    }

    func start() {
        run.start()
        publish()
    }

    func retry() {
        guard run.phase == .finished else { return }
        restartCurrentRun()
    }

    func restartCurrentRun() {
        run = EndlessRun(character: run.character, seed: run.course.seed)
        run.start()
        jumpQueued = false
        skillQueued = false
        accumulator = 0
        for node in segments.values { node.removeFromParent() }
        segments.removeAll()
        bonuses.removeAll()
        hazards.removeAll()
        lastSegment = -1
        publish()
    }

    func suspendForMenu(_ paused: Bool) {
        lastTime = nil
        accumulator = 0
        jumpQueued = false
        skillQueued = false
        isPaused = paused
    }

    func jump() {
        guard !isPaused, run.phase == .running else { return }
        jumpQueued = true
    }

    func skill() {
        guard !isPaused, run.phase == .running else { return }
        skillQueued = true
    }

    override func update(_ currentTime: TimeInterval) {
        guard !isPaused else { return }
        let elapsed = lastTime.map { currentTime - $0 } ?? 0
        lastTime = currentTime
        accumulator += min(max(elapsed, 0), 1.0 / 15.0)
        let step = 1.0 / 60.0
        while accumulator >= step {
            let formerY = run.position.y
            let wasGrounded = run.grounded
            let wasSkill = run.skillActive
            let oldPickups = run.pickups
            run.tick(step, jump: jumpQueued, skill: skillQueued)
            skillQueued = false
            if !wasSkill && run.skillActive {
                DispatchQueue.main.async { [weak self] in if self?.isPaused == false { GameAudio.shared.play(.fire) } }
            }
            if run.pickups > oldPickups {
                DispatchQueue.main.async { [weak self] in if self?.isPaused == false { GameAudio.shared.play(.pickup) } }
            }
            if wasGrounded && run.position.y > formerY && !run.grounded {
                DispatchQueue.main.async { [weak self] in if self?.isPaused == false { GameAudio.shared.play(.jump) } }
            }
            jumpQueued = false
            accumulator -= step
        }
        display(time: currentTime)
        publish()
    }

    override func didChangeSize(_ oldSize: CGSize) { display(time: lastTime ?? 0) }

    private func display(time: TimeInterval) {
        guard terrain.parent != nil, size.width > 0, size.height > 0 else { return }
        let scale = min(size.height / 425, size.width / 560)
        let x = CGFloat(run.position.x)
        let floor = size.height * 0.26
        let offset = max(0, x - size.width / scale * 0.30)
        terrain.position = CGPoint(x: -offset * scale, y: floor)
        terrain.setScale(scale)
        runner.xScale = scale
        runner.yScale = scale * (run.skillActive ? 0.51 : 1)
        runner.color = shade(0xE9AA6D)
        runner.colorBlendFactor = run.skillActive ? 0.22 : 0
        if lastSkillAvailability != run.canUseSkill {
            lastSkillAvailability = run.canUseSkill
            onSkillAvailability?(run.canUseSkill)
        }
        runner.position = CGPoint(x: (x - offset) * scale, y: floor + CGFloat(run.position.y) * scale)
        let frame = run.phase != .running ? 0 : (run.grounded ? 1 + Int(abs(time) * 10) % 2 : 3)
        runner.texture = textures[frame]

        let segment = run.course.segment(containing: Double(offset)).index
        let count = max(2, Int(ceil((size.width / scale) / CGFloat(RunCourse.length))) + 2)
        if segment != lastSegment || count != lastVisibleCount {
            lastSegment = segment
            lastVisibleCount = count
            let inRange = max(0, segment - 1)...(segment + count)
            for index in Array(segments.keys) where !inRange.contains(index) {
                segments.removeValue(forKey: index)?.removeFromParent()
                bonuses.removeValue(forKey: index)
                hazards.removeValue(forKey: index)
            }
            for index in inRange where segments[index] == nil {
                addSegment(run.course.segment(at: index))
            }
        }
        if let index = run.lastPickupIndex { bonuses[index]?.isHidden = true }
        if let index = run.clearedGateIndex { hazards[index]?.isHidden = true }
    }

    private func publish() {
        guard run.phase != lastPhase || run.score != lastScore else { return }
        lastPhase = run.phase
        lastScore = run.score
        onChange?(run.phase, run.score)
    }

    private func addSegment(_ s: RunSegment) {
        let group = SKNode()
        group.position.x = CGFloat(s.start)
        terrain.addChild(group)
        segments[s.index] = group
        let width = CGFloat(s.landingEnd - s.start)
        let length = CGFloat(RunCourse.length)
        let floor = CGFloat(EndlessRun.floor)
        box(in: group, center: CGPoint(x: length / 2, y: 70),
            size: CGSize(width: length + 1, height: 212), radius: 0, color: 0x213E5D, z: -6)
        box(in: group, center: CGPoint(x: length * 0.48, y: 87),
            size: CGSize(width: 280, height: s.index % 2 == 0 ? 106 : 136), radius: 42, color: 0x344D6E, z: -5)
        for i in 0..<5 {
            let star = SKShapeNode(circleOfRadius: i % 3 == 0 ? 3 : 2)
            star.fillColor = shade(i % 4 == 0 ? 0xF8DB9D : 0x91AFCE)
            star.strokeColor = .clear
            star.position = CGPoint(x: 24 + i * 83, y: 171 + ((i + s.index % 12) * 61) % 122)
            star.zPosition = -4
            group.addChild(star)
        }
        box(in: group, center: CGPoint(x: length / 2, y: -106),
            size: CGSize(width: length + 1, height: 190), radius: 0, color: 0x121E31, z: -2)
        box(in: group, center: CGPoint(x: width / 2, y: floor - 23),
            size: CGSize(width: width, height: 46), radius: 6, color: 0x614451, z: 0)
        box(in: group, center: CGPoint(x: width / 2, y: floor - 4),
            size: CGSize(width: width, height: 8), radius: 4, color: 0xE9AA6D, z: 1)
        for i in 0..<Int(width / 27) {
            box(in: group, center: CGPoint(x: 14 + i * 27, y: 34),
                size: CGSize(width: 5, height: 10), radius: 1, color: 0xB88365, z: -1)
        }
        if let obstacle = s.obstacle {
            let localX = CGFloat(obstacle.x - s.start)
            let w = CGFloat(obstacle.width)
            let node = SKNode()
            group.addChild(node)
            hazards[s.index] = node
            let kind = obstacle.kind
            let bodyHeight: CGFloat = kind == .lowBeam ? 32 : CGFloat(kind.height)
            let bodyY = kind == .lowBeam ? floor + 53 : floor + bodyHeight / 2
            let color: UInt32 = kind == .lowBeam ? 0xE7B65F : (kind == .tallGate ? 0x7AACC3 : 0xC77B69)
            box(in: node, center: CGPoint(x: localX, y: bodyY),
                size: CGSize(width: w, height: bodyHeight), radius: 5, color: color, z: 3)
            let marker = SKLabelNode(text: kind == .lowBeam ? "↓" : (kind == .tallGate && run.character == .rex ? "✦" : "↑"))
            marker.fontSize = 30
            marker.fontColor = .white
            marker.verticalAlignmentMode = .center
            marker.position = CGPoint(x: localX, y: bodyY + bodyHeight / 2 + 22)
            marker.zPosition = 4
            node.addChild(marker)
        }
        let coin = SKShapeNode(circleOfRadius: 11)
        coin.lineWidth = 3
        coin.strokeColor = shade(0xF1C27D)
        coin.fillColor = shade(0x99603E)
        coin.position = CGPoint(x: CGFloat(s.bonusX - s.start), y: 76)
        coin.zPosition = 3
        group.addChild(coin)
        bonuses[s.index] = coin
    }

    private func shade(_ v: UInt32) -> SKColor {
        SKColor(red: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255,
                blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    private func box(in group: SKNode, center: CGPoint, size: CGSize, radius: CGFloat,
                     color: UInt32, z: CGFloat) {
        let node = SKShapeNode(rectOf: size, cornerRadius: radius)
        node.fillColor = shade(color)
        node.strokeColor = .clear
        node.position = center
        node.zPosition = z
        group.addChild(node)
    }
}
