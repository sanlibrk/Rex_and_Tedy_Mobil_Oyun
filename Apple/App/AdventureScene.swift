import SpriteKit
import RexGameCore

protocol AdventureSceneHUD: AnyObject {
    func show(phase: Phase)
    func updateRunHUD(buttons: Int, seconds: Int)
    func updatePowerHUD(airJump: Bool, shield: Bool)
    func didLightRoomLamp()
    func updateRelayHUD(hero: RelayHero, expected: RelayHero?)
    func checkpointChanged(_ checkpoint: ChapterCheckpoint)
    func updateCombatHUD(ammo: Int, enemies: Int)
}
extension AdventureSceneHUD {
    func updateCombatHUD(ammo: Int, enemies: Int) {}
}

final class AdventureScene: SKScene {
    enum Action: Hashable { case left, right, jump, interact, fire, swapHero }
    weak var hud: AdventureSceneHUD?
    private var game = Adventure()
    private(set) var stage: StoryStage?
    private var activeRooms: [StoryRoom] = []
    private var hearts = ChapterHearts()
    private var campaignProgress = StoryProgress()
    private var reserves = StoryAbilityReserve(progress: StoryProgress())
    var availableMilestoneReserves: [StoryMilestone] { reserves.available }
    var canSwapHero: Bool { game.canSwapHero }
    var isFinalRescueRoom: Bool { stage?.isFinale == true && roomNumber == roomCount }
    var isTeddyRescueBeat: Bool { stage?.isTeddyRescueRoom(roomIndex) == true }
    var remainingHearts: Int { hearts.remaining }
    private var bankedButtons = 0
    private var bankedActiveTime: Double = 0
    private var lastRunHUD: (buttons: Int, seconds: Int)?
    var stageButtonsCollected: Int { bankedButtons + game.collectedButtonIndices.count }
    var stageActiveTime: Double { bankedActiveTime + game.activePlayTime }
    private var roomIndex = 0
    var roomNumber: Int { roomIndex + 1 }
    var roomCount: Int { max(1, activeRooms.count) }
    var roomObjective: StoryRoomChallenge { game.challenge }
    var fireAmmo: Int { game.fireAmmo }
    var fireAmmoCapacity: Int { Adventure.fireAmmoCapacity }
    var stageEnemiesDefeated: Int { bankedEnemies + game.disabledEnemies.count }
    var currentFireRefillProgress: Double { game.currentFireRefillProgress }
    var hasMandatoryFireRefill: Bool { game.requiredFireRefillPoint != nil }
    var hasToyEnemies: Bool { !game.level.enemies.isEmpty }
    private var bankedEnemies = 0
    private var lastCombatHUD: (ammo: Int, enemies: Int)?
    private var enemyNodes: [SKNode] = []
    private var enemySignals: [SKLabelNode] = []
    private var fireCellNodes: [SKNode] = []
    private let refillPedestal = SKNode()
    private let refillGauge = SKShapeNode(circleOfRadius: 17)
    private var held = Set<Action>()
    private var controllerHeld = Set<Action>()
    private var allHeld: Set<Action> { held.union(controllerHeld) }
    private var tapped = Set<Action>()
    private var assistUntil: TimeInterval = 0
    private var assistDirection = 0.0
    private let world = SKNode()
    private let feedback = GameplayFeedback()
    private var backdropName: String?
    private var backdrop: SKSpriteNode?
    private let midground = SKNode()
    private let guidance = SKNode()
    private let guidanceGlyph = SKLabelNode(fontNamed: "HelveticaNeue-Bold")
    private let exitStatus = SKLabelNode(fontNamed: "HelveticaNeue-Bold")
    private let button = SKNode()
    private let plank = SKNode()
    private let bridge = SKNode()
    private let shadow = SKNode()
    private var ferryNodes: [SKNode] = []
    private var objectiveNodes: [SKNode] = []
    private var cargoNodes: [SKNode] = []
    private var guardianBody: SKNode?
    private var guardianIris: SKShapeNode?
    private var guardianProgress: [SKShapeNode] = []
    private var sentryNodes: [(lane: SentryLane, beam: SKShapeNode, symbol: SKLabelNode)] = []
    private var bonusNodes: [SKNode] = []
    private var fire = StoryFireState()
    private var power = StoryPowerState()
    private var fireNodes: [String: SKNode] = [:]
    private var dropNodes: [String: SKNode] = [:]
    private var litLampNodes: [SKNode] = []
    private var rescueShutter: SKNode?
    private var requiredFireTargets: Set<String> = []
    private var lastRelayHUD: (hero: RelayHero, expected: RelayHero?)?
    private var lastPowerHUD: (air: Bool, shield: Bool)?
    var hasRequiredLamp: Bool { !requiredFireTargets.isEmpty }
    var isRequiredLampLit: Bool { fire.requiredTargetsResolved(requiredFireTargets) }
    var hasCrates: Bool { !power.crates.isEmpty }
    private var isRescueRoom: Bool { isFinalRescueRoom }
    private let teddy = SKSpriteNode(texture: nil, color: .clear, size: .zero)
    private let rex = SKSpriteNode(texture: nil, color: .clear, size: .zero)
    private lazy var teddyFrames = ["Teddy", "TeddyRunA", "TeddyRunB", "TeddyJump"].map(SKTexture.init(imageNamed:))
    private lazy var rexFrames = ["Rex", "RexRunA", "RexRunB", "RexJump"].map(SKTexture.init(imageNamed:))
    private var lastFrame: TimeInterval?
    private var accumulator = 0.0
    private let step = 1.0 / 60.0
    private var lastPhase: Phase?

