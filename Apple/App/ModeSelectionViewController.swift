import UIKit
import RexGameCore

final class ModeSelectionViewController: UIViewController {
    private let store = EndlessRecordStore()
    private let resumeStory = UIButton(type: .system)
    private let checkpointStore = ChapterCheckpointStore()
    private let rex = UIButton(type: .system)
    private let teddy = UIButton(type: .system)

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.08, green: 0.12, blue: 0.20, alpha: 1)
        installBackdrop()
        let logo = UILabel()
        logo.text = "Rex & Teddy"
        logo.font = .systemFont(ofSize: 36, weight: .black)
        logo.textColor = .white
        logo.accessibilityTraits.insert(.header)
        logo.textAlignment = .center
        let story = UIButton(type: .system)
        Self.configure(story, title: L("mode.story"), systemIcon: "book.closed")
        story.addTarget(self, action: #selector(openStory), for: .touchUpInside)
        Self.configure(resumeStory, title: L("story.checkpoint.continue"), systemIcon: "arrow.right.circle.fill")
        resumeStory.addTarget(self, action: #selector(continueStory), for: .touchUpInside)
        let storyChoices = UIStackView(arrangedSubviews: [story, resumeStory])
        storyChoices.axis = .horizontal
        storyChoices.distribution = .fillEqually
        storyChoices.spacing = 10
        let divider = UILabel()
        divider.text = L("mode.endless")
        divider.font = .preferredFont(forTextStyle: .headline)
        divider.textColor = .white
        divider.textAlignment = .center
        divider.accessibilityTraits.insert(.header)
        [rex, teddy].forEach {
            Self.configure($0, title: "", systemIcon: "play.fill")
            $0.titleLabel?.adjustsFontSizeToFitWidth = true
        }
        rex.addTarget(self, action: #selector(openRex), for: .touchUpInside)
        teddy.addTarget(self, action: #selector(openTeddy), for: .touchUpInside)
        let choices = UIStackView(arrangedSubviews: [rex, teddy])
        choices.axis = .horizontal
        choices.distribution = .fillEqually
        choices.spacing = 12
        let privacy = UIButton(type: .system)
        privacy.setTitle(L("privacy.title"), for: .normal)
        privacy.setTitleColor(UIColor(white: 0.90, alpha: 1), for: .normal)
        privacy.titleLabel?.font = .preferredFont(forTextStyle: .footnote)
        privacy.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        privacy.addTarget(self, action: #selector(openPrivacy), for: .touchUpInside)
        let menu = UIStackView(arrangedSubviews: [logo, storyChoices, divider, choices, privacy])
        menu.axis = .vertical
        menu.spacing = 11
        menu.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(menu)
        let guide = view.safeAreaLayoutGuide
        let preferredWidth = menu.widthAnchor.constraint(equalToConstant: 460)
        preferredWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            menu.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            menu.centerYAnchor.constraint(equalTo: guide.centerYAnchor),
            menu.widthAnchor.constraint(lessThanOrEqualTo: guide.widthAnchor, constant: -28),
            preferredWidth
        ])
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

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let saved = checkpointStore.latest()
        resumeStory.isHidden = !(saved.map { StoryProgressStore().load().isUnlocked($0.stageID) } ?? false)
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
        button.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.58
        button.backgroundColor = UIColor(red: 0.17, green: 0.26, blue: 0.37, alpha: 1)
        button.layer.cornerRadius = 14
        button.contentEdgeInsets = UIEdgeInsets(top: 4, left: 12, bottom: 4, right: 12)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 46).isActive = true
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
