import SpriteKit
import UIKit
import RexGameCore

final class AdventureViewController: UIViewController, AdventureSceneHUD, PauseableGame {
    private let canvas = SKView()
    private let scene = AdventureScene()
    private let gamepad = GameControllerInput()
    private var stage: StoryStage
    private let progressStore: StoryProgressStore
    private let checkpointStore = ChapterCheckpointStore()
    private var currentPhase: Phase = .intro
    private var gamePaused = false
    private let narration = UILabel()
    private let runCounters = UILabel()
    private let starResult = UILabel()
    private let resultMetrics = UILabel()
    private let resultAction = UIButton(type: .system)
    private let panelActions = UIStackView()
    private var resultActionHandler: (() -> Void)?
    private var hasAirJump = false
    private var hasShield = false
    private var lastCounters = (buttons: 0, seconds: 0)
    private var lastCombat = (ammo: Adventure.initialFireAmmo, enemies: 0)
    private var activeHero: RelayHero = .rex
    private let panel = UIStackView()
    private let titleLabel = UILabel()
    private let prompt = UILabel()
    private let primary = UIButton(type: .system)
    private let controls = UIStackView()
    private let actionGroup = UIStackView()
    private var relaySwapButton: UIButton?
    private var fireButton: UIButton?
    private var primaryAction: (() -> Void)?
    private var securedResult: (id: StoryStageID, result: StoryStageResult, abilities: [StoryMilestone])?

    init(stage: StoryStage, progressStore: StoryProgressStore) {
        self.stage = stage
        self.progressStore = progressStore
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.08, green: 0.12, blue: 0.20, alpha: 1)
        canvas.translatesAutoresizingMaskIntoConstraints = false
        canvas.preferredFramesPerSecond = 60
        canvas.ignoresSiblingOrder = true
        view.addSubview(canvas)
        NSLayoutConstraint.activate([
            canvas.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            canvas.topAnchor.constraint(equalTo: view.topAnchor),
            canvas.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        scene.scaleMode = .resizeFill
        scene.configure(stage: stage, checkpoint: checkpointStore.load(for: stage.id), progress: progressStore.load())
        scene.hud = self
        makeHUD()
        canvas.presentScene(scene)
        show(phase: .intro)
        if let save = scene.safeCheckpoint() { checkpointChanged(save) }
    }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var canBecomeFirstResponder: Bool { true }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        becomeFirstResponder()
        gamepad.onKey = { [weak self] key, pressed in self?.controllerInput(key, pressed: pressed) }
        gamepad.onConnection = { [weak self] connected in
            guard let self, !connected else { return }
            self.scene.clearControllerInput()
            (self.parent as? PlayModeContainer)?.pauseFromController()
        }
        gamepad.start()
    }

    override func viewWillDisappear(_ animated: Bool) {
        gamepad.stop()
        scene.clearControllerInput()
        super.viewWillDisappear(animated)
    }

    private func controllerInput(_ key: GameControllerInput.Key, pressed: Bool) {
        if key == .pause {
            if pressed { (parent as? PlayModeContainer)?.togglePauseFromController() }
            return
        }
        if gamePaused { scene.clearControllerInput(); return }
        if !panel.isHidden {
            if key == .jump && pressed { primaryTapped() }
            scene.clearControllerInput()
            return
        }
        let action: AdventureScene.Action
        switch key {
        case .left: action = .left
        case .right: action = .right
        case .jump: action = .jump
        case .interact: action = .interact
        case .fire: action = .fire
        case .swap: action = .swapHero
        case .pause: return
        }
        scene.setController(action, pressed: pressed)
    }

