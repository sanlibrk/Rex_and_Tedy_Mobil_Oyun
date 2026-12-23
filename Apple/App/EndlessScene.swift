import SpriteKit
import UIKit
import RexGameCore

final class EndlessScene: SKScene {
    var onChange: ((EndlessPhase, Int) -> Void)?
    var onRecord: ((Int) -> Void)?
    private var impactPosition: Position?
    private var impactRemaining = 0.0
    private var respawnRemaining = 0.0
    private var run: EndlessRun
    private let terrain = SKNode()
    private let feedback = GameplayFeedback()
    private var lastVerticalDelta = 0.0
    private let backgroundFront = SKSpriteNode()
    private let backgroundNext = SKSpriteNode()
    private let hud = SKNode()
    private let healthCard = SKShapeNode()
    private let comboCard = SKShapeNode()
    private let healthLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private let energyLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private let zoneLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private let distanceLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private let comboLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private let feedbackLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private var backdropZone: RunZone?
    private var feedbackSerial = -1
    private var lastHUDSize = CGSize.zero
    private var feedbackUntil = 0.0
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

    var statusText: String {
        String.localizedStringWithFormat(L("endless.status.v2"), run.hearts.formatted(),
                                         run.energy.formatted(), run.multiplier.formatted())
    }
    var summaryText: String {
        String.localizedStringWithFormat(L("endless.summary.v2"), run.clearedHazards.formatted(),
                                         run.bestCombo.formatted(), run.pickups.formatted())
    }

    init(character: RunCharacter, seed: UInt64) {
        run = EndlessRun(character: character, seed: seed)
        super.init(size: CGSize(width: 960, height: 440))
    }

    required init?(coder: NSCoder) { return nil }

    override func didMove(to view: SKView) {
        guard terrain.parent == nil else { return }
        backgroundColor = shade(0x182D47)
        backgroundFront.zPosition = -30
        backgroundNext.zPosition = -29
        addChild(backgroundFront)
        addChild(backgroundNext)
        addChild(terrain)
        feedback.attach(to: terrain)
        hud.zPosition = 20
        addChild(hud)
        for card in [healthCard, comboCard] {
            card.fillColor = SKColor(white: 0.05, alpha: 0.78)
            card.strokeColor = SKColor(white: 1, alpha: 0.16)
            card.lineWidth = 1
            card.zPosition = -1
            hud.addChild(card)
        }
        for label in [healthLabel, energyLabel, zoneLabel, distanceLabel, comboLabel, feedbackLabel] {
            label.verticalAlignmentMode = .center
            label.horizontalAlignmentMode = .center
            label.fontColor = .white
            hud.addChild(label)
        }
        healthLabel.fontColor = shade(0xFF908E)
        energyLabel.fontColor = shade(0xF7D77A)
        comboLabel.fontColor = shade(0xB8EFFC)
        feedbackLabel.fontColor = shade(0xFFF0C0)
        feedbackLabel.alpha = 0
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
        reset(seed: UInt64.random(in: UInt64.min...UInt64.max))
    }

    func restartCurrentRun() {
        reset(seed: run.course.seed)
    }

    private func reset(seed: UInt64) {
        run = EndlessRun(character: run.character, seed: seed)
        run.start()
        jumpQueued = false
        skillQueued = false
        accumulator = 0
        for node in segments.values { node.removeFromParent() }
        segments.removeAll()
        bonuses.removeAll()
        hazards.removeAll()
        feedback.clear()
        impactPosition = nil; impactRemaining = 0; respawnRemaining = 0
        feedback.respawn(at: worldPoint(run.position))
        playCue(.respawn)
        lastVerticalDelta = 0
        lastSkillAvailability = nil
        lastSegment = -1
        backdropZone = nil
        feedbackSerial = -1
        feedbackUntil = 0
        display(time: lastTime ?? 0)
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
        guard !isPaused, run.phase == .running, impactRemaining == 0, respawnRemaining == 0 else { return }
        jumpQueued = true
    }

    func skill() {
        guard !isPaused, run.phase == .running, impactRemaining == 0, respawnRemaining == 0 else { return }
        skillQueued = true
    }