    override func didMove(to view: SKView) {
        if world.parent == nil { addChild(world); buildStage() }
    }

    func configure(stage: StoryStage, checkpoint: ChapterCheckpoint? = nil, progress: StoryProgress = StoryProgress()) {
        self.stage = stage
        campaignProgress = progress
        activeRooms = stage.rooms
        resetRunTotals()
        if let save = checkpoint, save.stageID == stage.id, save.isValid, save.remainingHearts > 0 {
            bankedButtons = save.bankedButtons
            bankedEnemies = save.bankedEnemies
            bankedActiveTime = save.activeTime
            hearts = ChapterHearts(remaining: save.remainingHearts)
            reserves = StoryAbilityReserve(progress: campaignProgress, spent: save.spentCampaignAbilities)
            configureRoom(index: save.roomIndex)
        } else {
            configureRoom(index: 0)
        }
    }

    /// Refresh earned upgrades after the result is saved. The currently
    /// finished run is not retroactively refilled; the next restart is.
    func setCampaignProgress(_ progress: StoryProgress) { campaignProgress = progress }

    func safeCheckpoint() -> ChapterCheckpoint? {
        guard let stage, game.phase != .finished else { return nil }
        if hearts.exhausted {
            return ChapterCheckpoint(stageID: stage.id, roomIndex: 0, bankedButtons: 0,
                                     activeTime: 0, remainingHearts: 0)
        }
        return ChapterCheckpoint(stageID: stage.id, roomIndex: roomIndex, bankedButtons: bankedButtons,
                                 activeTime: stageActiveTime, remainingHearts: hearts.remaining,
                                 spentCampaignAbilities: reserves.spent, bankedEnemies: bankedEnemies)
    }

    private func reportCheckpoint() {
        if let safe = safeCheckpoint() { hud?.checkpointChanged(safe) }
    }

    private func configureRoom(index: Int) {
        roomIndex = index
        let room = activeRooms[index]
        game = stage?.adventure(roomIndex: index, progress: campaignProgress)
            ?? Adventure(level: room.level, challenge: room.challenge)
        configureProps()
        lastPhase = nil
        lastRelayHUD = nil
        lastFrame = nil
        accumulator = 0
        clearActions()
        guard world.parent != nil else { return }
        world.removeAllChildren()
        midground.removeAllChildren()
        guidance.removeAllChildren()
        exitStatus.removeFromParent()
        [button, plank, bridge, shadow].forEach { $0.removeAllChildren() }
        ferryNodes.removeAll()
        objectiveNodes.removeAll()
        sentryNodes.removeAll()
        cargoNodes.removeAll()
        guardianBody = nil
        guardianIris = nil
        guardianProgress.removeAll()
        bonusNodes.removeAll()
        enemyNodes.removeAll()
        enemySignals.removeAll()
        fireCellNodes.removeAll()
        refillPedestal.removeAllChildren()
        lastCombatHUD = nil
        fireNodes.removeAll()
        dropNodes.removeAll()
        litLampNodes.removeAll()
        rescueShutter = nil
        buildStage()
    }

    private func buildStage() {
        backgroundColor = color(palette.sky)
        feedback.attach(to: world)
        loadThemeBackdrop()
        addBackdrop()
        addTerrain()
        addSentries()
        addCargoCrates()
        addStoryProps()
        addGuidance()
        addBonusButtons()
        addCombatProps()
        addFireAndPowerProps()
        if isRescueRoom { addRescueBooth() }
        for texture in rexFrames + teddyFrames { texture.filteringMode = .linear }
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
        if stage == nil || isTeddyRescueBeat {
            // Teddy waits beyond the chase route, and in the final depot he is
            // physically behind the shutter. He is never a selectable hero here.
            if isRescueRoom {
                teddy.size = CGSize(width: 64, height: 64)
                teddy.position.x += 5
                teddy.position.y += 48
            }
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

    func setController(_ action: Action, pressed: Bool) {
        if !pressed { controllerHeld.remove(action); return }
        guard !isPaused else { return }
        if controllerHeld.insert(action).inserted { tapped.insert(action) }
    }

    func clearControllerInput() { controllerHeld.removeAll() }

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
        guard game.phase == .lost else { return }
        if hearts.exhausted { reset(); return }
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
            reportCheckpoint()
        } else {
            game = Adventure(level: game.level)
            game.start()
            clearActions()
        }
    }

    private func resetRunTotals() {
        hearts.restartChapter()
        reserves = StoryAbilityReserve(progress: campaignProgress)
        bankedButtons = 0
        bankedEnemies = 0
        lastCombatHUD = nil
        bankedActiveTime = 0
        lastRunHUD = nil
    }