    private func makeHUD() {
        let guide = view.safeAreaLayoutGuide
        narration.translatesAutoresizingMaskIntoConstraints = false
        narration.textAlignment = .center
        narration.textColor = .white
        narration.font = .preferredFont(forTextStyle: .headline)
        narration.adjustsFontForContentSizeCategory = true
        narration.adjustsFontSizeToFitWidth = true
        narration.minimumScaleFactor = 0.65
        narration.numberOfLines = 2
        narration.layer.cornerRadius = 14
        narration.layer.masksToBounds = true
        narration.backgroundColor = UIColor(white: 0.04, alpha: 0.78)
        view.addSubview(narration)

        runCounters.translatesAutoresizingMaskIntoConstraints = false
        runCounters.isAccessibilityElement = true
        runCounters.accessibilityIdentifier = "game.hud"
        narration.isAccessibilityElement = true
        narration.accessibilityIdentifier = "game.narration"
        runCounters.font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        runCounters.textAlignment = .center
        runCounters.textColor = UIColor(red: 1, green: 0.86, blue: 0.54, alpha: 1)
        runCounters.numberOfLines = 2
        runCounters.adjustsFontSizeToFitWidth = true
        runCounters.minimumScaleFactor = 0.72
        runCounters.backgroundColor = UIColor(white: 0.04, alpha: 0.82)
        runCounters.layer.cornerRadius = 12
        runCounters.layer.masksToBounds = true
        view.addSubview(runCounters)

        controls.translatesAutoresizingMaskIntoConstraints = false
        controls.axis = .horizontal
        // Preserve the same spatial controls in every language; labels follow the system RTL direction.
        controls.semanticContentAttribute = .forceLeftToRight
        controls.spacing = 12
        let moveGroup = UIStackView(arrangedSubviews: [
            control("◀", label: L("control.left"), action: .left),
            control("▶", label: L("control.right"), action: .right)
        ])
        moveGroup.spacing = 12
        actionGroup.spacing = 8
        actionGroup.addArrangedSubview(control(L("control.repair"), label: L("control.repair.label"), action: .interact))
        actionGroup.addArrangedSubview(control("↑", label: L("control.jump"), action: .jump))
        let fire = control("♨", label: L("story.combat.fire"), action: .fire)
        fireButton = fire
        actionGroup.addArrangedSubview(fire)
        let swap = control("⇄", label: L("story.room.relay.swap"), action: .swapHero)
        swap.isHidden = true
        relaySwapButton = swap
        actionGroup.addArrangedSubview(swap)
        [moveGroup, UIView(), actionGroup].forEach { controls.addArrangedSubview($0) }
        view.addSubview(controls)

        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.axis = .vertical
        panel.alignment = .center
        panel.spacing = 12
        panel.isLayoutMarginsRelativeArrangement = true
        panel.layoutMargins = UIEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
        panel.backgroundColor = UIColor(red: 0.08, green: 0.12, blue: 0.20, alpha: 0.96)
        panel.layer.cornerRadius = 20
        panel.layer.borderWidth = 2
        panel.layer.borderColor = UIColor(red: 0.99, green: 0.74, blue: 0.40, alpha: 1).cgColor
        titleLabel.font = .preferredFont(forTextStyle: .title2).withTraits(.traitBold)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 2
        titleLabel.accessibilityTraits.insert(.header)
        prompt.font = .preferredFont(forTextStyle: .body)
        prompt.textColor = UIColor(white: 0.92, alpha: 1)
        prompt.textAlignment = .center
        prompt.numberOfLines = 0
        primary.accessibilityIdentifier = "game.primary"
        primary.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        primary.setTitleColor(.black, for: .normal)
        primary.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        primary.backgroundColor = UIColor(red: 0.99, green: 0.74, blue: 0.40, alpha: 1)
        primary.contentEdgeInsets = UIEdgeInsets(top: 6, left: 18, bottom: 6, right: 18)
        primary.layer.cornerRadius = 12
        primary.addTarget(self, action: #selector(primaryTapped), for: .touchUpInside)
        starResult.font = .systemFont(ofSize: 28, weight: .bold)
        starResult.textColor = UIColor(red: 1, green: 0.79, blue: 0.37, alpha: 1)
        starResult.textAlignment = .center
        starResult.isAccessibilityElement = true
        resultMetrics.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        resultMetrics.textColor = UIColor(white: 0.96, alpha: 1)
        resultMetrics.textAlignment = .center
        resultMetrics.numberOfLines = 2
        ModeSelectionViewController.configure(resultAction, title: L("finished.replay"))
        resultAction.addTarget(self, action: #selector(resultTapped), for: .touchUpInside)
        panelActions.axis = .horizontal
        panelActions.spacing = 8
        [primary, resultAction].forEach { panelActions.addArrangedSubview($0) }
        [titleLabel, starResult, resultMetrics, prompt, panelActions].forEach { panel.addArrangedSubview($0) }
        view.addSubview(panel)

        NSLayoutConstraint.activate([
            narration.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 70),
            narration.trailingAnchor.constraint(equalTo: runCounters.leadingAnchor, constant: -8),
            runCounters.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -10),
            runCounters.topAnchor.constraint(equalTo: guide.topAnchor, constant: 9),
            runCounters.widthAnchor.constraint(equalToConstant: 184),
            runCounters.heightAnchor.constraint(equalToConstant: 47),
            narration.topAnchor.constraint(equalTo: guide.topAnchor, constant: 9),
            narration.widthAnchor.constraint(lessThanOrEqualTo: guide.widthAnchor, constant: -32),
            narration.heightAnchor.constraint(greaterThanOrEqualToConstant: 36),
            controls.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 14),
            controls.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -14),
            controls.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -10),
            panel.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            panel.centerYAnchor.constraint(equalTo: guide.centerYAnchor),
            panel.leadingAnchor.constraint(greaterThanOrEqualTo: guide.leadingAnchor, constant: 16),
            panel.trailingAnchor.constraint(lessThanOrEqualTo: guide.trailingAnchor, constant: -16),
            panel.widthAnchor.constraint(lessThanOrEqualToConstant: 480)
        ])
    }

    private func control(_ title: String, label: String, action: AdventureScene.Action) -> UIButton {
        let button = GameButton(type: .custom)
        button.accessibilityIdentifier = "game.control.\(String(describing: action))"
        if action == .fire {
            button.setImage(UIImage(systemName: "flame.fill"), for: .normal)
            button.tintColor = UIColor(red: 1, green: 0.62, blue: 0.32, alpha: 1)
        } else {
            button.setTitle(title, for: .normal)
        }
        button.accessibilityLabel = label
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 20, weight: .bold)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.56
        button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 4)
        button.backgroundColor = UIColor(red: 0.12, green: 0.19, blue: 0.28, alpha: 0.93)
        button.layer.cornerRadius = 16
        button.layer.borderColor = UIColor(white: 1, alpha: 0.45).cgColor
        button.layer.borderWidth = 1.5
        button.widthAnchor.constraint(equalToConstant: 56).isActive = true
        button.heightAnchor.constraint(equalToConstant: 54).isActive = true
        button.onChange = { [weak self] held in self?.scene.set(action, pressed: held) }
        button.onAccessibilityPick = { [weak self] in self?.scene.tap(action) }
        return button
    }

    func show(phase: Phase) {
        currentPhase = phase
        if scene.roomObjective.isBridgeRepair { activeHero = .rex }
        narration.isHidden = false
        runCounters.isHidden = false
        controls.isHidden = false
        relaySwapButton?.isHidden = !scene.canSwapHero
        fireButton?.isHidden = scene.roomObjective.isCargo
        fireButton?.isEnabled = activeHero == .rex && scene.fireAmmo > 0
        fireButton?.alpha = fireButton?.isEnabled == true ? 1 : 0.38
        panel.isHidden = true
        if phase == .intro || phase == .lost || phase == .finished { gamepad.discardHeldInput() }
        if let interact = actionGroup.arrangedSubviews.first as? UIButton {
            interact.isHidden = phase != .repairBridge || scene.roomObjective.isCargo
            let title = L(scene.roomObjective.interactionTitleKey ?? stage.objective.interactionTitleKey)
            interact.setTitle(title, for: .normal)
            interact.accessibilityLabel = title
        }
        switch phase {
        case .intro:
            if scene.resumeLossReasonKey != nil || scene.resumedExhaustedChapter {
                let reason = scene.resumeLossReasonKey.map(L)
                let reset = scene.resumedExhaustedChapter
                let next = reset ? L("story.hearts.exhausted") :
                    String.localizedStringWithFormat(L("story.hearts.retry"),scene.remainingHearts.formatted())
                let whereText = String.localizedStringWithFormat(L("story.route.resumeRoom"),
                    scene.roomNumber.formatted(),scene.roomCount.formatted())
                let detail = ([reason,next,whereText].compactMap { $0 }).joined(separator:"\n\n")
                showPanel(L("story.route.checkpoint"),detail,L("story.room.continue")) { [weak self] in
                    self?.scene.begin()
                }
                return
            }
            if scene.isTeddyRescueBeat && scene.roomNumber > 1 {
                let key = scene.isFinalRescueRoom ? "story.final.rescue" : "story.forest.rescue"
                showPanel(L(key + ".title"), L(key + ".body"), L("story.room.continue")) { [weak self] in
                    self?.scene.begin()
                }
                return
            }
            if scene.roomNumber > 1 {
                // Rooms are checkpoints inside a chapter, not separate menus.
                roomHint(scene.roomObjective.hintKey ?? "hint.button")
                scene.begin()
                return
            }
            let first = stage.id == StoryCampaign.first.id
            let chapter = String.localizedStringWithFormat(L("story.level"), stage.id.number.formatted())
                + " • " + L(stage.titleKey)
            let story = first ? L("intro.body") : L(stage.titleKey + ".intro")
            let tactic = scene.roomObjective.hintKey.map(L)
            showPanel(first ? L("intro.title") : chapter,
                      story + (tactic.map { "\n\n" + $0 } ?? ""), L("intro.start")) { [weak self] in self?.scene.begin() }
        case .findButton: roomHint(scene.roomObjective.hintKey ?? "hint.button")
        case .findPlank: roomHint("hint.plank")
        case .repairBridge: roomHint(scene.roomObjective.hintKey ?? stage.objective.interactionHintKey)
        case .escape: roomHint("story.chase.hint")
        case .lost:
            let exhausted = scene.remainingHearts == 0
            let details = exhausted ? L("story.hearts.exhausted")
                : String.localizedStringWithFormat(L("story.hearts.retry"), scene.remainingHearts.formatted())
            let location = exhausted ? "" : "\n" + String.localizedStringWithFormat(L("story.route.resumeRoom"),
                scene.roomNumber.formatted(),scene.roomCount.formatted())
            showPanel(L("lost.title"), L(scene.lossReasonKey) + "\n\n" + details + location,
                      exhausted ? L("pause.restart") : L("lost.retry")) { [weak self] in
                self?.scene.restart()
            }
        case .finished:
            checkpointStore.clear(for: stage.id)
            let rules = stage.ratingRules
            let result = rules.rate(activeTime: scene.stageActiveTime, buttonsCollected: scene.stageButtonsCollected)
            guard result.stars > 0 else {
                let goal = String.localizedStringWithFormat(L("story.score.minimum"), rules.minimumButtonsForOneStar.formatted())
                showPanel(L("story.score.notPassed"), goal, L("lost.retry")) { [weak self] in self?.restartCurrentGame() }
                showResult(result)
                return
            }

            if securedResult?.id != stage.id || securedResult?.result != result {
                secureStageCompletion(stage:stage,result:result)
            }
            let progress = progressStore.load()
            let newAbilities = securedResult?.abilities ?? []
            let earnedText = newAbilities.map { ability in
                ability.glyph + " " + L("story.milestone.unlocked") + ": " + L(ability.titleKey) + "\n" + L(ability.detailKey)
            }
            let missingText = StoryMilestone.allCases.filter { $0.earnedAfter == stage.id && !$0.unlocked(in: progress) }.map { ability in
                String.localizedStringWithFormat(L("story.milestone.notYet"), L(ability.titleKey), ability.requiredStars.formatted())
            }
            let story = stage.completionStoryKey.map(L) ?? L("story.unlocked")
            let detail = ([story] + earnedText + missingText).joined(separator: "\n\n")
            if let next = StoryCampaign.next(after: stage.id), progress.isUnlocked(next.id) {
                showPanel(L("story.cleared"), detail, L("story.next")) { [weak self] in
                    self?.play(next)
                }
                resultActionHandler = { [weak self] in self?.restartCurrentGame() }
                resultAction.isHidden = false
            } else if stage.isFinale {
                showPanel(L("story.complete"), stage.completionStoryKey.map(L) ?? L("finished.body"), L("finished.replay")) { [weak self] in
                    self?.restartCurrentGame()
                }
            } else {
                showPanel(L("story.cleared"), stage.completionStoryKey.map(L) ?? "", L("finished.replay")) { [weak self] in
                    self?.restartCurrentGame()
                }
            }
            showResult(result)
            if !gamePaused { GameAudio.shared.play(newAbilities.isEmpty ? .completed : .upgrade) }
        }
    }

    private func play(_ next: StoryStage) {
        securedResult = nil
        stage = next
        scene.configure(stage: next, checkpoint: checkpointStore.load(for: next.id), progress: progressStore.load())
        if let save = scene.safeCheckpoint() { checkpointChanged(save) }
        show(phase: .intro)
    }

    private func timeString(_ seconds: Int) -> String {
        "\((seconds / 60).formatted(.number.grouping(.never))):\((seconds % 60).formatted(.number.precision(.integerLength(2))))"
    }

    func updateRelayHUD(hero: RelayHero, expected: RelayHero?) {
        relaySwapButton?.setTitle(hero == .rex ? "R ⇄ T" : "T ⇄ R", for: .normal)
        relaySwapButton?.accessibilityValue = hero == .rex ? "Rex" : "Teddy"
        activeHero = hero
        fireButton?.isEnabled = hero == .rex && scene.fireAmmo > 0
        fireButton?.alpha = fireButton?.isEnabled == true ? 1 : 0.38
        guard scene.roomObjective.isRelay else { return }
        if let expected {
            hint(roomLabel() + " • " + L(scene.roomObjective.hintKey ?? "story.room.relay.hint") + " • " + (expected == .rex ? "Rex" : "Teddy"))
        } else {
            hint(roomLabel() + " • " + L("story.room.relay.complete"))
        }
    }

    func updateRunHUD(buttons: Int, seconds: Int) {
        lastCounters = (buttons, seconds)
        let count = stage.ratingRules.totalButtons
        let power = (hasAirJump ? " ↑" : "") + (hasShield ? " ◈" : "")
        let hearts = String(repeating: "♥", count: scene.remainingHearts)
            + String(repeating: "♡", count: ChapterHearts.maximum - scene.remainingHearts)
        let reserves = scene.availableMilestoneReserves
        let reserveIcons = reserves.map(\.glyph).joined()
        let ammo = String.localizedStringWithFormat(L("story.combat.ammo"), scene.fireAmmo.formatted(), scene.fireAmmoCapacity.formatted())
        let foes = String.localizedStringWithFormat(L("story.combat.enemyCount"), scene.stageEnemiesDefeated.formatted())
        runCounters.text = hearts + "  ◉ \(buttons.formatted())/\(count.formatted())   \(timeString(seconds))" + power
            + (reserveIcons.isEmpty ? "" : " " + reserveIcons)
            + "\n♨ " + scene.fireAmmo.formatted() + "/" + scene.fireAmmoCapacity.formatted()
            + "   ⚙ " + scene.stageEnemiesDefeated.formatted()
        runCounters.accessibilityLabel = String.localizedStringWithFormat(L("story.hearts.count"), scene.remainingHearts.formatted())
            + " • " + runSummary(buttons: buttons, seconds: seconds)
            + (reserves.isEmpty ? "" : " • " + reserves.map { L($0.titleKey) }.joined(separator: ", "))
            + " • " + ammo + " • " + foes
    }

    func updateCombatHUD(ammo: Int, enemies: Int) {
        lastCombat = (ammo,enemies)
        fireButton?.accessibilityValue = "\(ammo)/\(scene.fireAmmoCapacity)"
        fireButton?.isEnabled = activeHero == .rex && ammo > 0
        fireButton?.alpha = fireButton?.isEnabled == true ? 1 : 0.38
        updateRunHUD(buttons:lastCounters.buttons,seconds:lastCounters.seconds)
        if ammo == 0 && scene.hasMandatoryFireRefill && currentPhase != .intro && currentPhase != .lost && currentPhase != .finished {
            roomHint(scene.roomObjective.hintKey ?? stage.objective.interactionHintKey)
        }
    }

    func secureStageCompletion(stage: StoryStage, result: StoryStageResult) {
        guard securedResult?.id != stage.id || securedResult?.result != result else { return }
        var progress = progressStore.load()
        let previous = progress.earnedAbilities
        if result.stars > 0, progress.record(result,for:stage.id) { progressStore.save(progress) }
        checkpointStore.clear(for:stage.id)
        scene.setCampaignProgress(progress)
        securedResult=(stage.id,result,StoryMilestone.allCases.filter {
            progress.earnedAbilities.contains($0) && !previous.contains($0)
        })
    }

    func checkpointChanged(_ checkpoint: ChapterCheckpoint) {
        checkpointStore.save(checkpoint)
        updateRunHUD(buttons: scene.stageButtonsCollected, seconds: Int(scene.stageActiveTime))
    }

    func updatePowerHUD(airJump: Bool, shield: Bool) {
        hasAirJump = airJump
        hasShield = shield
        updateRunHUD(buttons: lastCounters.buttons, seconds: lastCounters.seconds)
    }

    func didLightRoomLamp() {
        roomHint(scene.roomObjective.hintKey ?? stage.objective.interactionHintKey)
    }

    private func runSummary(buttons: Int, seconds: Int) -> String {
        String.localizedStringWithFormat(L("story.score.metrics"), buttons.formatted(),
                                          stage.ratingRules.totalButtons.formatted(), timeString(seconds))
    }

    private func showResult(_ result: StoryStageResult) {
        starResult.text = Self.starsText(result.stars)
        starResult.accessibilityLabel = String.localizedStringWithFormat(L("story.score.stars"), result.stars.formatted())
        let goalSeconds = Int(stage.ratingRules.threeStarTimeLimit.rounded(.down))
        resultMetrics.text = runSummary(buttons: result.buttonsCollected, seconds: Int(result.activeTime))
            + "\n★★★ ≤ " + timeString(goalSeconds) + " · ◉ " + stage.ratingRules.totalButtons.formatted()
            + (scene.stageEnemiesDefeated > 0 ? " · ⚙ " + scene.stageEnemiesDefeated.formatted() : "")
        starResult.isHidden = false
        resultMetrics.isHidden = false
    }

    static func starsText(_ stars: Int) -> String {
        let filled = min(3, max(0, stars))
        return String(repeating: "★", count: filled) + String(repeating: "☆", count: 3 - filled)
    }

    @objc private func resultTapped() {
        guard !gamePaused else { return }
        resultActionHandler?()
    }

    private func roomLabel() -> String {
        String.localizedStringWithFormat(L("story.room.number"), scene.roomNumber.formatted(), scene.roomCount.formatted())
    }

    private func roomHint(_ key: String) {
        let message = L(key)
        let shortHint: String
        if scene.fireAmmo == 0 && scene.hasMandatoryFireRefill {
            shortHint = L("story.combat.refill")
        } else if scene.hasRequiredLamp && !scene.isRequiredLampLit {
            shortHint = L("story.fire.hint")
        } else if scene.hasToyEnemies {
            shortHint = message + " • " + L("story.combat.stomp")
        } else {
            shortHint = message
        }
        hint(scene.roomCount > 1 ? roomLabel() + " • " + shortHint : shortHint)
    }

    private func hint(_ value: String) {
        narration.text = "  " + value + "  "
        narration.accessibilityLabel = value.trimmingCharacters(in: .whitespaces)
    }

    private func showPanel(_ title: String, _ details: String, _ button: String, action: @escaping () -> Void) {
        controls.isHidden = true
        narration.isHidden = true
        runCounters.isHidden = true
        starResult.isHidden = true
        resultMetrics.isHidden = true
        resultAction.isHidden = true
        resultActionHandler = nil
        panel.isHidden = false
        titleLabel.text = title
        prompt.text = details
        primary.setTitle(button, for: .normal)
        primaryAction = action
    }

    @objc private func primaryTapped() {
        guard !gamePaused else { return }
        primaryAction?()
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if !keyActions(presses, pressed: true) { super.pressesBegan(presses, with: event) }
    }
    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if !keyActions(presses, pressed: false) { super.pressesEnded(presses, with: event) }
    }
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if !keyActions(presses, pressed: false) { super.pressesCancelled(presses, with: event) }
    }

    var needsRestartConfirmation: Bool {
        currentPhase != .intro && currentPhase != .finished && currentPhase != .lost
    }

    func setGamePaused(_ paused: Bool) {
        gamePaused = paused
        gamepad.discardHeldInput()
        scene.suspendForMenu(paused)
        if paused, let save = scene.safeCheckpoint() { checkpointChanged(save) }
    }

    func restartCurrentGame() {
        securedResult = nil
        scene.reset()
    }

    private func keyActions(_ presses: Set<UIPress>, pressed: Bool) -> Bool {
        guard !gamePaused else { return true }
        var handled = false
        for press in presses {
            guard let key = press.key?.keyCode else { continue }
            switch key {
            case .keyboardLeftArrow, .keyboardA: scene.set(.left, pressed: pressed)
            case .keyboardRightArrow, .keyboardD: scene.set(.right, pressed: pressed)
            case .keyboardSpacebar, .keyboardUpArrow, .keyboardW: scene.set(.jump, pressed: pressed)
            case .keyboardE: scene.set(.interact, pressed: pressed)
            case .keyboardF: scene.set(.fire, pressed: pressed)
            case .keyboardQ: scene.set(.swapHero, pressed: pressed)
            case .keyboardReturnOrEnter where pressed && !panel.isHidden: primaryTapped()
            default: continue
            }
            handled = true
        }
        return handled
    }
}

private final class GameButton: UIButton {
    var onChange: ((Bool) -> Void)?
    var onAccessibilityPick: (() -> Void)?

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard super.beginTracking(touch, with: event) else { return false }
        onChange?(true)
        return true
    }
    override func cancelTracking(with event: UIEvent?) {
        super.cancelTracking(with: event)
        onChange?(false)
    }
    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        super.endTracking(touch, with: event)
        onChange?(false)
    }
    override func accessibilityActivate() -> Bool {
        onAccessibilityPick?()
        return true
    }
}

private extension UIFont {
    func withTraits(_ traits: UIFontDescriptor.SymbolicTraits) -> UIFont {
        guard let changed = fontDescriptor.withSymbolicTraits(traits) else { return self }
        return UIFont(descriptor: changed, size: 0)
    }
}