    override func update(_ currentTime: TimeInterval) {
        guard !isPaused else { return }
        let elapsed = lastTime.map { currentTime - $0 } ?? 0
        lastTime = currentTime
        let frame = min(max(elapsed, 0), 1.0 / 15.0)
        // Keep the camera at the real impact briefly, then show the safe
        // recovery point. Physics and inputs are frozen during both cues.
        if impactRemaining > 0 {
            impactRemaining = max(0, impactRemaining - frame)
            if impactRemaining == 0 {
                impactPosition = nil
                if run.phase == .running {
                    respawnRemaining = UIAccessibility.isReduceMotionEnabled ? 0.08 : 0.25
                    feedback.respawn(at: worldPoint(run.position))
                    playCue(.respawn)
                }
            }
            display(time: currentTime); publish(); return
        }
        if respawnRemaining > 0 {
            respawnRemaining = max(0, respawnRemaining - frame)
            display(time: currentTime); publish(); return
        }
        accumulator += frame
        let step = 1.0 / 60.0
        while accumulator >= step {
            // Sample the core before and after each real fixed tick. Feedback
            // follows successful actions, never just a button press.
            let before = run.position
            let wasRunning = run.phase == .running
            let wasGrounded = run.grounded
            let wasSkill = run.skillActive
            let wasGliding = run.glideTime > 0
            let oldPickups = run.pickups
            let oldHearts = run.hearts
            let oldShield = run.shield
            let oldGate = run.clearedGateIndex
            let oldClears = run.clearedHazards
            let oldCooldown = run.skillCooldown
            let oldFeedbackSerial = run.feedbackSerial
            run.tick(step, jump: jumpQueued, skill: skillQueued)
            skillQueued = false
            if wasRunning {
                let feet = worldPoint(run.position)
                let deltaY = run.position.y - before.y
                let tookHit = run.hearts < oldHearts || (oldShield && !run.shield)
                if tookHit {
                    let actual = run.lastImpact ?? before
                    // For a pit, keep the loss marker visible above the abyss.
                    let hit = Position(actual.x, max(-36, actual.y))
                    feedback.damage(at: worldPoint(hit), shieldAbsorbed: oldShield)
                    if run.hearts < oldHearts {
                        impactPosition = hit
                        impactRemaining = UIAccessibility.isReduceMotionEnabled ? 0.10 : 0.30
                        playCue(.death)
                    } else {
                        feedback.respawn(at: feet)
                        playCue(.shieldHit)
                    }
                    lastVerticalDelta = 0
                    jumpQueued = false; skillQueued = false; accumulator = 0
                    onRecord?(run.score)
                    break
                } else {
                    if !wasSkill && run.skillActive {
                        let motion: GameplayFeedback.Motion = run.character == .rex ? .rexCharge : .teddyRoll
                        feedback.ability(at: feet, hero: feedbackHero, motion: motion, facing: 1)
                        playCue(run.character == .rex ? .charge : .roll)
                    }
                    if !wasGliding && run.glideTime > 0 {
                        feedback.ability(at: feet, hero: feedbackHero, motion: .teddyGlide, facing: 1)
                        playCue(.glide)
                    }
                    if !run.grounded && deltaY > 1 && (wasGrounded || lastVerticalDelta <= 0) {
                        feedback.jump(at: feet, hero: feedbackHero, facing: 1)
                        playCue(.jump)
                    }
                    if !wasGrounded && run.grounded {
                        feedback.land(at: feet, hero: feedbackHero, facing: 1)
                        playCue(.land)
                    }
                    if oldGate != run.clearedGateIndex, let index = run.clearedGateIndex,
                       let obstacle = run.course.segment(at: index).obstacle {
                        feedback.stomp(at: CGPoint(x: CGFloat(obstacle.x), y: CGFloat(EndlessRun.floor + obstacle.kind.height / 2)))
                        playCue(.stomp)
                    }
                    if run.pickups > oldPickups, let index = run.lastPickupIndex {
                        let segment = run.course.segment(at: index)
                        feedback.pickup(at: CGPoint(x: CGFloat(segment.bonusX), y: CGFloat(segment.bonusY)), reward: .crystal)
                        if run.hearts > oldHearts {
                            feedback.pickup(at: CGPoint(x: feet.x, y: feet.y + 32), reward: .heart)
                            playCue(.upgrade)
                        } else if !oldShield && run.shield {
                            feedback.pickup(at: CGPoint(x: feet.x, y: feet.y + 32), reward: .shield)
                            playCue(.upgrade)
                        } else {
                            playCue(.pickup)
                        }
                    }
                    if run.clearedHazards > oldClears {
                        feedback.combo(at: feet, combo: run.combo)
                        playCue(.combo)
                    } else if oldFeedbackSerial != run.feedbackSerial && run.feedback == .chain {
                        feedback.pickup(at: CGPoint(x: feet.x, y: feet.y + 32), reward: .ability)
                        playCue(.recharge)
                    }
                    if oldCooldown > 0, run.skillCooldown == 0, run.canUseSkill {
                        feedback.pickup(at: CGPoint(x: feet.x, y: feet.y + 10), reward: .ability)
                        playCue(.recharge)
                    }
                    lastVerticalDelta = deltaY
                }
            }
            jumpQueued = false
            accumulator -= step
        }
        display(time: currentTime)
        publish()
    }

