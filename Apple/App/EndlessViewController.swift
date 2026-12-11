import SpriteKit
import UIKit
import RexGameCore

final class EndlessViewController: UIViewController, PauseableGame {
    private let canvas = SKView()
    private let scene: EndlessScene
    private let score = UILabel()
    private let panel = UIStackView()
    private let titleLabel = UILabel()
    private let result = UILabel()
    private let button = UIButton(type: .system)
    private let jump = EndlessJumpButton(type: .system)
    private let store: EndlessRecording
    private let character: RunCharacter
    private let ads: GameBreakAdHost
    private var breakID = UUID()
    private var gamePaused = false
    private var phase: EndlessPhase?
    private var bestScore = 0
    #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
    private var captureScheduled = false
    #endif

    init(character: RunCharacter, store: EndlessRecording, ads: GameBreakAdHost) {
        self.store = store
        self.character = character
        self.ads = ads
        #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
        let seed = GameCapture.endlessReplay?.seed ?? UInt64.random(in: UInt64.min...UInt64.max)
        #else
        let seed = UInt64.random(in: UInt64.min...UInt64.max)
        #endif
        scene = EndlessScene(character: character, seed: seed)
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

        for label in [score, titleLabel, result] {
            label.textColor = .white
            label.textAlignment = .center
            label.numberOfLines = 0
        }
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

        titleLabel.font = .preferredFont(forTextStyle: .title2)
        titleLabel.accessibilityTraits.insert(.header)
        result.font = .preferredFont(forTextStyle: .body)
        ModeSelectionViewController.configure(button, title: "")
        button.addTarget(self, action: #selector(primary), for: .touchUpInside)
        [titleLabel, result, button].forEach { panel.addArrangedSubview($0) }
        panel.axis = .vertical
        panel.spacing = 10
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
            panel.centerXAnchor.constraint(equalTo: area.centerXAnchor),
            panel.centerYAnchor.constraint(equalTo: area.centerYAnchor),
            panel.widthAnchor.constraint(lessThanOrEqualTo: area.widthAnchor, constant: -40),
            panel.widthAnchor.constraint(lessThanOrEqualToConstant: 465)
        ])
        scene.scaleMode = .resizeFill
        scene.onChange = { [weak self] phase, score in self?.update(phase: phase, points: score) }
        canvas.presentScene(scene)
        update(phase: .ready, points: 0)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        becomeFirstResponder()
        #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
        if ["rex", "teddy"].contains(GameCapture.clip ?? "") && !captureScheduled {
            captureScheduled = true
            if let replay = GameCapture.endlessReplay {
                scene.captureJumps = Set(replay.jumps)
                DispatchQueue.main.asyncAfter(deadline: .now() + 4.4) { [weak self] in self?.primary() }
            } else {
                GameCapture.mark("invalid-fixture")
            }
        }
        #endif
    }

    private func update(phase: EndlessPhase, points: Int) {
        score.text = "  " + String.localizedStringWithFormat(L("endless.points"), points.formatted()) + "  "
        guard phase != self.phase else { return }
        self.phase = phase
        if phase == .ready { bestScore = store.best(for: character) }
        if phase == .finished { bestScore = store.record(points, for: character) }
        #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
        if phase == .finished && scene.captureJumps != nil {
            GameCapture.mark(points > 0 && bestScore >= points ? "record:\(bestScore)" : "invalid")
        }
        #endif
        jump.isHidden = phase != .running
        panel.isHidden = phase == .running
        switch phase {
        case .ready:
            titleLabel.text = L("mode.endless")
            result.text = L("endless.tip") + "\n" + String.localizedStringWithFormat(L("endless.best"), bestScore.formatted())
            button.setTitle(L("endless.start"), for: .normal)
        case .running: break
        case .finished:
            titleLabel.text = L("endless.finish")
            result.text = String.localizedStringWithFormat(L("endless.best"), bestScore.formatted())
            button.setTitle(L("lost.retry"), for: .normal)
            if !gamePaused { GameAudio.shared.play(.finished) }
            let event = GameBreak(id: breakID, kind: .endlessFinished)
            ads.offer(event, from: self) { [weak self] in
                self?.gamePaused == false && self?.phase == .finished && self?.breakID == event.id
            }
        }
    }

    var needsRestartConfirmation: Bool { false }

    func setGamePaused(_ paused: Bool) {
        gamePaused = paused
        scene.suspendForMenu(paused)
    }

    func restartCurrentGame() {
        breakID = UUID()
        scene.restartCurrentRun()
    }

    @objc private func queueJump() {
        guard !gamePaused else { return }
        scene.jump()
    }
    @objc private func primary() {
        guard !gamePaused else { return }
        if phase == .ready || phase == .finished { breakID = UUID() }
        if phase == .ready { scene.start() }
        else if phase == .finished { scene.retry() }
    }
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard !gamePaused else { return }
        if presses.contains(where: { [.keyboardSpacebar, .keyboardUpArrow, .keyboardW].contains($0.key?.keyCode ?? .keyboardEscape) }) {
            if phase == .running { queueJump() } else { primary() }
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
