import UIKit
import RexGameCore

final class StorySelectionViewController: UIViewController {
    private let progressStore: StoryProgressStore
    private let ads: GameBreakAdHost
    private let rows = UIStackView()
    private let scroll = UIScrollView()

    init(progressStore: StoryProgressStore = StoryProgressStore(), ads: GameBreakAdHost) {
        self.progressStore = progressStore
        self.ads = ads
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }
    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.08, green: 0.12, blue: 0.20, alpha: 1)
        let home = UIButton(type: .system)
        ModeSelectionViewController.configure(home, title: L("mode.home"))
        home.addTarget(self, action: #selector(goBack), for: .touchUpInside)
        home.translatesAutoresizingMaskIntoConstraints = false
        let title = UILabel()
        title.text = L("mode.story")
        title.textAlignment = .center
        title.font = .systemFont(ofSize: 25, weight: .bold)
        title.textColor = .white
        title.accessibilityTraits.insert(.header)
        title.translatesAutoresizingMaskIntoConstraints = false
        let hint = UILabel()
        hint.text = L("story.pick")
        hint.textColor = UIColor(white: 0.92, alpha: 1)
        hint.textAlignment = .center
        hint.font = .preferredFont(forTextStyle: .subheadline)
        hint.adjustsFontForContentSizeCategory = true
        hint.numberOfLines = 0
        rows.axis = .vertical
        rows.spacing = 12
        rows.addArrangedSubview(hint)
        rows.translatesAutoresizingMaskIntoConstraints = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(rows)
        [home, title, scroll].forEach { view.addSubview($0) }
        let area = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            home.leadingAnchor.constraint(equalTo: area.leadingAnchor, constant: 12),
            home.topAnchor.constraint(equalTo: area.topAnchor, constant: 8),
            title.centerXAnchor.constraint(equalTo: area.centerXAnchor),
            title.centerYAnchor.constraint(equalTo: home.centerYAnchor),
            title.widthAnchor.constraint(lessThanOrEqualTo: area.widthAnchor, multiplier: 0.45),
            scroll.topAnchor.constraint(equalTo: home.bottomAnchor, constant: 8),
            scroll.bottomAnchor.constraint(equalTo: area.bottomAnchor, constant: -6),
            scroll.leadingAnchor.constraint(equalTo: area.leadingAnchor, constant: 14),
            scroll.trailingAnchor.constraint(equalTo: area.trailingAnchor, constant: -14),
            rows.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 4),
            rows.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -8),
            rows.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            rows.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor)
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        for row in rows.arrangedSubviews.dropFirst() { row.removeFromSuperview() }
        let progress = progressStore.load()
        for world in StoryWorld.allCases {
            let heading = UILabel()
            heading.text = L(world.titleKey)
            heading.font = .preferredFont(forTextStyle: .headline)
            heading.textColor = .white
            heading.accessibilityTraits.insert(.header)
            let stageRows = UIStackView()
            stageRows.axis = .vertical
            stageRows.spacing = 6
            stageRows.addArrangedSubview(heading)
            let stages = StoryCampaign.levels.filter { $0.id.world == world }
            for start in stride(from: 0, to: stages.count, by: 5) {
                let stagesOnRow = Array(stages[start..<min(start + 5, stages.count)])
                let buttons = stagesOnRow.map { stage in
                    makeStageButton(stage, unlocked: progress.isUnlocked(stage.id), stars: progress.bestStars(for: stage.id))
                }
                let line = UIStackView(arrangedSubviews: buttons)
                line.distribution = .fillEqually
                line.spacing = 6
                stageRows.addArrangedSubview(line)
            }
            rows.addArrangedSubview(stageRows)
        }
    }

    private func makeStageButton(_ stage: StoryStage, unlocked: Bool, stars: Int) -> UIButton {
        let label = stage.id.number.formatted()
        let button = UIButton(type: .system)
        ModeSelectionViewController.configure(button, title: label, systemIcon: unlocked ? nil : "lock.fill")
        var config = button.configuration ?? .plain()
        config.title = label
        config.image = unlocked ? nil : UIImage(systemName: "lock.fill")
        config.imagePadding = 3
        config.baseForegroundColor = .white
        config.subtitle = AdventureViewController.starsText(stars)
        config.titleAlignment = .center
        config.titlePadding = 3
        config.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var style = incoming
            style.font = .systemFont(ofSize: 13, weight: .semibold)
            style.foregroundColor = UIColor(red: 1, green: 0.80, blue: 0.42, alpha: 1)
            return style
        }
        button.configuration = config
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
        button.isEnabled = unlocked
        if !unlocked { button.alpha = 0.50 }
        let name = String.localizedStringWithFormat(L("story.level"), label)
        button.accessibilityLabel = unlocked ? name : name + ", " + L("story.locked")
        button.accessibilityValue = String.localizedStringWithFormat(L("story.score.stars"), stars.formatted())
        button.addAction(UIAction { [weak self] _ in self?.play(stage) }, for: .touchUpInside)
        return button
    }

    private func play(_ stage: StoryStage) {
        guard progressStore.load().isUnlocked(stage.id) else { return }
        let game = AdventureViewController(stage: stage, progressStore: progressStore, ads: ads)
        let container = PlayModeContainer(game: game, fromStory: true)
        container.modalPresentationStyle = .fullScreen
        present(container, animated: false)
    }

    @objc private func goBack() { dismiss(animated: false) }
}