    override func didChangeSize(_ oldSize: CGSize) { display(time: lastTime ?? 0) }

    private var feedbackHero: GameplayFeedback.Hero { run.character == .rex ? .rex : .teddy }

    private var feedbackMotion: GameplayFeedback.Motion {
        guard run.phase == .running, impactRemaining == 0, respawnRemaining == 0 else { return .idle }
        if run.skillActive { return run.character == .rex ? .rexCharge : .teddyRoll }
        if run.glideTime > 0 { return .teddyGlide }
        return run.grounded ? .run : .airborne
    }

    private func worldPoint(_ point: Position) -> CGPoint {
        CGPoint(x: CGFloat(point.x), y: CGFloat(point.y))
    }

    private func playCue(_ cue: GameAudio.Cue) {
        DispatchQueue.main.async { [weak self] in
            if self?.isPaused == false { GameAudio.shared.play(cue) }
        }
    }

    private func display(time: TimeInterval) {
        guard terrain.parent != nil, size.width > 0, size.height > 0 else { return }
        let scale = min(size.height / 425, size.width / 560)
        let displayed = impactPosition ?? run.position
        let x = CGFloat(displayed.x)
        let floor = size.height * 0.26
        let offset = max(0, x - size.width / scale * 0.30)
        terrain.position = CGPoint(x: -offset * scale, y: floor)
        terrain.setScale(scale)
        let motion = feedbackMotion
        feedback.pose(runner, hero: feedbackHero, motion: motion, facing: 1, scale: scale, time: time)
        runner.color = shade(run.glideTime > 0 ? 0xBDEBFA : (run.character == .rex ? 0xF6C87E : 0xF1D6B0))
        runner.colorBlendFactor = run.skillActive ? 0.22 : (run.glideTime > 0 ? 0.28 : 0)
        runner.alpha = impactRemaining > 0 ? CGFloat(max(0.15, impactRemaining / 0.30)) :
            (respawnRemaining > 0 ? CGFloat(max(0.35, 1 - respawnRemaining / 0.30)) : (run.recoveryTime > 0 ? 0.80 : 1))
        if lastSkillAvailability != run.canUseSkill {
            lastSkillAvailability = run.canUseSkill
            onSkillAvailability?(run.canUseSkill)
        }
        runner.position = CGPoint(x: (x - offset) * scale, y: floor + CGFloat(displayed.y) * scale)
        let frame = motion == .idle ? 0 : (run.grounded ? 1 + Int(abs(time) * 10) % 2 : 3)
        runner.texture = textures[frame]
        feedback.shield(active: run.shield && run.phase == .running, at: worldPoint(run.position))
        feedback.trail(at: worldPoint(displayed), hero: feedbackHero, motion: motion, facing: 1, time: time)
        drawBackground(scale: scale)
        drawHUD(time: time, scale: scale)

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
        for (index, node) in hazards {
            if let obstacle = run.course.segment(at: index).obstacle, obstacle.kind == .sweeper {
                node.position.y = CGFloat(obstacle.clearance(at: run.distance) - obstacle.kind.height)
            }
        }
        if let index = run.lastPickupIndex { bonuses[index]?.isHidden = true }
        if let index = run.clearedGateIndex { hazards[index]?.isHidden = true }
        if let index = run.lastClearedHazard { hazards[index]?.alpha = 0.45 }
    }

    private func publish() {
        // Persist first, even when the player immediately backgrounds or
        // retries before the game-over panel is presented.
        onRecord?(run.score)
        guard impactRemaining == 0 else { return }
        guard run.phase != lastPhase || run.score != lastScore else { return }
        lastPhase = run.phase
        lastScore = run.score
        onChange?(run.phase, run.score)
    }

    private func backgroundTexture(_ zone: RunZone) -> SKTexture {
        switch zone {
        case .toyRoom: return SKTexture(imageNamed: "ToyRoomBackdrop")
        case .pillowForest: return SKTexture(imageNamed: "PillowForestBackdrop")
        case .nightStation: return SKTexture(imageNamed: "NightStationBackdrop")
        }
    }

