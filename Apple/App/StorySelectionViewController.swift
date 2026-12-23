import UIKit
import RexGameCore

final class StorySelectionViewController: UIViewController {
    private let progressStore: StoryProgressStore
    private let checkpointStore = ChapterCheckpointStore()
    private var currentColumns = 0
    private var selectedWorld: StoryWorld = .toyRoom
    private var worldButtons: [UIButton] = []
    private let rows = UIStackView()
    private let scroll = UIScrollView()

    init(progressStore: StoryProgressStore = StoryProgressStore()) {
        self.progressStore = progressStore
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }
    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.08, green: 0.12, blue: 0.20, alpha: 1)
        let home = UIButton(type: .system)
        home.accessibilityIdentifier = "story.home"
        ModeSelectionViewController.configure(home, title: L("mode.home"), systemIcon: "chevron.backward")
        home.setContentHuggingPriority(.required, for: .horizontal)
        home.addTarget(self, action: #selector(goBack), for: .touchUpInside)
        home.translatesAutoresizingMaskIntoConstraints = false
        let title = UILabel()
        title.text = L("mode.story")
        title.textAlignment = .center
        title.font = .preferredFont(forTextStyle: .title2)
        title.adjustsFontForContentSizeCategory = true
        title.numberOfLines = 0
        title.textColor = .white
        title.accessibilityTraits.insert(.header)
        title.translatesAutoresizingMaskIntoConstraints = false
        let hint = UILabel()
        hint.text = L("story.journey.pick")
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
        scroll.accessibilityIdentifier = "story.chapter.scroll"
        scroll.alwaysBounceVertical = false
        scroll.addSubview(rows)
        let header = UIStackView(arrangedSubviews: [home, title])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 12
        header.translatesAutoresizingMaskIntoConstraints = false
        let worlds = UIStackView()
        worlds.axis = .horizontal
        worlds.distribution = .fillEqually
        worlds.spacing = 8
        worlds.translatesAutoresizingMaskIntoConstraints = false
        for world in StoryWorld.allCases {
            let button = UIButton(type: .system)
            button.accessibilityIdentifier = "story.world.select.\(world.rawValue)"
            button.accessibilityLabel = L(world.titleKey)
            button.addAction(UIAction { [weak self] _ in self?.selectWorld(world) }, for: .touchUpInside)
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            worlds.addArrangedSubview(button)
            worldButtons.append(button)
        }
        updateWorldButtons()
        [header, worlds, scroll].forEach { view.addSubview($0) }
        let area = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: area.leadingAnchor, constant: 14),
            header.trailingAnchor.constraint(equalTo: area.trailingAnchor, constant: -14),
            header.topAnchor.constraint(equalTo: area.topAnchor, constant: 8),
            home.widthAnchor.constraint(lessThanOrEqualTo: header.widthAnchor, multiplier: 0.48),
            worlds.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 6),
            worlds.leadingAnchor.constraint(equalTo: area.leadingAnchor, constant: 14),
            worlds.trailingAnchor.constraint(equalTo: area.trailingAnchor, constant: -14),
            scroll.topAnchor.constraint(equalTo: worlds.bottomAnchor, constant: 6),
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

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        GameAudio.shared.beginMenu()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshWorlds(columns: preferredColumns)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let columns = preferredColumns
        if columns != currentColumns { refreshWorlds(columns: columns) }
    }

    private var preferredColumns: Int {
        if traitCollection.preferredContentSizeCategory.isAccessibilityCategory { return 2 }
        if view.bounds.width < 480 { return 2 }
        if view.bounds.width < 760 { return 3 }
        return 5
    }

    private func selectWorld(_ world: StoryWorld) {
        guard selectedWorld != world else { return }
        selectedWorld = world
        updateWorldButtons()
        refreshWorlds(columns: preferredColumns)
        view.layoutIfNeeded()
        scroll.setContentOffset(CGPoint(x: 0, y: -scroll.adjustedContentInset.top), animated: false)
    }

    private func updateWorldButtons() {
        for (world, button) in zip(StoryWorld.allCases, worldButtons) {
            let selected = selectedWorld == world
            var config = UIButton.Configuration.filled()
            config.title = L(world.titleKey)
            config.titleLineBreakMode = .byWordWrapping
            config.titleAlignment = .center
            config.baseBackgroundColor = selected
                ? UIColor(red: 0.42, green: 0.32, blue: 0.17, alpha: 1)
                : UIColor(red: 0.18, green: 0.26, blue: 0.37, alpha: 1)
            config.baseForegroundColor = selected ? UIColor(red: 1, green: 0.87, blue: 0.58, alpha: 1) : .white
            config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
            config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var style = incoming
                style.font = .preferredFont(forTextStyle: .footnote)
                return style
            }
            button.configuration = config
            if selected { button.accessibilityTraits.insert(.selected) }
            else { button.accessibilityTraits.remove(.selected) }
        }
    }

    private func refreshWorlds(columns: Int) {
        currentColumns = columns
        for row in rows.arrangedSubviews.dropFirst() { row.removeFromSuperview() }
        let progress = progressStore.load()
        let chapters = StoryCampaign.levels
        let journey = UILabel()
        journey.font = .preferredFont(forTextStyle: .headline)
        journey.adjustsFontForContentSizeCategory = true
        journey.textColor = UIColor(red: 1, green: 0.82, blue: 0.48, alpha: 1)
        journey.textAlignment = .center
        journey.numberOfLines = 0
        let earnedStars = chapters.reduce(0) { $0 + progress.bestStars(for: $1.id) }
        let totals = String.localizedStringWithFormat(L("story.journey.total"), progress.cleared.count.formatted(), chapters.count.formatted(), earnedStars.formatted())
        if let next = StoryMilestone.allCases.first(where: { !$0.unlocked(in: progress) }) {
            let chapter = String.localizedStringWithFormat(L("story.level"), next.earnedAfter.number.formatted()) + " · " + String.localizedStringWithFormat(L("story.milestone.stars"), next.requiredStars.formatted())
            journey.text = totals + "\n" + String.localizedStringWithFormat(L("story.milestone.next"), L(next.titleKey), L(next.earnedAfter.world.titleKey) + " · " + chapter)
        } else {
            journey.text = totals + "\n" + L("story.milestone.allEarned")
        }
        journey.accessibilityIdentifier = "story.journey.progress"
        rows.addArrangedSubview(journey)
        for world in [selectedWorld] {
            let stages = StoryCampaign.levels.filter { $0.id.world == world }
            let heading = UILabel()
            heading.text = L(world.titleKey)
            heading.font = .preferredFont(forTextStyle: .headline)
            heading.adjustsFontForContentSizeCategory = true
            heading.textColor = .white
            heading.numberOfLines = 0
            heading.accessibilityTraits.insert(.header)
            let completed = stages.filter { progress.bestStars(for: $0.id) > 0 }.count
            let summary = UILabel()
            summary.text = String.localizedStringWithFormat(L("story.world.progress"),
                                completed.formatted(), stages.count.formatted())
            summary.font = .preferredFont(forTextStyle: .footnote)
            summary.adjustsFontForContentSizeCategory = true
            summary.textColor = UIColor(white: 0.88, alpha: 1)
            summary.numberOfLines = 0
            let worldCopy = UILabel()
            worldCopy.text = L("story.journey.world.\(world.rawValue)")
            worldCopy.font = .preferredFont(forTextStyle: .footnote)
            worldCopy.adjustsFontForContentSizeCategory = true
            worldCopy.textColor = UIColor(white: 0.94, alpha: 1)
            worldCopy.numberOfLines = 0
            let names = ["ToyRoomBackdrop", "PillowForestBackdrop", "NightStationBackdrop"]
            let portrait = UIImageView(image: UIImage(named: names[world.rawValue - 1]))
            portrait.contentMode = .scaleAspectFill
            portrait.clipsToBounds = true
            portrait.layer.cornerRadius = 8
            portrait.isAccessibilityElement = false
            portrait.widthAnchor.constraint(equalToConstant: 84).isActive = true
            portrait.heightAnchor.constraint(equalToConstant: 58).isActive = true
            let description = UIStackView(arrangedSubviews: [heading, worldCopy, summary])
            description.axis = .vertical
            description.spacing = 3
            let banner = UIStackView(arrangedSubviews: [portrait, description])
            banner.axis = .horizontal
            banner.alignment = .center
            banner.spacing = 10
            let progressTrack = UIProgressView(progressViewStyle: .default)
            progressTrack.progressTintColor = UIColor(red: 1, green: 0.78, blue: 0.40, alpha: 1)
            progressTrack.trackTintColor = UIColor(white: 1, alpha: 0.16)
            progressTrack.progress = Float(completed) / Float(max(1, stages.count))
            progressTrack.isAccessibilityElement = false // summary announces the same state
            let stageRows = UIStackView(arrangedSubviews: [banner, progressTrack])
            stageRows.axis = .vertical
            stageRows.spacing = 8
            stageRows.setCustomSpacing(8, after: banner)
            stageRows.isLayoutMarginsRelativeArrangement = true
            stageRows.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
            stageRows.backgroundColor = UIColor(red: 0.13, green: 0.20, blue: 0.30, alpha: 1)
            stageRows.layer.cornerRadius = 18
            for start in stride(from: 0, to: stages.count, by: columns) {
                let stagesOnRow = Array(stages[start..<min(start + columns, stages.count)])
                var cells: [UIView] = stagesOnRow.map { stage in
                    let unlocked = progress.isUnlocked(stage.id)
                    let saved = unlocked ? checkpointStore.load(for: stage.id) : nil
                    return makeStageButton(stage, unlocked: unlocked, stars: progress.bestStars(for: stage.id), saved: saved)
                }
                while cells.count < columns { cells.append(UIView()) }
                let line = UIStackView(arrangedSubviews: cells)
                line.distribution = .fillEqually
                line.spacing = 6
                stageRows.addArrangedSubview(line)
            }
            for milestone in StoryMilestone.allCases where milestone.earnedAfter.world == world {
                let earned = milestone.unlocked(in: progress)
                let reward = UILabel()
                reward.font = .preferredFont(forTextStyle: .footnote)
                reward.adjustsFontForContentSizeCategory = true
                reward.textColor = earned ? UIColor(red: 0.72, green: 1, blue: 0.77, alpha: 1) : UIColor(white: 0.88, alpha: 1)
                reward.numberOfLines = 0
                let label = String.localizedStringWithFormat(L("story.level"), milestone.earnedAfter.number.formatted()) + " · " + String.localizedStringWithFormat(L("story.milestone.stars"), milestone.requiredStars.formatted())
                let status = L(earned ? "story.milestone.earned" : "story.milestone.locked")
                reward.text = (earned ? "✓ " : "◇ ") + L(milestone.titleKey) + " · " + label + " · " + status + "\n" + L(milestone.detailKey)
                reward.accessibilityIdentifier = "story.milestone." + milestone.rawValue
                stageRows.addArrangedSubview(reward)
            }
            rows.addArrangedSubview(stageRows)
        }
    }

    private func makeStageButton(_ stage: StoryStage, unlocked: Bool, stars: Int, saved: ChapterCheckpoint?) -> UIButton {
        let label = stage.id.number.formatted()
        let button = UIButton(type: .system)
        button.accessibilityIdentifier = "stage-\(stage.id.world.rawValue)-\(stage.id.number)"
        // Use one configuration title only; a legacy setTitle call overrides
        // authored chapter names on some UIKit versions.
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = saved != nil
            ? UIColor(red: 0.22, green: 0.37, blue: 0.39, alpha: 1)
            : (stars > 0 ? UIColor(red: 0.25, green: 0.32, blue: 0.23, alpha: 1)
                         : UIColor(red: 0.17, green: 0.26, blue: 0.37, alpha: 1))
        let chapterKey = stage.titleKey
        let translatedTitle = L(chapterKey)
        let chapterTitle = translatedTitle == chapterKey
            ? String.localizedStringWithFormat(L("story.level"), label) : translatedTitle
        config.title = chapterTitle
        config.titleLineBreakMode = .byWordWrapping
        config.subtitleLineBreakMode = .byWordWrapping
        config.image = unlocked
            ? (saved != nil ? UIImage(systemName: "play.circle.fill") : (stars > 0 ? UIImage(systemName: "checkmark.seal.fill") : nil))
            : UIImage(systemName: "lock.fill")
        config.imagePadding = 3
        config.baseForegroundColor = .white
        let score = AdventureViewController.starsText(stars)
        let countLabel = String.localizedStringWithFormat(L("story.level"), label)
        let heartBadge = saved.map { " · ♥ " + $0.remainingHearts.formatted() } ?? ""
        let milestoneBadge = StoryMilestone.allCases.contains(where: { $0.earnedAfter == stage.id }) ? " · ◇" : ""
        config.subtitle = unlocked ? (countLabel + " · " + score + heartBadge + milestoneBadge) : countLabel + milestoneBadge
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 5, bottom: 8, trailing: 5)
        config.titleAlignment = .center
        config.titlePadding = 3
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var style = incoming
            style.font = .preferredFont(forTextStyle: .subheadline)
            style.foregroundColor = UIColor(white: 0.96, alpha: 1)
            return style
        }
        config.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var style = incoming
            style.font = .preferredFont(forTextStyle: .caption1)
            style.foregroundColor = UIColor(red: 1, green: 0.80, blue: 0.42, alpha: 1)
            return style
        }
        button.configuration = config
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 64).isActive = true
        button.isEnabled = unlocked
        // Disabled style and the lock icon indicate the state; avoid
        // multiplying it by a second alpha reduction that obscures labels.
        let name = [L(stage.id.world.titleKey), countLabel, chapterTitle].joined(separator: " · ")
        button.accessibilityLabel = unlocked ? name : name + ", " + L("story.locked")
        let starsDescription = String.localizedStringWithFormat(L("story.score.stars"), stars.formatted())
        if let saved {
            let room = String.localizedStringWithFormat(L("story.room.number"),
                               (saved.roomIndex + 1).formatted(), stage.rooms.count.formatted())
            let lives = String.localizedStringWithFormat(L("story.hearts.count"), saved.remainingHearts.formatted())
            button.accessibilityValue = [L("story.checkpoint.continue"), room, lives, starsDescription].joined(separator: " · ")
        } else {
            button.accessibilityValue = unlocked ? starsDescription : nil
        }
        button.addAction(UIAction { [weak self] _ in self?.play(stage) }, for: .touchUpInside)
        return button
    }

    private func play(_ stage: StoryStage) {
        guard progressStore.load().isUnlocked(stage.id) else { return }
        let game = AdventureViewController(stage: stage, progressStore: progressStore)
        let container = PlayModeContainer(game: game, fromStory: true)
        container.modalPresentationStyle = .fullScreen
        present(container, animated: false)
    }

    @objc private func goBack() { dismiss(animated: false) }
}