    private func clearActions() {
        held.removeAll()
        controllerHeld.removeAll()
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
            let direction = Double((allHeld.contains(.right) ? 1 : 0) - (allHeld.contains(.left) ? 1 : 0))
            let before = game.position
            let beforeHero = game.activeHero
            let wasGrounded = game.grounded
            let move = direction != 0 ? direction : (currentTime < assistUntil ? assistDirection : 0)
            let active = game.phase != .intro && game.phase != .lost && game.phase != .finished
            if active {
                fire.advance(step)
                power.advance(step)
            }
            let beforeAmmo = game.fireAmmo
            let beforeButtons = game.collectedButtonIndices
            let beforeCount = beforeButtons.count
            game.step(step, input: Controls(direction: move, jump: tapped.contains(.jump),
                                            interact: tapped.contains(.interact), allowExit: isRequiredLampLit,
                                            airJump: power.airJumpRemaining > 0, shield: power.shieldRemaining > 0,
                                            swapHero: tapped.contains(.swapHero), flame: tapped.contains(.fire),
                                            reserveAirJump: reserves.canUse(.moonLeap),
                                            reserveShield: reserves.canUse(.emberGuard),
                                            fireTargets: tapped.contains(.fire) ? fire.targets.filter {
                                                !fire.isResolved($0.id) && !power.isBroken($0.id)
                                            } : []))
            let currentHero: GameplayFeedback.Hero = game.activeHero == .teddy ? .teddy : .rex
            let facing = CGFloat(game.facing)
            let feet = worldPoint(game.position)
            if let shot = game.lastFireShot { renderShot(shot) }
            for disabled in game.lastEnemyDisables { showDisabledToy(disabled) }
            if active, beforeHero != game.activeHero {
                feedback.swap(at: feet, hero: currentHero)
                playCue(.swap)
            }
            if game.fireAmmo > beforeAmmo {
                feedback.pickup(at: CGPoint(x: feet.x, y: feet.y + 24), reward: .crystal)
                if game.lastEnemyDisables.isEmpty { playCue(.recharge) }
            }
            if active, game.phase == .lost {
                _ = hearts.lose()
                feedback.damage(at: feet, shieldAbsorbed: false)
                playCue(.damage)
                reportCheckpoint()
            }
            if active, game.didConsumeShield {
                feedback.damage(at: feet, shieldAbsorbed: true)
                playCue(.shieldHit)
            }
            // A temporary pickup takes precedence; the earned emergency
            // reserve is preserved whenever a normal pickup can pay the cost.
            if game.didAirJump, !power.consumeAirJump(), reserves.consume(.moonLeap) {
                showMilestoneUse(.moonLeap)
                reportCheckpoint()
            }
            if game.didConsumeShield, !power.consumeShield(), reserves.consume(.emberGuard) {
                showMilestoneUse(.emberGuard)
                reportCheckpoint()
            }
            if active && game.phase != .lost {
                if let drop = power.stomp(from: before, to: game.position) { reveal(drop) }
                if let item = power.collect(near: Position(game.position.x, game.position.y + 24),
                                            allowEmber: game.fireAmmo < Adventure.fireAmmoCapacity) {
                    dropNodes.removeValue(forKey: item.crateID)?.removeFromParent()
                    if item.reward == .ember { _ = game.replenishFire(2); showCharge(.ember) }
                    else { feedback.pickup(at: worldPoint(item.position), reward: item.reward == .shield ? .shield : .ability) }
                    playCue(item.reward == .ember ? .recharge : .upgrade)
                }
            }
            if game.collectedButtonIndices.count > beforeCount {
                playCue(.pickup)
                for index in game.collectedButtonIndices.subtracting(beforeButtons) where bonusNodes.indices.contains(index) {
                    feedback.pickup(at: bonusNodes[index].position, reward: .crystal)
                }
                if game.buttonAttraction {
                    for index in game.collectedButtonIndices.subtracting(beforeButtons) where bonusNodes.indices.contains(index) {
                        showMoonTrail(from: bonusNodes[index].position)
                    }
                }
                let reward: StoryPowerReward = roomObjective.isBridgeRepair || !roomObjective.sentryLanes.isEmpty ? .shield : .airJump
                if power.chargeAfterButtons(previous: beforeCount, current: game.collectedButtonIndices.count, reward: reward) {
                    showCharge(reward)
                }
            }
            if active && game.phase != .lost {
                if (wasGrounded || game.didAirJump) && game.position.y > before.y && !game.grounded {
                    feedback.jump(at: feet, hero: currentHero, facing: facing, airJump: game.didAirJump)
                    playCue(.jump)
                } else if !wasGrounded && game.grounded {
                    feedback.land(at: feet, hero: currentHero, facing: facing)
                    playCue(.land)
                }
            }
            tapped.removeAll()
            accumulator -= step
            // A room is a free checkpoint, and only the last room unlocks the next stage.
            if game.phase == .finished && roomNumber < roomCount {
                bankedButtons += game.collectedButtonIndices.count
                bankedEnemies += game.disabledEnemies.count
                bankedActiveTime += game.activePlayTime
                let carriedMovement = held.intersection([.left, .right])
                let carriedController = controllerHeld.intersection([.left, .right])
                configureRoom(index: roomIndex + 1)
                reportCheckpoint()
                held = carriedMovement
                controllerHeld = carriedController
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
        midground.position.x = leftEdge * 0.38
        updateGuidance(left: leftEdge, visibleWidth: viewWidth, time: time)
        renderCombat(time: time)
        for (ferry, node) in zip(game.level.movingTerrain, ferryNodes) {
            let bounds = ferry.platform(at: game.elapsed)
            node.position = CGPoint(x: CGFloat((bounds.x0 + bounds.x1) / 2), y: CGFloat(bounds.y))
        }
        for sentry in sentryNodes {
            switch sentry.lane.signal(at: game.elapsed) {
            case .safe:
                sentry.beam.fillColor = color(0x59BC8A).withAlphaComponent(0.12)
                sentry.beam.strokeColor = color(0x90EAC4)
                sentry.symbol.text = "→"
                sentry.symbol.fontColor = color(0xD5FCE1)
            case .warning:
                sentry.beam.fillColor = color(0xF4BA4F).withAlphaComponent(0.28)
                sentry.beam.strokeColor = color(0xF4BA4F)
                sentry.symbol.text = "!"
                sentry.symbol.fontColor = color(0xFFF1C5)
            case .danger:
                sentry.beam.fillColor = color(0xC95849).withAlphaComponent(0.58)
                sentry.beam.strokeColor = color(0xFF9D8A)
                sentry.symbol.text = "×"
                sentry.symbol.fontColor = color(0xFFD1C5)
            }
        }
        if let body = guardianBody, !roomObjective.sentryLanes.isEmpty {
            let lanes = roomObjective.sentryLanes
            let index = min(game.completedTargets, lanes.count - 1)
            let lane = lanes[index]
            let targetX = CGFloat((lane.start + lane.end) / 2)
            // Follow the active station visibly as each relay changes. No hitbox
            // is attached to this decorative body; only the telegraphed beams
            // determine risk in the core engine.
            body.position.x += (targetX - body.position.x) * 0.07
            body.position.y = 218 + CGFloat(sin(game.elapsed * 2.2) * 7)
            let resolved = game.crossingOpen
            guardianIris?.fillColor = color(resolved ? 0x9DE5AD : lane.signal(at: game.elapsed) == .danger ? 0xFF9D8A : 0xF6D48C)
            for (i, lamp) in guardianProgress.enumerated() {
                lamp.fillColor = color(i < game.completedTargets ? 0x99E5AE : 0x716F84)
            }
        }
        rex.position = worldPoint(game.position)
        let running = game.phase == .escape || allHeld.contains(.left) != allHeld.contains(.right) || time < assistUntil
        let visibleAnimation = game.phase != .lost && game.phase != .finished
        let frame = !game.grounded && visibleAnimation ? 3 : ((running && visibleAnimation) ? 1 + Int(abs(time) * 10) % 2 : 0)
        rex.texture = (game.activeHero == .teddy ? teddyFrames : rexFrames)[frame]
        let hero: GameplayFeedback.Hero = game.activeHero == .teddy ? .teddy : .rex
        let motion: GameplayFeedback.Motion = visibleAnimation
            ? (!game.grounded ? .airborne : (running ? .run : .idle)) : .idle
        feedback.pose(rex, hero: hero, motion: motion, facing: CGFloat(game.facing), scale: 1, time: time)
        if visibleAnimation && game.phase != .intro {
            feedback.trail(at: rex.position, hero: hero, motion: motion, facing: CGFloat(game.facing), time: time)
        }
        feedback.shield(active: visibleAnimation && (power.shieldRemaining > 0 ||
            (game.activeHero == .rex && reserves.canUse(.emberGuard))), at: rex.position)
        button.isHidden = !roomObjective.isBridgeRepair || (game.phase != .findButton && game.phase != .intro)
        plank.isHidden = !roomObjective.isBridgeRepair || game.phase != .findPlank
        bridge.isHidden = !game.crossingOpen
        shadow.isHidden = game.phase != .escape
        for (node, position) in zip(cargoNodes, game.cargoPositions) {
            node.position = CGPoint(x: CGFloat(position.x), y: CGFloat(position.y + 21))
        }
        for (index, marker) in objectiveNodes.enumerated() {
            let collected = roomObjective.isCargo ? game.cargoCompleted.contains(index) : index < game.completedTargets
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
        let phaseChanged = lastPhase != game.phase
        if phaseChanged {
            lastPhase = game.phase
            hud?.show(phase: game.phase)
        }
        if !roomObjective.isBridgeRepair {
            let state = (hero: game.activeHero, expected: game.expectedRelayHero)
            if phaseChanged || lastRelayHUD?.hero != state.hero || lastRelayHUD?.expected != state.expected {
                lastRelayHUD = state
                hud?.updateRelayHUD(hero: state.hero, expected: state.expected)
            }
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
        let cover = max(size.width / pixels.width, size.height / pixels.height) * 1.20
        node.size = CGSize(width: pixels.width * cover, height: pixels.height * cover)
        let progress = min(1, max(0, game.position.x / max(1, game.level.destination.x)))
        let drift = max(0, node.size.width - size.width) * 0.46
        node.position = CGPoint(x: size.width / 2 + drift * CGFloat(1 - 2 * progress), y: size.height / 2)
        // The horizon opens up as the heroes restore the missing light.
        let chapter = Double(stage?.id.number ?? 1)
        node.colorBlendFactor = CGFloat(max(0.16, 0.48 - chapter * 0.025 - Double(roomNumber) * 0.02))
    }

    private func addBackdrop() {
        let length = CGFloat(game.level.farEdge) + 120
        if backdrop != nil {
            // Keep the lower playfield solid and gap silhouettes unmistakable.
            box(world, x: length / 2, y: -72, w: length, h: 202, radius: 0, fill: 0x121E31, z: -6)
            // Scenery landmarks move at a slower rate than the collision layer.
            // The silhouettes change with the chapter, room and world.
            world.addChild(midground)
            midground.zPosition = -7
            let count = Int(length / 270) + 2
            let chapter = stage?.id.number ?? 1
            for i in 0..<count {
                let x = CGFloat(i * 270 + 110)
                let variation = (i + chapter * 3 + roomNumber) % 4
                switch stage?.id.world {
                case .pillowForest:
                    box(midground, x: x, y: 105, w: 98, h: 148 + CGFloat(variation * 17), radius: 45, fill: 0x393D61).zRotation = CGFloat(variation - 2) * 0.07
                    box(midground, x: x + 54, y: 60, w: 126, h: 86, radius: 30, fill: 0x625B87)
                    disk(midground, x: x + 32, y: 188, radius: 5, fill: 0xF5D8AD)
                case .nightStation:
                    box(midground, x: x, y: 119, w: 9, h: 202, radius: 4, fill: 0x405568)
                    box(midground, x: x, y: 214, w: 38, h: 28, radius: 9, fill: 0x92734F)
                    disk(midground, x: x, y: 214, radius: 8, fill: 0xF8CE77)
                    if variation == 0 {
                        box(midground, x: x + 78, y: 107, w: 106, h: 118, radius: 12, fill: 0x384A58)
                        box(midground, x: x + 78, y: 130, w: 75, h: 35, radius: 6, fill: 0x70909D)
                    }
                default:
                    let h = CGFloat(77 + 29 * variation)
                    box(midground, x: x, y: 55, w: 65, h: h, radius: 8, fill: 0x674F62)
                    box(midground, x: x + 48, y: 39, w: 53, h: 65, radius: 7, fill: 0x5B667D)
                    disk(midground, x: x + 22, y: 81 + h / 2, radius: 17, fill: 0xA68069)
                }
            }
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

    private func cargoColor(_ index: Int) -> UInt32 {
        [0xE7BD7C, 0xB5C9EC, 0xC9DFA9, 0xDAAFC8, 0xEED3A9][index % 5]
    }

    private func addCargoCrates() {
        for (index, station) in roomObjective.cargoStations.enumerated() {
            let crate = SKNode()
            crate.position = CGPoint(x: CGFloat(station.origin.x), y: CGFloat(station.origin.y + 21))
            crate.zPosition = 4
            box(crate, x: 0, y: 0, w: 42, h: 42, radius: 5, fill: cargoColor(index))
            box(crate, x: 0, y: 0, w: 33, h: 33, radius: 3, fill: 0x593B40)
            let number = SKLabelNode(text: (index + 1).formatted())
            number.fontName = "HelveticaNeue-Bold"
            number.fontSize = 24
            number.fontColor = color(cargoColor(index))
            number.verticalAlignmentMode = .center
            number.zPosition = 2
            crate.addChild(number)
            world.addChild(crate)
            cargoNodes.append(crate)
        }
    }

    private func addSentries() {
        for lane in roomObjective.sentryLanes {
            let mid = CGFloat((lane.start + lane.end) / 2)
            let top = CGFloat(lane.bypassHeight ?? 345)
            let height = top - 30
            let beam = box(world, x: mid, y: 30 + height / 2, w: CGFloat(lane.end - lane.start),
                           h: height, radius: 4, fill: 0x59BC8A, z: 2)
            beam.lineWidth = 2.5
            beam.strokeColor = color(0x90EAC4)
            let symbol = SKLabelNode(fontNamed: "HelveticaNeue-Bold")
            symbol.position = CGPoint(x: mid, y: min(top - 27, 103))
            symbol.fontSize = 34
            symbol.zPosition = 4
            symbol.verticalAlignmentMode = .center
            symbol.text = "→"
            world.addChild(symbol)
            sentryNodes.append((lane, beam, symbol))
        }
        if roomObjective.isGuardian, let lane = roomObjective.sentryLanes.first {
            // Original clockwork guardian: an obstacle controller, not a character
            // that needs to be harmed. Its glowing iris signals the relay trial.
            let x = CGFloat((lane.start + lane.end) / 2)
            let guardian = SKNode()
            guardian.position = CGPoint(x: x, y: 205)
            guardian.zPosition = -1
            box(guardian, x: 0, y: 0, w: 158, h: 102, radius: 34, fill: 0x4B5268)
            disk(guardian, x: 0, y: 4, radius: 38, fill: 0xC7A76C)
            disk(guardian, x: 0, y: 4, radius: 26, fill: 0x27364C)
            guardianIris = disk(guardian, x: 0, y: 4, radius: 11, fill: 0xE9D697)
            for i in 0..<roomObjective.relayGates.count {
                guardianProgress.append(disk(guardian, x: CGFloat(i * 21 - 21), y: -36, radius: 6, fill: 0x716F84))
            }
            for side in [-1.0, 1.0] {
                box(guardian, x: CGFloat(side * 79), y: -8, w: 25, h: 76, radius: 10, fill: 0x8D6970)
            }
            world.addChild(guardian)
            guardianBody = guardian
        }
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
        if let support, !roomObjective.isRelay, !roomObjective.isCargo {
            if case .switches = roomObjective, (roomIndex + (stage?.id.number ?? 0)).isMultiple(of: 3), !isRescueRoom {
                let x = min(start.x + 94, support.x1 - 22)
                targets.append(.init(id: "signal-lamp", kind: .lamp, center: Position(x, support.y + 25)))
                requiredFireTargets.insert("signal-lamp")
            } else {
                let x = min(start.x + 96, support.x1 - 23)
                let reward: StoryPowerReward = roomObjective.isBridgeRepair ? .shield :
                    (!game.level.enemies.isEmpty || (roomIndex + (stage?.id.number ?? 0)).isMultiple(of: 3) ? .ember : .airJump)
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
        game.configureMandatoryFirePoint(targets.first(where: { requiredFireTargets.contains($0.id) }).map {
            Position($0.center.x, $0.center.y - 25)
        })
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

    private func renderShot(_ shot: StoryCombatShot) {
        // The actual core first-hit endpoint controls both the animation and resolution.
        let end = shot.end
        let ember = SKNode()
        ember.position = worldPoint(shot.origin)
        ember.zPosition = 9
        disk(ember, x: 0, y: 0, radius: 11, fill: 0xF2753D)
        disk(ember, x: 2, y: 1, radius: 7, fill: 0xFFF0A1)
        let sign = CGFloat(shot.facing.rawValue)
        box(ember, x: -15 * sign, y: 0, w: 22, h: 8, radius: 4, fill: 0xF9B75D)
        world.addChild(ember)
        let duration = max(0.05, min(0.24, abs(end.x - shot.origin.x) / 650))
        let fromPoint = worldPoint(shot.origin), toPoint = worldPoint(end)
        ember.run(.sequence([.move(to: toPoint, duration: duration),
                             .run { [weak self] in self?.feedback.fireTrail(from: fromPoint, to: toPoint) },
                             .group([.scale(to: 1.5, duration: 0.06), .fadeOut(withDuration: 0.07)]),
                             .removeFromParent()]))
        playCue(.fire)
        if let hit = shot.hitPropID, !power.isBroken(hit), fire.acceptResolvedProp(hit) {
            if hit == "signal-lamp", let lamp = fireNodes[hit] {
                litLampNodes.append(disk(lamp, x: 0, y: 2, radius: 13, fill: 0xFFBB53, z: 2))
                game.resolveMandatoryFirePoint()
                hud?.didLightRoomLamp()
            } else if let drop = power.breakCrate(hit, using: .flame) {
                reveal(drop)
            }
        }
    }

    private func addCombatProps() {
        for enemy in game.level.enemies {
            let toy = SKNode()
            toy.zPosition = 4
            // Original mechanical silhouettes, not enemy art from another game.
            let colorValue: UInt32 = enemy.kind == .roller ? 0x6495B2 : 0xA68CBB
            box(toy, x: 0, y: 18, w: 32, h: 27, radius: 8, fill: colorValue)
            box(toy, x: 0, y: 22, w: 22, h: 12, radius: 5, fill: 0x24344B)
            disk(toy, x: 7, y: 22, radius: 3, fill: 0xFFDC80)
            if enemy.kind == .roller {
                for x in [-10.0,10.0] {
                    disk(toy, x: CGFloat(x), y: 5, radius: 7, fill: 0x263145)
                    disk(toy, x: CGFloat(x), y: 5, radius: 3, fill: 0xC5D9E4)
                }
            } else {
                for i in 0..<4 { box(toy, x: 0, y: CGFloat(3+i*3), w: 20, h: 2, radius: 1, fill: 0xEDD8A6) }
            }
            let signal = SKLabelNode(fontNamed: "HelveticaNeue-Bold")
            signal.position.y = 43; signal.fontSize = 16
            signal.fontColor = color(0xFDD080)
            signal.zPosition = 3
            signal.text = "!"
            toy.addChild(signal)
            enemySignals.append(signal)
            enemyNodes.append(toy); world.addChild(toy)
        }
        for cell in game.level.firePickups {
            let node = SKNode()
            node.position = CGPoint(x: CGFloat(cell.x), y: CGFloat(cell.y + 20))
            node.zPosition = 5
            let ring = disk(node, x: 0, y: 0, radius: 14, fill: 0x693A45)
            ring.strokeColor = color(0xFFB96C); ring.lineWidth = 2
            let glyph = SKLabelNode(text: "♨")
            glyph.fontSize = 20; glyph.fontColor = color(0xFFF1BA); glyph.verticalAlignmentMode = .center
            node.addChild(glyph); world.addChild(node)
            fireCellNodes.append(node)
        }
        refillPedestal.zPosition = 6
        box(refillPedestal, x: 0, y: 4, w: 50, h: 8, radius: 4, fill: 0xF3B76B)
        refillGauge.removeFromParent()
        refillGauge.position.y = 36
        refillGauge.fillColor = color(0x442B39)
        refillGauge.strokeColor = color(0xFFDA98)
        refillGauge.lineWidth = 3
        refillPedestal.addChild(refillGauge)
        let glyph = SKLabelNode(text: "♨")
        glyph.fontSize = 22; glyph.fontColor = color(0xFFF0AB)
        glyph.verticalAlignmentMode = .center
        glyph.position.y = 36
        glyph.zPosition = 1
        refillPedestal.addChild(glyph)
        world.addChild(refillPedestal)
    }

    private func renderCombat(time: TimeInterval) {
        for (index, enemy) in game.level.enemies.enumerated() where enemyNodes.indices.contains(index) {
            let toy = enemyNodes[index]
            toy.isHidden = game.disabledEnemies.contains(index)
            toy.position = worldPoint(enemy.position(at: game.elapsed))
            if enemySignals.indices.contains(index) {
                enemySignals[index].text = enemy.kind == .spring && enemy.winding(at: game.elapsed) ? "↑" : "!"
                enemySignals[index].alpha = enemy.winding(at: game.elapsed) ? 1 : 0.55
            }
        }
        for (index,cell) in fireCellNodes.enumerated() {
            cell.isHidden = game.collectedFirePickupIndices.contains(index)
            cell.setScale(1 + CGFloat(sin(time * 4))*0.08)
        }
        if let point = game.requiredFireRefillPoint {
            refillPedestal.position = worldPoint(point)
            refillPedestal.isHidden = game.fireAmmo > 0
            refillGauge.fillColor = color(0xF18D49).withAlphaComponent(
                CGFloat(0.25 + 0.75 * min(1,game.currentFireRefillProgress / Adventure.fireRefillDuration)))
        } else { refillPedestal.isHidden = true }
        let state = (ammo: game.fireAmmo, enemies: stageEnemiesDefeated)
        if lastCombatHUD?.ammo != state.ammo || lastCombatHUD?.enemies != state.enemies {
            lastCombatHUD = state
            hud?.updateCombatHUD(ammo: state.ammo,enemies: state.enemies)
        }
    }

    private func showDisabledToy(_ event: EnemyDisableEvent) {
        let point = worldPoint(event.position)
        if event.cause == .stomp {
            feedback.stomp(at: point)
            playCue(.stomp)
        } else {
            feedback.pickup(at: CGPoint(x: point.x, y: point.y + 18), reward: .crystal)
            playCue(.combo)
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
        if drop.brokenUsing == .stomp {
            feedback.stomp(at: worldPoint(drop.position))
            playCue(.stomp)
        } else { feedback.pickup(at: worldPoint(drop.position), reward: .crystal) }
        let marker = SKNode()
        marker.position = worldPoint(drop.position)
        marker.zPosition = 6
        disk(marker, x: 0, y: 0, radius: 13, fill: drop.reward == .shield ? 0x85C9FD : drop.reward == .ember ? 0xF4B36A : 0xB6E487)
        let glyph = SKLabelNode(text: drop.reward == .shield ? "◈" : drop.reward == .ember ? "♨" : "↑")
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
        // Three original toy carriages wait in the depot.
        for i in 0..<3 {
            let x = CGFloat(-24 + i * 27)
            box(booth, x: x, y: 33, w: 23, h: 27, radius: 4, fill: [UInt32(0xB87970), 0x83AB95, 0xD0AD69][i], z: 3)
            box(booth, x: x, y: 39, w: 13, h: 10, radius: 2, fill: 0xFBE0A2, z: 4)
            disk(booth, x: x - 7, y: 17, radius: 4, fill: 0x29394F, z: 4)
            disk(booth, x: x + 7, y: 17, radius: 4, fill: 0x29394F, z: 4)
        }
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

    private func addGuidance() {
        guidance.zPosition = 10
        let badge = disk(guidance, x: 0, y: 0, radius: 22, fill: 0x172C40)
        badge.strokeColor = color(0xFFE19A)
        badge.lineWidth = 2.5
        guidanceGlyph.removeFromParent()
        guidanceGlyph.fontSize = 24
        guidanceGlyph.fontColor = color(0xFFE19A)
        guidanceGlyph.verticalAlignmentMode = .center
        guidanceGlyph.zPosition = 1
        guidance.addChild(guidanceGlyph)
        world.addChild(guidance)
        exitStatus.position = CGPoint(x: CGFloat(game.level.destination.x + 58),
                                      y: CGFloat(game.level.destination.y + 95))
        exitStatus.fontSize = 33
        exitStatus.fontColor = color(0xFFE19A)
        exitStatus.zPosition = 5
        world.addChild(exitStatus)
    }

    private func updateGuidance(left: CGFloat, visibleWidth: CGFloat, time: TimeInterval) {
        var target = game.level.destination
        var glyph = "→"
        var ready = true
        if roomObjective.isBridgeRepair {
            switch game.phase {
            case .intro, .findButton: target = game.level.button; glyph = "↓"; ready = false
            case .findPlank: target = game.level.plank; glyph = "↓"; ready = false
            case .repairBridge: target = game.level.repair; glyph = "⚒"; ready = false
            default: break
            }
        } else if roomObjective.isCargo,
                  let index = roomObjective.cargoStations.indices.first(where: { !game.cargoCompleted.contains($0) }) {
            target = game.cargoPositions[index]
            glyph = game.activeHero == .rex ? (target.x < roomObjective.cargoStations[index].plate.x ? "→" : "←") : "R↔"
            ready = false
        } else if let gate = roomObjective.relayGates.dropFirst(game.completedTargets).first {
            target = gate.position
            glyph = game.activeHero != gate.hero ? "↔" : (gate.requiresFlame ? "♨" : "↓")
            ready = false
        } else if game.targets.indices.contains(game.completedTargets) {
            target = game.targets[game.completedTargets]; glyph = "↓"; ready = false
        } else if case .ferry = roomObjective, !game.rodeMovingSupport,
                  let ferry = game.level.movingTerrain.first {
            let p = ferry.platform(at: game.elapsed)
            target = Position((p.x0 + p.x1) / 2, p.y)
            glyph = "↑"; ready = false
        }
        if !requiredFireTargets.isEmpty && !isRequiredLampLit,
           let lamp = fire.targets.first(where: { requiredFireTargets.contains($0.id) && !fire.isResolved($0.id) }) {
            target = lamp.center; glyph = "♨"; ready = false
        }
        if game.fireAmmo == 0, let refill = game.requiredFireRefillPoint {
            target = refill; glyph = "♨"; ready = false
        }
        let targetX = CGFloat(target.x)
        let inset: CGFloat = 35
        let nearX = min(max(targetX, left + inset), left + visibleWidth - inset)
        guidance.position = CGPoint(x: nearX, y: max(100, min(CGFloat(target.y) + 92, CGFloat(game.position.y) + 155)))
        if targetX < left + inset { glyph = "←" }
        if targetX > left + visibleWidth - inset { glyph = "→" }
        guidanceGlyph.text = glyph
        guidance.alpha = game.phase == .lost || game.phase == .finished ? 0 : 1
        exitStatus.text = ready ? "✓" : "×"
        exitStatus.fontColor = color(ready ? 0xADFFCB : 0xFFD0A2)
        guidance.setScale(1 + CGFloat(sin(time * 3.1)) * 0.045)
    }

    private func showMilestoneUse(_ milestone: StoryMilestone) {
        feedback.pickup(at: CGPoint(x: CGFloat(game.position.x), y: CGFloat(game.position.y + 30)),
                        reward: milestone == .emberGuard ? .shield : .ability)
        let badge = SKNode()
        badge.position = CGPoint(x: CGFloat(game.position.x), y: CGFloat(game.position.y + 86))
        badge.zPosition = 12
        let halo = disk(badge, x: 0, y: 0, radius: 24, fill: 0x241E50)
        halo.strokeColor = color(0xDAC5FF)
        halo.lineWidth = 2.5
        let glyph = SKLabelNode(text: milestone.glyph)
        glyph.fontName = "HelveticaNeue-Bold"
        glyph.fontSize = 29
        glyph.verticalAlignmentMode = .center
        glyph.fontColor = color(0xFFE9A8)
        glyph.zPosition = 2
        badge.addChild(glyph)
        world.addChild(badge)
        badge.run(.sequence([.group([.moveBy(x: 0, y: 44, duration: 0.65), .fadeOut(withDuration: 0.65)]),
                              .removeFromParent()]))
    }

    private func showMoonTrail(from source: CGPoint) {
        let spark = disk(world, x: source.x, y: source.y, radius: 6, fill: 0xFFF0BC, z: 8)
        let hero = CGPoint(x: CGFloat(game.position.x), y: CGFloat(game.position.y + 26))
        spark.run(.sequence([.group([.move(to: hero, duration: 0.20), .fadeOut(withDuration: 0.20)]),
                              .removeFromParent()]))
    }

    private func showCharge(_ reward: StoryPowerReward) {
        feedback.pickup(at: CGPoint(x: CGFloat(game.position.x), y: CGFloat(game.position.y + 30)),
                        reward: reward == .shield ? .shield : reward == .ember ? .crystal : .ability)
        playCue(reward == .ember ? .recharge : .upgrade)
        let indicator = SKNode()
        indicator.position = CGPoint(x: CGFloat(game.position.x), y: CGFloat(game.position.y + 95))
        indicator.zPosition = 12
        disk(indicator, x: 0, y: 0, radius: 22, fill: reward == .shield ? 0x85C9FD : reward == .ember ? 0xF4B36A : 0xB6E487)
        let mark = SKLabelNode(text: reward == .shield ? "◈" : reward == .ember ? "♨" : "↑")
        mark.fontSize = 28
        mark.verticalAlignmentMode = .center
        mark.fontColor = color(0x172D46)
        indicator.addChild(mark)
        world.addChild(indicator)
        indicator.run(.sequence([.group([.moveBy(x: 0, y: 45, duration: 0.8), .fadeOut(withDuration: 0.8)]), .removeFromParent()]))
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
        for (index, point) in game.targets.enumerated() {
            let marker = SKNode()
            marker.position = worldPoint(point)
            marker.zPosition = 4
            switch roomObjective {
            case .cargo:
                box(marker, x: 0, y: 4, w: 54, h: 8, radius: 4, fill: cargoColor(index))
                let number = SKLabelNode(text: (index + 1).formatted())
                number.fontName = "HelveticaNeue-Bold"
                number.fontSize = 19
                number.fontColor = color(cargoColor(index))
                number.position.y = 46
                number.zPosition = 2
                marker.addChild(number)
            case .relay(let gates), .guardian(let gates, _):
                let hero = gates[index].hero
                let markerColor: UInt32 = hero == .rex ? 0xD9EC8F : 0xFFD099
                box(marker, x: 0, y: 23, w: 40, h: 42, radius: 9, fill: markerColor)
                let icon = SKSpriteNode(texture: SKTexture(imageNamed: hero == .rex ? "Rex" : "Teddy"))
                icon.size = CGSize(width: 33, height: 33)
                icon.position.y = 25
                icon.zPosition = 1
                marker.addChild(icon)
                let operation = SKLabelNode(text: gates[index].requiresFlame ? "♨" : "↓")
                operation.fontName = "HelveticaNeue-Bold"
                operation.fontSize = 20
                operation.position.y = 50
                operation.fontColor = color(0xFFE19A)
                marker.addChild(operation)
                disk(marker, x: 0, y: 2, radius: 5, fill: 0x543B45)
            case .switches:
                // A high-contrast handle with distinct silhouette, not color alone.
                box(marker, x: 0, y: 21, w: 12, h: 42, radius: 5, fill: 0xA191B5)
                box(marker, x: 2, y: 37, w: 32, h: 12, radius: 6, fill: 0xF6D074).zRotation = .pi / 7
                disk(marker, x: 0, y: 16, radius: 5, fill: 0x6C526E)
            default:
                box(marker, x: 0, y: 22, w: 19, h: 19, radius: 3, fill: 0xF8CD66).zRotation = .pi / 4
                disk(marker, x: 0, y: 22, radius: 4, fill: 0x653A62)
            }
            let sequence = SKLabelNode(text: (index + 1).formatted())
            sequence.fontName = "HelveticaNeue-Bold"
            sequence.fontSize = 14
            sequence.fontColor = color(0xFFF0B1)
            sequence.position = CGPoint(x: -23, y: 12)
            sequence.zPosition = 3
            marker.addChild(sequence)
            world.addChild(marker)
            objectiveNodes.append(marker)
        }
    }
}