    private func drawBackground(scale: CGFloat) {
        let segment = run.course.segment(containing: run.position.x)
        if backdropZone != segment.zone {
            backdropZone = segment.zone
            backgroundFront.texture = backgroundTexture(segment.zone)
            backgroundNext.texture = backgroundTexture(RunZone.at(segment: segment.index + 8))
        }
        let zonePosition = (run.position.x / RunCourse.length).truncatingRemainder(dividingBy: 8)
        let blend = CGFloat(max(0, min(1, (zonePosition - 6.7) / 1.3)))
        backgroundNext.alpha = blend
        backgroundFront.alpha = 1
        for (index, node) in [backgroundFront, backgroundNext].enumerated() {
            guard let texture = node.texture else { continue }
            let source = texture.size()
            let factor = max(size.width * 1.19 / max(1, source.width), size.height / max(1, source.height))
            node.size = CGSize(width: source.width * factor, height: source.height * factor)
            let sway = sin(run.distance / 1750 + Double(index) * 0.4)
            node.position = CGPoint(x: size.width * 0.5 + CGFloat(sway) * size.width * 0.085, y: size.height * 0.5)
            node.color = shade(0x263A50)
            node.colorBlendFactor = 0.32
        }
    }

    private func drawHUD(time: TimeInterval, scale: CGFloat) {
        hud.isHidden = run.phase != .running
        let font = max(15, min(29, 25 * scale))
        healthLabel.fontSize = font
        energyLabel.fontSize = font * 0.78
        comboLabel.fontSize = font
        zoneLabel.fontSize = font * 0.78
        distanceLabel.fontSize = font * 0.70
        feedbackLabel.fontSize = font * 0.88
        let edge = min(size.width * 0.17, max(66, 110 * scale))
        let y = size.height * 0.78
        healthLabel.position = CGPoint(x: edge, y: y)
        energyLabel.position = CGPoint(x: edge, y: y - font - 5)
        comboLabel.position = CGPoint(x: size.width - edge, y: y)
        let segment = run.course.segment(containing: run.position.x)
        zoneLabel.position = CGPoint(x: size.width * 0.5, y: y)
        distanceLabel.position = CGPoint(x: size.width * 0.5, y: y - font)
        setText(zoneLabel, L("story.world.\(segment.zone.rawValue + 1)") + " · \(segment.index / 24 + 1)")
        setText(distanceLabel, String.localizedStringWithFormat(L("endless.distance.v2"), Int(run.distance / 10).formatted()))
        let cardWidth = min(size.width * 0.29, max(110, 165 * scale))
        if size != lastHUDSize {
            lastHUDSize = size
            healthCard.path = CGPath(roundedRect: CGRect(x: -cardWidth / 2, y: -font * 1.65,
                                                       width: cardWidth, height: font * 2.25),
                                     cornerWidth: 11, cornerHeight: 11, transform: nil)
            comboCard.path = CGPath(roundedRect: CGRect(x: -cardWidth / 2, y: -font * 0.65,
                                                      width: cardWidth, height: font * 1.3),
                                    cornerWidth: 11, cornerHeight: 11, transform: nil)
        }
        healthCard.position = healthLabel.position
        comboCard.position = comboLabel.position
        setText(healthLabel, String(repeating: "♥ ", count: run.hearts) +
            String(repeating: "♡ ", count: EndlessRun.maximumHearts - run.hearts) + (run.shield ? " ◈" : ""))
        setText(energyLabel, "◆ \(run.energy)/\(EndlessRun.energyTarget)")
        setText(comboLabel, "×\(run.multiplier) · \(run.combo)")
        if feedbackSerial != run.feedbackSerial {
            feedbackSerial = run.feedbackSerial
            feedbackUntil = time + 1.25
            switch run.feedback {
            case .none: feedbackLabel.text = ""
            case .crystal: feedbackLabel.text = L("endless.feedback.crystal")
            case .chain: feedbackLabel.text = L("endless.feedback.chain")
            case .heart: feedbackLabel.text = L("endless.feedback.heart")
            case .shield: feedbackLabel.text = L("endless.feedback.shield")
            case .shieldSpent: feedbackLabel.text = L("endless.feedback.shieldSpent")
            case .damage: feedbackLabel.text = L("endless.feedback.damage")
            }
            feedbackLabel.fontColor = run.feedback == .damage ? shade(0xFFAB98) : shade(0xFFF0C0)
        }
        feedbackLabel.position = CGPoint(x: size.width * 0.5, y: size.height * 0.63)
        feedbackLabel.alpha = time < feedbackUntil ? CGFloat(min(1, max(0, (feedbackUntil - time) * 4))) : 0
    }

    private func setText(_ label: SKLabelNode, _ text: String) {
        if label.text != text { label.text = text }
    }

