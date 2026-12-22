import UIKit
import AVFoundation

@MainActor
protocol PauseableGame: AnyObject {
    var needsRestartConfirmation: Bool { get }
    func setGamePaused(_ paused: Bool)
    func restartCurrentGame()
}

final class PlayModeContainer: UIViewController {
    private let game: UIViewController & PauseableGame
    private let fromStory: Bool
    private let overlay = UIView()
    private let sound = UIButton(type: .system)
    private let music = UIButton(type: .system)
    private let resume = UIButton(type: .system)
    private let pause = UIButton(type: .system)
    private var paused = false

    init(game: UIViewController & PauseableGame, fromStory: Bool = false) {
        self.game = game
        self.fromStory = fromStory
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var canBecomeFirstResponder: Bool { true }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !paused { GameAudio.shared.beginGameplay() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        GameAudio.shared.endGameplay()
    }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        paused ? [resume] : [game]
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presentedViewController == nil, presses.contains(where: { press in
            #if os(tvOS)
            if press.type == .menu { return true }
            #endif
            return press.key?.keyCode == .keyboardEscape
        }) {
            if paused { resumeGame() } else { openPause() }
            return
        }
        super.pressesBegan(presses, with: event)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(game)
        game.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(game.view)
        NSLayoutConstraint.activate([
            game.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            game.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            game.view.topAnchor.constraint(equalTo: view.topAnchor),
            game.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        game.didMove(toParent: self)
        ModeSelectionViewController.configure(pause, title: "", systemIcon: "pause.fill")
        pause.accessibilityLabel = L("pause.open")
        pause.accessibilityIdentifier = "game.pause"
        pause.translatesAutoresizingMaskIntoConstraints = false
        pause.addTarget(self, action: #selector(openPause), for: .touchUpInside)
        view.addSubview(pause)
        NSLayoutConstraint.activate([
            pause.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            pause.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            pause.widthAnchor.constraint(greaterThanOrEqualToConstant: 50)
        ])
        configureOverlay()

        NotificationCenter.default.addObserver(self, selector: #selector(didDeactivate(_:)),
                                               name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(audioInterrupted(_:)),
                                               name: AVAudioSession.interruptionNotification, object: nil)
    }

    private func configureOverlay() {
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.backgroundColor = UIColor(red: 0.035, green: 0.07, blue: 0.12, alpha: 0.89)
        overlay.accessibilityViewIsModal = true
        overlay.isHidden = true
        view.addSubview(overlay)
        NSLayoutConstraint.activate([
            overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            overlay.topAnchor.constraint(equalTo: view.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        let title = UILabel()
        title.text = L("pause.title")
        title.textAlignment = .center
        title.font = .preferredFont(forTextStyle: .title2)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = .white
        title.accessibilityTraits.insert(.header)
        title.numberOfLines = 0
        let restart = UIButton(type: .system)
        let exit = UIButton(type: .system)
        resume.accessibilityIdentifier = "pause.resume"
        restart.accessibilityIdentifier = "pause.restart"
        sound.accessibilityIdentifier = "pause.effects"
        music.accessibilityIdentifier = "pause.music"
        exit.accessibilityIdentifier = "pause.exit"
        ModeSelectionViewController.configure(resume, title: L("pause.resume"), systemIcon: "play.fill")
        resume.backgroundColor = UIColor(red: 0.22, green: 0.37, blue: 0.39, alpha: 1)
        ModeSelectionViewController.configure(restart, title: L("pause.restart"))
        ModeSelectionViewController.configure(sound, title: "")
        ModeSelectionViewController.configure(music, title: "")
        ModeSelectionViewController.configure(exit, title: L("pause.exit"))
        resume.addTarget(self, action: #selector(resumeGame), for: .touchUpInside)
        restart.addTarget(self, action: #selector(restartGame), for: .touchUpInside)
        sound.addTarget(self, action: #selector(toggleSound), for: .touchUpInside)
        music.addTarget(self, action: #selector(toggleMusic), for: .touchUpInside)
        exit.addTarget(self, action: #selector(exitGame), for: .touchUpInside)
        let top = UIStackView(arrangedSubviews: [resume, restart])
        let audio = UIStackView(arrangedSubviews: [sound, music])
        for line in [top, audio] { line.spacing = 8; line.distribution = .fillEqually }
        let menu = UIStackView(arrangedSubviews: [title, top, audio, exit])
        menu.axis = .vertical
        menu.spacing = 10
        ModeSelectionViewController.installScrollableMenu(menu, in: overlay, maxWidth: 460)
    }

    func togglePauseFromController() {
        guard presentedViewController == nil else { return }
        if paused { resumeGame() } else { openPause() }
    }

    func pauseFromController() { openPause() }

    @objc private func openPause() {
        guard viewIfLoaded?.window != nil, !paused else { return }
        paused = true
        game.setGamePaused(true)
        GameAudio.shared.pauseGameplay()
        updateAudioTitles()
        pause.isHidden = true
        overlay.isHidden = false
        game.view.accessibilityElementsHidden = true
        becomeFirstResponder()
        setNeedsFocusUpdate()
        updateFocusIfNeeded()
        UIAccessibility.post(notification: .screenChanged, argument: resume)
    }

    @objc private func didDeactivate(_ notification: Notification) { openPause() }

    @objc private func audioInterrupted(_ notification: Notification) {
        let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
        DispatchQueue.main.async { [weak self] in self?.openPause() }
    }

    @objc private func resumeGame() {
        guard paused, UIApplication.shared.applicationState == .active else { return }
        paused = false
        overlay.isHidden = true
        pause.isHidden = false
        game.setGamePaused(false)
        game.view.accessibilityElementsHidden = false
        GameAudio.shared.beginGameplay()
        game.becomeFirstResponder()
        setNeedsFocusUpdate()
        updateFocusIfNeeded()
        UIAccessibility.post(notification: .screenChanged, argument: pause)
    }

    @objc private func restartGame() {
        if !game.needsRestartConfirmation { restartAndResume(); return }
        let prompt = UIAlertController(title: L("pause.restart"), message: L("pause.confirm"), preferredStyle: .alert)
        prompt.addAction(UIAlertAction(title: L("pause.cancel"), style: .cancel))
        prompt.addAction(UIAlertAction(title: L("pause.restart"), style: .destructive) { [weak self] _ in self?.restartAndResume() })
        present(prompt, animated: true)
    }

    private func restartAndResume() {
        guard paused, UIApplication.shared.applicationState == .active else { return }
        game.restartCurrentGame()
        resumeGame()
    }

    @objc private func toggleSound() {
        GameAudio.shared.enabled.toggle()
        updateAudioTitles()
    }

    @objc private func toggleMusic() {
        GameAudio.shared.musicEnabled.toggle()
        updateAudioTitles()
    }

    private func updateAudioTitles() {
        let audio = GameAudio.shared
        let effectsTitle = L(audio.enabled ? "audio.effectsOn" : "audio.effectsOff")
        let musicTitle = L(audio.musicEnabled ? "audio.musicOn" : "audio.musicOff")
        sound.setTitle(effectsTitle, for: .normal)
        music.setTitle(musicTitle, for: .normal)
        sound.accessibilityLabel = effectsTitle
        music.accessibilityLabel = musicTitle
    }

    @objc private func exitGame() {
        game.setGamePaused(true)
        GameAudio.shared.endGameplay()
        if fromStory, let root = presentingViewController?.presentingViewController {
            root.dismiss(animated: false)
        } else {
            dismiss(animated: false)
        }
    }
}
