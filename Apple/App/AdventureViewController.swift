import SpriteKit
import UIKit
import RexGameCore

final class AdventureViewController: UIViewController, AdventureSceneHUD, PauseableGame {
    private let canvas = SKView()
    private let scene = AdventureScene()
    private var stage: StoryStage
    private let progressStore: StoryProgressStore
    private let ads: GameBreakAdHost
    private var breakID = UUID()
    private var currentPhase: Phase = .intro
    private var gamePaused = false
    private let narration = UILabel()
    private let panel = UIStackView()
    private let titleLabel = UILabel()
    private let prompt = UILabel()
    private let primary = UIButton(type: .system)
    private let controls = UIStackView()
    private let actionGroup = UIStackView()
    private var primaryAction: (() -> Void)?

    #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
    private var captureRoom: Int?
    private var captureScheduled = false

    func prepareCapture(room: Int) { captureRoom = room }
    #endif


    init(stage: StoryStage, progressStore: StoryProgressStore, ads: GameBreakAdHost) {
        self.stage = stage
        self.progressStore = progressStore
        self.ads = ads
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
        scene.configure(stage: stage)
        #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
        if let captureRoom { scene.prepareCapture(room: captureRoom) }
        #endif
        scene.hud = self
        makeHUD()
        canvas.presentScene(scene)
        show(phase: .intro)
    }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var canBecomeFirstResponder: Bool { true }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        becomeFirstResponder()
        #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
        if captureRoom != nil && !captureScheduled {
            captureScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in self?.primaryTapped() }
        }
        #endif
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
        actionGroup.spacing = 12
        actionGroup.addArrangedSubview(control(L("control.repair"), label: L("control.repair.label"), action: .interact))
        actionGroup.addArrangedSubview(control("↑", label: L("control.jump"), action: .jump))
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
        primary.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        primary.setTitleColor(.black, for: .normal)
        primary.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        primary.backgroundColor = UIColor(red: 0.99, green: 0.74, blue: 0.40, alpha: 1)
        primary.contentEdgeInsets = UIEdgeInsets(top: 6, left: 18, bottom: 6, right: 18)
        primary.layer.cornerRadius = 12
        primary.addTarget(self, action: #selector(primaryTapped), for: .touchUpInside)
        [titleLabel, prompt, primary].forEach { panel.addArrangedSubview($0) }
        view.addSubview(panel)

        NSLayoutConstraint.activate([
            narration.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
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
        button.setTitle(title, for: .normal)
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
        if phase == .findButton && currentPhase != .findButton { breakID = UUID() }
        currentPhase = phase
        narration.isHidden = false
        controls.isHidden = false
        panel.isHidden = true
        if let interact = actionGroup.arrangedSubviews.first as? UIButton {
            interact.isHidden = phase != .repairBridge
            let title = L(scene.roomObjective.interactionTitleKey ?? stage.objective.interactionTitleKey)
            interact.setTitle(title, for: .normal)
            interact.accessibilityLabel = title
        }
        switch phase {
        case .intro:
            if let key = scene.roomObjective.introKey {
                let details = scene.roomObjective.hintKey.map(L) ?? L("story.intro")
                let body = roomLabel() + " • " + details
                showPanel(L(key), body, L("story.room.continue")) { [weak self] in self?.scene.begin() }
                return
            }
            let first = stage.id == StoryCampaign.first.id
            let chapter = String.localizedStringWithFormat(L("story.level"), stage.id.number.formatted())
            showPanel(first ? L("intro.title") : chapter, first ? L("intro.body") : L("story.intro"),
                      L("intro.start")) { [weak self] in self?.scene.begin() }
        case .findButton: roomHint(scene.roomObjective.hintKey ?? "hint.button")
        case .findPlank: roomHint("hint.plank")
        case .repairBridge: roomHint(scene.roomObjective.hintKey ?? stage.objective.interactionHintKey)
        case .escape: roomHint("hint.escape")
        case .lost:
            showPanel(L("lost.title"), L("lost.body"), L("lost.retry")) { [weak self] in self?.scene.restart() }
        case .finished:
            var progress = progressStore.load()
            if progress.complete(stage.id) { progressStore.save(progress) }
            if let next = StoryCampaign.next(after: stage.id), progress.isUnlocked(next.id) {
                showPanel(L("story.cleared"), stage.completionStoryKey.map(L) ?? L("story.unlocked"), L("story.next")) { [weak self] in
                    self?.play(next)
                }
            } else {
                showPanel(L("story.complete"), stage.completionStoryKey.map(L) ?? L("finished.body"), L("finished.replay")) { [weak self] in
                    self?.scene.reset()
                }
            }
            if !gamePaused { GameAudio.shared.play(.completed) }
            let event = GameBreak(id: breakID, kind: .stageCompleted)
            ads.offer(event, from: self) { [weak self] in
                self?.gamePaused == false && self?.currentPhase == .finished && self?.breakID == event.id
            }
        }
    }

    private func play(_ next: StoryStage) {
        stage = next
        scene.configure(stage: next)
        show(phase: .intro)
    }

    private func roomLabel() -> String {
        String.localizedStringWithFormat(L("story.room.number"), scene.roomNumber.formatted(), scene.roomCount.formatted())
    }

    private func roomHint(_ key: String) {
        let message = L(key)
        hint(scene.roomCount > 1 ? roomLabel() + " • " + message : message)
    }

    private func hint(_ value: String) {
        narration.text = "  " + value + "  "
        narration.accessibilityLabel = value.trimmingCharacters(in: .whitespaces)
    }

    private func showPanel(_ title: String, _ details: String, _ button: String, action: @escaping () -> Void) {
        controls.isHidden = true
        narration.isHidden = true
        panel.isHidden = false
        titleLabel.text = title
        prompt.text = details
        primary.setTitle(button, for: .normal)
        primaryAction = action
    }

    @objc private func primaryTapped() {
        guard !gamePaused else { return }
        // Reject a queued presentation at the instant the player leaves results,
        // before the scene's next frame updates the reported phase.
        if currentPhase == .finished { breakID = UUID() }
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
        scene.suspendForMenu(paused)
    }

    func restartCurrentGame() {
        breakID = UUID()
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