    private func addSegment(_ s: RunSegment) {
        let group = SKNode()
        group.position.x = CGFloat(s.start)
        terrain.addChild(group)
        segments[s.index] = group
        let width = CGFloat(s.landingEnd - s.start)
        let length = CGFloat(RunCourse.length)
        let floor = CGFloat(EndlessRun.floor)
        let groundColor: UInt32
        let trim: UInt32
        switch s.zone {
        case .toyRoom: groundColor = 0x77564B; trim = 0xF6C78E
        case .pillowForest: groundColor = 0x35594F; trim = 0x9FE5B3
        case .nightStation: groundColor = 0x423D68; trim = 0xACB8F4
        }
        // A repeating foreground silhouette moves faster than the scenic
        // texture behind it. Zone colors and silhouettes evolve together.
        let silhouette = SKShapeNode(rectOf: CGSize(width: 44, height: CGFloat(58 + (s.index % 4) * 21)), cornerRadius: 10)
        silhouette.fillColor = shade(groundColor)
        silhouette.strokeColor = .clear
        silhouette.alpha = 0.40
        silhouette.position = CGPoint(x: 36, y: floor + 29)
        silhouette.zPosition = -3
        group.addChild(silhouette)
        box(in: group, center: CGPoint(x: length / 2, y: -106),
            size: CGSize(width: length + 1, height: 190), radius: 0, color: 0x121E31, z: -2)
        box(in: group, center: CGPoint(x: width / 2, y: floor - 23),
            size: CGSize(width: width, height: 46), radius: 6, color: groundColor, z: 0)
        box(in: group, center: CGPoint(x: width / 2, y: floor - 4),
            size: CGSize(width: width, height: 8), radius: 4, color: trim, z: 1)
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
            let isBeam = kind == .lowBeam || kind == .sweeper
            let bodyHeight: CGFloat = isBeam ? 27 : CGFloat(kind.height)
            let bodyY = isBeam ? floor + CGFloat(kind.height) - bodyHeight / 2 : floor + bodyHeight / 2
            let color: UInt32 = isBeam ? 0xE7B65F : (kind == .tallGate ? 0x7AACC3 : 0xC77B69)
            box(in: node, center: CGPoint(x: localX, y: bodyY),
                size: CGSize(width: w, height: bodyHeight), radius: 5, color: color, z: 3)
            let cue: String
            switch kind {
            case .lowBeam: cue = "↓"
            case .sweeper: cue = "↓  ↑"
            case .tallGate: cue = run.character == .rex ? "✦" : "↑↑"
            case .jumpBlock: cue = run.character == .rex ? "↑  ✦" : "↑"
            case .wideBlock: cue = "↑"
            }
            let marker = SKLabelNode(text: cue)
            marker.fontSize = 30
            marker.fontColor = .white
            marker.verticalAlignmentMode = .center
            marker.position = CGPoint(x: localX, y: bodyY + bodyHeight / 2 + 22)
            marker.zPosition = 4
            node.addChild(marker)
        }
        if s.gap > 0 {
            // Three bright edge signs are readable before reaching the pit.
            for i in 0..<3 {
                let cue = SKLabelNode(text: "↗")
                cue.fontName = "AvenirNext-Heavy"
                cue.fontSize = 22
                cue.fontColor = shade(trim)
                cue.position = CGPoint(x: width - 68 + CGFloat(i * 22), y: floor + 27)
                cue.zPosition = 4
                group.addChild(cue)
            }
        }
        let diamond = CGMutablePath()
        diamond.move(to: CGPoint(x: 0, y: 13))
        diamond.addLine(to: CGPoint(x: 10, y: 0))
        diamond.addLine(to: CGPoint(x: 0, y: -13))
        diamond.addLine(to: CGPoint(x: -10, y: 0))
        diamond.closeSubpath()
        let coin = SKShapeNode(path: diamond)
        coin.lineWidth = 3
        coin.strokeColor = shade(s.pickupKind == .high ? 0xD1F8FF : 0xFFF1AC)
        coin.fillColor = shade(s.pickupKind == .high ? 0x4EB4DB : 0xDFA34D)
        coin.position = CGPoint(x: CGFloat(s.bonusX - s.start), y: CGFloat(s.bonusY))
        coin.zPosition = 3
        group.addChild(coin)
        bonuses[s.index] = coin
        if run.character == .teddy && s.pickupKind == .high && s.obstacle?.kind != .tallGate {
            let glideCue = SKLabelNode(text: "✦")
            glideCue.fontSize = 16
            glideCue.fontColor = shade(0xD1F8FF)
            glideCue.position = CGPoint(x: 0, y: 19)
            glideCue.zPosition = 1
            coin.addChild(glideCue)
        }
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
