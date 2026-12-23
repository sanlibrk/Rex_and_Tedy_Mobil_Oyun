import SpriteKit
import UIKit
import RexGameCore

final class EndlessViewController: UIViewController, PauseableGame {
    private let canvas = SKView()
    private let scene: EndlessScene
    private let gamepad = GameControllerInput()
    private let score = UILabel()
    private let panel = UIStackView()
    private let titleLabel = UILabel()
    private let result = UILabel()
    private let recordDate = UILabel()
    private let button = UIButton(type: .system)
    private let mainMenu = UIButton(type: .system)
    private let jump = EndlessJumpButton(type: .system)
    private let ability = EndlessJumpButton(type: .system)
    private var gamePaused = false
    private var phase: EndlessPhase?
    private var bestScore = 0
    private var recordTracker: EndlessBestScore

    init(character: RunCharacter, store: EndlessRecording) {
        recordTracker = EndlessBestScore(character: character, store: store)
        scene = EndlessScene(character: character, seed: UInt64.random(in: UInt64.min...UInt64.max))
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }
    override var canBecomeFirstResponder: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.08, green: 0.12, blue: 0.20, alpha: 1)
        canvas.translatesAutoresizingMaskIntoConstraints = false
        canvas.ignoresSiblingOrder = true
        canvas.shouldCullNonVisibleNodes = true
        canvas.preferredFramesPerSecond = 60
        view.addSubview(canvas)
        let area = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            canvas.topAnchor.constraint(equalTo: view.topAnchor),
            canvas.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            canvas.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        for label in [score, titleLabel, result, recordDate] {
            label.textColor = .white
            label.textAlignment = .center
            label.numberOfLines = 0
        }
        score.isAccessibilityElement = true
        score.accessibilityIdentifier = "endless.hud"
        jump.accessibilityIdentifier = "endless.jump"
        button.accessibilityIdentifier = "endless.primary"
        result.accessibilityIdentifier = "endless.result"
        recordDate.accessibilityIdentifier = "endless.record.date"
        recordDate.font = .preferredFont(forTextStyle: .footnote)
        recordDate.textColor = UIColor(white: 0.84, alpha: 1)
        titleLabel.accessibilityIdentifier = "endless.title"
        mainMenu.accessibilityIdentifier = "endless.exit"
        score.font = .systemFont(ofSize: 18, weight: .semibold)
        score.adjustsFontSizeToFitWidth = true
        score.minimumScaleFactor = 0.72
        score.translatesAutoresizingMaskIntoConstraints = false
        score.backgroundColor = UIColor(white: 0.05, alpha: 0.80)
        score.layer.cornerRadius = 16
        score.layer.masksToBounds = true
        view.addSubview(score)

        ModeSelectionViewController.configure(jump, title: "↑")
        jump.accessibilityLabel = L("control.jump")
        jump.translatesAutoresizingMaskIntoConstraints = false
        jump.activate = { [weak self] in self?.queueJump() }
        jump.addTarget(self, action: #selector(queueJump), for: .touchDown)
        view.addSubview(jump)
        ModeSelectionViewController.configure(ability, title: "↓ / ✦")
        ability.accessibilityIdentifier = "endless.skill"
        ability.accessibilityLabel = L("endless.skill")
        ability.translatesAutoresizingMaskIntoConstraints = false
        ability.activate = { [weak self] in self?.queueSkill() }
        ability.addTarget(self, action: #selector(queueSkill), for: .touchDown)
        view.addSubview(ability)

        titleLabel.font = .preferredFont(forTextStyle: .title2)
        titleLabel.accessibilityTraits.insert(.header)
        result.font = .preferredFont(forTextStyle: .body)
        ModeSelectionViewController.configure(button, title: "")
        button.addTarget(self, action: #selector(primary), for: .touchUpInside)
        ModeSelectionViewController.configure(mainMenu, title: L("pause.exit"))
        mainMenu.addTarget(self, action: #selector(exitToMenu), for: .touchUpInside)
        [titleLabel, result, recordDate, button, mainMenu].forEach { panel.addArrangedSubview($0) }
        panel.axis = .vertical
        panel.spacing = 8
        panel.setCustomSpacing(3, after: result)
        panel.isLayoutMarginsRelativeArrangement = true
        panel.layoutMargins = UIEdgeInsets(top: 15, left: 22, bottom: 15, right: 22)
        panel.backgroundColor = UIColor(red: 0.06, green: 0.11, blue: 0.19, alpha: 0.94)
        panel.layer.cornerRadius = 20
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)

        NSLayoutConstraint.activate([
            score.centerXAnchor.constraint(equalTo: area.centerXAnchor),
            score.topAnchor.constraint(equalTo: area.topAnchor, constant: 9),
            score.widthAnchor.constraint(lessThanOrEqualTo: area.widthAnchor, multiplier: 0.56),
            score.heightAnchor.constraint(greaterThanOrEqualToConstant: 42),
            jump.widthAnchor.constraint(equalToConstant: 76),
            jump.heightAnchor.constraint(equalToConstant: 64),
            jump.trailingAnchor.constraint(equalTo: area.trailingAnchor, constant: -14),
            jump.bottomAnchor.constraint(equalTo: area.bottomAnchor, constant: -14),
            ability.widthAnchor.constraint(equalToConstant: 86),
            ability.heightAnchor.constraint(equalTo: jump.heightAnchor),
            ability.trailingAnchor.constraint(equalTo: jump.leadingAnchor, constant: -10),
            ability.bottomAnchor.constraint(equalTo: jump.bottomAnchor),
            panel.centerXAnchor.constraint(equalTo: area.centerXAnchor),
            panel.centerYAnchor.constraint(equalTo: area.centerYAnchor),
            panel.widthAnchor.constraint(lessThanOrEqualTo: area.widthAnchor, constant: -40),
            panel.widthAnchor.constraint(lessThanOrEqualToConstant: 465)
        ])
        scene.scaleMode = .resizeFill
        scene.onChange = { [weak self] phase, score in self?.update(phase: phase, points: score) }
        scene.onRecord = { [weak self] points in self?.record(points) }
        scene.onSkillAvailability = { [weak self] ready in
            self?.ability.alpha = ready ? 1 : 0.48
        }
        canvas.presentScene(scene)
        update(phase: .ready, points: 0)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        becomeFirstResponder()
        gamepad.onKey = { [weak self] key, pressed in
            guard let self, pressed else { return }
            if key == .pause { (self.parent as? PlayModeContainer)?.togglePauseFromController(); return }
            if (key == .fire || key == .interact) && !self.gamePaused && self.phase == .running { self.queueSkill() }
            if key == .jump && !self.gamePaused {
                if self.phase == .running { self.queueJump() } else { self.primary() }
            }
        }
        gamepad.onConnection = { [weak self] connected in
            guard !connected else { return }
            (self?.parent as? PlayModeContainer)?.pauseFromController()
        }
        gamepad.start()
    }

    override func viewWillDisappear(_ animated: Bool) {
        gamepad.stop()
        super.viewWillDisappear(animated)
    }

    private func update(phase: EndlessPhase, points: Int) {
        score.text = "  " + String.localizedStringWithFormat(L("endless.points"), points.formatted()) + "  "
        score.accessibilityValue = scene.statusText
        guard phase != self.phase else { return }
        self.phase = phase
        gamepad.discardHeldInput()
        if phase == .ready { bestScore = recordTracker.best }
        if phase == .finished { record(points) }
        mainMenu.isHidden = phase != .finished
        jump.isHidden = phase != .running
        ability.isHidden = phase != .running
        panel.isHidden = phase == .running
        recordDate.text = endlessRecordDateText(recordTracker.bestDate, score: bestScore)
        switch phase {
        case .ready:
            titleLabel.text = L("mode.endless")
            result.text = L("endless.tip") + "\n" + String.localizedStringWithFormat(L("endless.best"), bestScore.formatted())
            button.setTitle(L("endless.start"), for: .normal)
        case .running: break
        case .finished:
            titleLabel.text = L("endless.finish")
            result.text = scene.summaryText + "\n" + String.localizedStringWithFormat(L("endless.best"), bestScore.formatted())
            button.setTitle(L("lost.retry"), for: .normal)
            // Death audio comes from the scene’s actual impact, not the result panel.
        }
    }

    private func record(_ points: Int) {
        bestScore = recordTracker.observe(points)
    }

    @objc private func exitToMenu() {
        guard phase == .finished else { return }
        if let container = parent as? PlayModeContainer { container.exitGame() }
        else { dismiss(animated: false) }
    }

    var needsRestartConfirmation: Bool { false }

    func setGamePaused(_ paused: Bool) {
        gamePaused = paused
        gamepad.discardHeldInput()
        scene.suspendForMenu(paused)
    }

    func restartCurrentGame() {
        scene.restartCurrentRun()
    }

    @objc private func queueJump() {
        guard !gamePaused else { return }
        scene.jump()
    }
    @objc private func queueSkill() {
        guard !gamePaused else { return }
        scene.skill()
    }
    @objc private func primary() {
        guard !gamePaused else { return }
        if phase == .ready { scene.start() }
        else if phase == .finished { scene.retry() }
    }
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard !gamePaused else { return }
        if presses.contains(where: { [.keyboardSpacebar, .keyboardUpArrow, .keyboardW].contains($0.key?.keyCode ?? .keyboardEscape) }) {
            if phase == .running { queueJump() } else { primary() }
        } else if presses.contains(where: { [.keyboardDownArrow, .keyboardS, .keyboardX].contains($0.key?.keyCode ?? .keyboardEscape) }) {
            if phase == .running { queueSkill() }
        } else {
            super.pressesBegan(presses, with: event)
        }
    }
}

private final class EndlessJumpButton: UIButton {
    var activate: (() -> Void)?

    override func accessibilityActivate() -> Bool {
        activate?()
        return true
    }
}
