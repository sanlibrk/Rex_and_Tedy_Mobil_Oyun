import UIKit
import RexGameCore

final class ModeSelectionViewController: UIViewController {
    private let store = EndlessRecordStore()
    private let resumeStory = UIButton(type: .system)
    private let checkpointStore = ChapterCheckpointStore()
    private let resumeDetail = UILabel()
    private let rex = UIButton(type: .system)
    private let teddy = UIButton(type: .system)
    private let rexDate = UILabel()
    private let teddyDate = UILabel()

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.08, green: 0.12, blue: 0.20, alpha: 1)
        installBackdrop()
        let logo = UILabel()
        logo.text = "Rex & Teddy"
        logo.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: 35, weight: .black))
        logo.adjustsFontForContentSizeCategory = true
        logo.numberOfLines = 0
        logo.textColor = .white
        logo.accessibilityTraits.insert(.header)
        logo.textAlignment = .center
        // Original in-game character art gives the title an immediate identity
        // without adding a separate row or reducing control hit targets.
        let rexArt = Self.menuPortrait("Rex")
        let teddyArt = Self.menuPortrait("Teddy")
        let titleRow = UIStackView(arrangedSubviews: [rexArt, logo, teddyArt])
        titleRow.axis = .horizontal
        titleRow.spacing = 8
        titleRow.alignment = .center
        logo.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let tagline = UILabel()
        tagline.text = L("mode.tagline")
        tagline.font = .preferredFont(forTextStyle: .subheadline)
        tagline.adjustsFontForContentSizeCategory = true
        tagline.textColor = UIColor(white: 0.92, alpha: 1)
        tagline.textAlignment = .center
        tagline.numberOfLines = 0
        let story = UIButton(type: .system)
        story.accessibilityIdentifier = "menu.story"
        resumeStory.accessibilityIdentifier = "menu.continue"
        Self.configure(story, title: L("mode.story"), systemIcon: "book.closed")
        story.addTarget(self, action: #selector(openStory), for: .touchUpInside)
        Self.configure(resumeStory, title: L("story.checkpoint.continue"), systemIcon: "arrow.right.circle.fill")
        resumeStory.addTarget(self, action: #selector(continueStory), for: .touchUpInside)
        story.layer.borderColor = UIColor(red: 0.98, green: 0.79, blue: 0.48, alpha: 0.65).cgColor
        resumeStory.backgroundColor = UIColor(red: 0.22, green: 0.37, blue: 0.39, alpha: 1)
        resumeDetail.font = .preferredFont(forTextStyle: .caption1)
        resumeDetail.adjustsFontForContentSizeCategory = true
        resumeDetail.textAlignment = .center
        resumeDetail.textColor = UIColor(white: 0.92, alpha: 1)
        resumeDetail.numberOfLines = 0
        resumeDetail.isAccessibilityElement = false
        let storyChoices = UIStackView(arrangedSubviews: [resumeStory, story])
        storyChoices.axis = .horizontal
        storyChoices.distribution = .fillEqually
        storyChoices.spacing = 10
        let divider = UILabel()
        divider.text = L("mode.endless")
        divider.font = .preferredFont(forTextStyle: .headline)
        divider.adjustsFontForContentSizeCategory = true
        divider.numberOfLines = 0
        divider.textColor = .white
        divider.textAlignment = .center
        divider.accessibilityTraits.insert(.header)
        [rex, teddy].forEach {
            Self.configure($0, title: "", systemIcon: "play.fill")
            $0.titleLabel?.adjustsFontSizeToFitWidth = true
        }
        rex.accessibilityIdentifier = "menu.endless.rex"
        teddy.accessibilityIdentifier = "menu.endless.teddy"
        rex.addTarget(self, action: #selector(openRex), for: .touchUpInside)
        teddy.addTarget(self, action: #selector(openTeddy), for: .touchUpInside)
        rexDate.accessibilityIdentifier = "menu.endless.rex.date"
        teddyDate.accessibilityIdentifier = "menu.endless.teddy.date"
        func withDate(_ button: UIButton, _ date: UILabel) -> UIStackView {
            date.font = .preferredFont(forTextStyle: .caption2)
            date.adjustsFontForContentSizeCategory = true
            date.textColor = UIColor(white: 0.88, alpha: 1)
            date.textAlignment = .center
            date.numberOfLines = 0
            let column = UIStackView(arrangedSubviews: [button, date])
            column.axis = .vertical
            column.spacing = 3
            return column
        }
        let choices = UIStackView(arrangedSubviews: [withDate(rex, rexDate), withDate(teddy, teddyDate)])
        choices.axis = .horizontal
        choices.distribution = .fillEqually
        choices.spacing = 12
        let privacy = UIButton(type: .system)
        let audio = UIButton(type: .system)
        audio.accessibilityIdentifier = "menu.audio"
        privacy.accessibilityIdentifier = "menu.privacy"
        Self.configure(privacy, title: L("privacy.title"), systemIcon: "lock.shield")
        Self.configure(audio, title: L("audio.title"), systemIcon: "speaker.wave.2")
        privacy.addTarget(self, action: #selector(openPrivacy), for: .touchUpInside)
        audio.addTarget(self, action: #selector(openAudio), for: .touchUpInside)
        let footer = UIStackView(arrangedSubviews: [audio, privacy])
        footer.axis = .horizontal
        footer.distribution = .fillEqually
        footer.spacing = 10
        let menu = UIStackView(arrangedSubviews: [titleRow, tagline, storyChoices, resumeDetail, divider, choices, footer])
        menu.axis = .vertical
        menu.spacing = 10
        menu.setCustomSpacing(4, after: titleRow)
        menu.setCustomSpacing(4, after: storyChoices)
        Self.installScrollableMenu(menu, in: view, maxWidth: 500)
    }

    private static func menuPortrait(_ name: String) -> UIImageView {
        let portrait = UIImageView(image: UIImage(named: name))
        portrait.contentMode = .scaleAspectFit
        portrait.isAccessibilityElement = false
        portrait.accessibilityElementsHidden = true
        portrait.setContentHuggingPriority(.required, for: .horizontal)
        let size = min(62, UIFontMetrics(forTextStyle: .headline).scaledValue(for: 44))
        portrait.widthAnchor.constraint(equalToConstant: size).isActive = true
        portrait.heightAnchor.constraint(equalToConstant: size).isActive = true
        return portrait
    }

    private func installBackdrop() {
        guard let image = UIImage(named: "MainMenuBackdrop") else { return }
        let backdrop = UIImageView(image: image)
        backdrop.contentMode = .scaleAspectFill
        backdrop.clipsToBounds = true
        backdrop.isAccessibilityElement = false
        backdrop.isUserInteractionEnabled = false
        let veil = UIView()
        veil.backgroundColor = UIColor(red: 0.035, green: 0.06, blue: 0.13, alpha: 0.63)
        veil.isUserInteractionEnabled = false
        for layer in [backdrop as UIView, veil] {
            layer.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(layer)
            NSLayoutConstraint.activate([
                layer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                layer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                layer.topAnchor.constraint(equalTo: view.topAnchor),
                layer.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        GameAudio.shared.beginMenu()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let saved = checkpointStore.latest()
        let canResume = saved.map { StoryProgressStore().load().isUnlocked($0.stageID) } ?? false
        resumeStory.isHidden = !canResume
        resumeDetail.isHidden = !canResume
        if canResume, let saved, let stage = StoryCampaign.stage(saved.stageID) {
            let level = String.localizedStringWithFormat(L("story.level"), saved.stageID.number.formatted())
            let room = String.localizedStringWithFormat(L("story.room.number"),
                           (saved.roomIndex + 1).formatted(), stage.rooms.count.formatted())
            let lives = String.localizedStringWithFormat(L("story.hearts.count"), saved.remainingHearts.formatted())
            let detail = [L(saved.stageID.world.titleKey), level, room, lives].joined(separator: " · ")
            resumeDetail.text = detail
            resumeStory.accessibilityValue = detail
        } else {
            resumeDetail.text = nil
            resumeStory.accessibilityValue = nil
        }
        rexDate.text = endlessRecordDateText(store.bestDate(for: .rex), score: store.best(for: .rex))
        teddyDate.text = endlessRecordDateText(store.bestDate(for: .teddy), score: store.best(for: .teddy))
        let format = L("mode.best")
        rex.setTitle(String.localizedStringWithFormat(format, "Rex", store.best(for: .rex).formatted()), for: .normal)
        teddy.setTitle(String.localizedStringWithFormat(format, "Teddy", store.best(for: .teddy).formatted()), for: .normal)
    }

    static func configure(_ button: UIButton, title: String, systemIcon: String? = nil) {
        button.setTitle(title, for: .normal)
        if let systemIcon {
            button.setImage(UIImage(systemName: systemIcon), for: .normal)
            button.tintColor = UIColor(red: 0.98, green: 0.79, blue: 0.48, alpha: 1)
            button.setTitle("  " + title, for: .normal)
        }
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.titleLabel?.numberOfLines = 2
        button.titleLabel?.textAlignment = .center
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.72
        button.backgroundColor = UIColor(red: 0.17, green: 0.26, blue: 0.37, alpha: 1)
        button.layer.cornerRadius = 14
        button.layer.borderColor = UIColor(white: 1, alpha: 0.17).cgColor
        button.layer.borderWidth = 1
        button.contentEdgeInsets = UIEdgeInsets(top: 9, left: 10, bottom: 9, right: 10)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 46).isActive = true
    }

    /// A centered menu that can scroll at short landscape heights and large
    /// accessibility text sizes. No fixed vertical clipping on wider devices.
    static func installScrollableMenu(_ menu: UIStackView, in host: UIView, maxWidth: CGFloat) {
        let scroll = UIScrollView()
        let content = UIView()
        scroll.alwaysBounceVertical = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        menu.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(scroll)
        scroll.addSubview(content)
        content.addSubview(menu)
        let guide = host.safeAreaLayoutGuide
        let preferWidth = menu.widthAnchor.constraint(equalToConstant: maxWidth)
        preferWidth.priority = .defaultHigh
        let centerY = menu.centerYAnchor.constraint(equalTo: content.centerYAnchor)
        centerY.priority = .defaultHigh
        let fitHeight = content.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor)
        fitHeight.priority = .defaultLow
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: guide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            content.heightAnchor.constraint(greaterThanOrEqualTo: scroll.frameLayoutGuide.heightAnchor),
            fitHeight,
            menu.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            menu.widthAnchor.constraint(lessThanOrEqualTo: content.widthAnchor, constant: -28),
            menu.topAnchor.constraint(greaterThanOrEqualTo: content.topAnchor, constant: 12),
            menu.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -12),
            centerY, preferWidth
        ])
    }

    @objc private func openAudio() {
        let settings = AudioSettingsViewController()
        settings.modalPresentationStyle = .fullScreen
        present(settings, animated: true)
    }

    @objc private func openPrivacy() {
        let sheet = UIAlertController(title: L("privacy.title"), message: L("privacy.body"), preferredStyle: .alert)
        sheet.addAction(UIAlertAction(title: L("privacy.close"), style: .cancel))
        present(sheet, animated: true)
    }

    @objc private func openStory() {
        let selector = StorySelectionViewController()
        selector.modalPresentationStyle = .fullScreen
        present(selector, animated: false)
    }
    @objc private func continueStory() {
        let progress = StoryProgressStore()
        guard let save = checkpointStore.latest(), progress.load().isUnlocked(save.stageID),
              let stage = StoryCampaign.stage(save.stageID) else { return }
        showGame(AdventureViewController(stage: stage, progressStore: progress))
    }

    @objc private func openRex() { showGame(EndlessViewController(character: .rex, store: store)) }
    @objc private func openTeddy() { showGame(EndlessViewController(character: .teddy, store: store)) }

    private func showGame(_ game: UIViewController & PauseableGame) {
        let page = PlayModeContainer(game: game)
        page.modalPresentationStyle = .fullScreen
        present(page, animated: false)
    }
}


/// Dedicated settings screen; both state labels update immediately and remain
/// on-screen for easy review with touch, keyboard focus, or VoiceOver.
private final class AudioSettingsViewController: UIViewController {
    private let effects = UIButton(type: .system)
    private let music = UIButton(type: .system)
    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.08, green: 0.12, blue: 0.20, alpha: 1)
        let title = UILabel()
        title.text = L("audio.title")
        title.textColor = .white
        title.font = .preferredFont(forTextStyle: .title1)
        title.adjustsFontForContentSizeCategory = true
        title.textAlignment = .center
        title.numberOfLines = 0
        title.accessibilityTraits.insert(.header)
        let detail = UILabel()
        detail.text = L("audio.description")
        detail.textColor = UIColor(white: 0.93, alpha: 1)
        detail.font = .preferredFont(forTextStyle: .subheadline)
        detail.adjustsFontForContentSizeCategory = true
        detail.textAlignment = .center
        detail.numberOfLines = 0
        let close = UIButton(type: .system)
        effects.accessibilityIdentifier = "audio.effects"
        music.accessibilityIdentifier = "audio.music"
        close.accessibilityIdentifier = "audio.close"
        ModeSelectionViewController.configure(effects, title: "")
        ModeSelectionViewController.configure(music, title: "")
        ModeSelectionViewController.configure(close, title: L("mode.home"), systemIcon: "chevron.backward")
        effects.addTarget(self, action: #selector(toggleEffects), for: .touchUpInside)
        music.addTarget(self, action: #selector(toggleMusic), for: .touchUpInside)
        close.addTarget(self, action: #selector(closeSettings), for: .touchUpInside)
        let menu = UIStackView(arrangedSubviews: [title, detail, effects, music, close])
        menu.axis = .vertical
        menu.spacing = 12
        ModeSelectionViewController.installScrollableMenu(menu, in: view, maxWidth: 420)
        refresh()
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { press in
            #if os(tvOS)
            if press.type == .menu { return true }
            #endif
            return press.key?.keyCode == .keyboardEscape
        }) {
            closeSettings()
            return
        }
        super.pressesBegan(presses, with: event)
    }

    @objc private func toggleEffects() {
        GameAudio.shared.enabled.toggle()
        refresh()
    }

    @objc private func toggleMusic() {
        GameAudio.shared.musicEnabled.toggle()
        refresh()
    }

    @objc private func closeSettings() { dismiss(animated: true) }

    private func refresh() {
        let audio = GameAudio.shared
        effects.setTitle(L(audio.enabled ? "audio.effectsOn" : "audio.effectsOff"), for: .normal)
        music.setTitle(L(audio.musicEnabled ? "audio.musicOn" : "audio.musicOff"), for: .normal)
        let on = UIColor(red: 0.22, green: 0.37, blue: 0.39, alpha: 1)
        let off = UIColor(red: 0.17, green: 0.26, blue: 0.37, alpha: 1)
        effects.backgroundColor = audio.enabled ? on : off
        music.backgroundColor = audio.musicEnabled ? on : off
    }
}
