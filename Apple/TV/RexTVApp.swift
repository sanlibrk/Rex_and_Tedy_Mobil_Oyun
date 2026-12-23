#if os(tvOS)
import SwiftUI
import SpriteKit
import RexGameCore

@main
struct RexTVApp: App {
    var body: some Scene {
        WindowGroup { TVRootView() }
    }
}

private enum TVRoute: Identifiable {
    case story(StoryStageID), endless(RunCharacter)
    var id: String {
        switch self {
        case let .story(id): return "story-\(id.world.rawValue)-\(id.number)"
        case let .endless(character): return "endless-\(character.rawValue)"
        }
    }
}

@MainActor
private struct TVRootView: View {
    @State private var route: TVRoute?
    @State private var selectingStory = false
    @State private var showingPrivacy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var launchStarted = false
    @State private var launchComplete = false
    @State private var brandRevealed = false
    @State private var soundEnabled = true
    @State private var musicEnabled = true
    private let progress = StoryProgressStore()
    private let checkpoints = ChapterCheckpointStore()
    private let records = EndlessRecordStore()

    var body: some View {
        Group {
            if !launchComplete {
                startup
            } else if let route {
                TVPlayView(route: route) { self.route = nil }
                    .id(route.id)
            } else {
                ZStack {
                    Color(red: 0.055, green: 0.09, blue: 0.16).ignoresSafeArea()
                    GeometryReader { geo in
                        Image("MainMenuBackdrop").resizable().scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height).clipped()
                            .accessibilityHidden(true)
                    }.ignoresSafeArea()
                    Color.black.opacity(0.66).ignoresSafeArea()
                    if selectingStory { storyPicker }
                    else { menu }
                }
                .onAppear {
                    soundEnabled = GameAudio.shared.enabled
                    musicEnabled = GameAudio.shared.musicEnabled
                    GameAudio.shared.beginMenu()
                }
                .alert(L("privacy.title"), isPresented: $showingPrivacy) {
                    Button(L("privacy.close"), role: .cancel) {}
                } message: { Text(L("privacy.body")) }
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: route?.id) { value in
            if value != nil { GameAudio.shared.stopMenu() }
        }
    }

    private var startup: some View {
        ZStack {
            GeometryReader { geo in
                Image("MainMenuBackdrop").resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
                    .accessibilityHidden(true)
            }.ignoresSafeArea()
            Color(red: 0.025, green: 0.05, blue: 0.105).opacity(0.73).ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "sparkle").font(.system(size: 45, weight: .medium))
                    .foregroundColor(.yellow).accessibilityHidden(true)
                ZStack {
                    Circle().fill(Color.yellow.opacity(0.10)).frame(width: 370)
                        .overlay(Circle().stroke(Color.yellow.opacity(0.24), lineWidth: 3))
                        .scaleEffect(brandRevealed || reduceMotion ? 1 : 0.85)
                        .accessibilityHidden(true)
                    HStack(spacing: 24) {
                        Image("Rex").resizable().scaledToFit().frame(width: 240, height: 240)
                            .offset(x: brandRevealed || reduceMotion ? 0 : -115)
                        Image("Teddy").resizable().scaledToFit().frame(width: 240, height: 240)
                            .offset(x: brandRevealed || reduceMotion ? 0 : 115)
                    }
                    .opacity(brandRevealed || reduceMotion ? 1 : 0)
                    .accessibilityHidden(true)
                }
                Text("Rex & Teddy").font(.system(size: 76, weight: .heavy))
                    .foregroundColor(.white).accessibilityAddTraits(.isHeader)
                    .opacity(brandRevealed || reduceMotion ? 1 : 0)
            }
            .accessibilityIdentifier("launch.intro")
        }
        .onAppear {
            guard !launchStarted else { return }
            launchStarted = true
            GameAudio.shared.beginStartup()
            if reduceMotion {
                brandRevealed = true
            } else {
                withAnimation(.spring(response: 0.82, dampingFraction: 0.78)) { brandRevealed = true }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 1.10 : 1.65)) {
                if reduceMotion { launchComplete = true }
                else { withAnimation(.easeInOut(duration: 0.28)) { launchComplete = true } }
            }
        }
    }

    private var menu: some View {
        VStack(spacing: 28) {
            Text("Rex & Teddy").font(.system(size: 76, weight: .heavy)).foregroundColor(.white)
            if let save = checkpoints.latest(), progress.load().isUnlocked(save.stageID) {
                Button(L("story.checkpoint.continue")) { route = .story(save.stageID) }
            }
            Button(L("mode.story")) { selectingStory = true }
            HStack(spacing: 44) {
                ForEach(RunCharacter.allCases, id: \.rawValue) { character in
                    Button {
                        route = .endless(character)
                    } label: {
                        VStack {
                            Text(L("mode.endless") + " · " + (character == .rex ? "Rex" : "Teddy"))
                            Text(String.localizedStringWithFormat(L("endless.best"), records.best(for: character).formatted()))
                                .font(.caption)
                        }
                    }
                }
            }
            HStack(spacing: 22) {
                Button(L(soundEnabled ? "audio.effectsOn" : "audio.effectsOff")) {
                    GameAudio.shared.enabled.toggle()
                    soundEnabled = GameAudio.shared.enabled
                }.accessibilityIdentifier("audio.effects")
                Button(L(musicEnabled ? "audio.musicOn" : "audio.musicOff")) {
                    GameAudio.shared.musicEnabled.toggle()
                    musicEnabled = GameAudio.shared.musicEnabled
                }.accessibilityIdentifier("audio.music")
                Button(L("privacy.title")) { showingPrivacy = true }
            }
            Text(PL("platform.controller.required")).font(.callout)
                .multilineTextAlignment(.center).foregroundColor(.white.opacity(0.88))
        }
        .padding(40)
    }

    private var storyPicker: some View {
        VStack(alignment: .leading, spacing: 20) {
            Button(L("mode.home")) { selectingStory = false }
            Text(L("mode.story")).font(.largeTitle.bold())
            if let next = StoryMilestone.allCases.first(where: { !$0.unlocked(in: progress.load()) }) {
                Text(String.localizedStringWithFormat(L("story.milestone.next"), L(next.titleKey),
                    L(next.earnedAfter.world.titleKey) + " · " + String.localizedStringWithFormat(L("story.level"), next.earnedAfter.number.formatted()) + " · " + String.localizedStringWithFormat(L("story.milestone.stars"), next.requiredStars.formatted())))
                    .font(.caption).foregroundColor(.yellow)
            } else {
                Text(L("story.milestone.allEarned")).font(.caption).foregroundColor(.yellow)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    ForEach(StoryWorld.allCases, id: \.rawValue) { world in
                        Text(L(world.titleKey)).font(.title2.bold())
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: 5), spacing: 24) {
                            ForEach(StoryCampaign.levels.filter { $0.id.world == world }, id: \.id) { stage in
                                Button {
                                    route = .story(stage.id)
                                } label: {
                                    VStack {
                                        Text(String.localizedStringWithFormat(L("story.level"), stage.id.number.formatted()))
                                        Text(L(stage.titleKey)).font(.caption).lineLimit(2)
                                        Text(progress.load().isUnlocked(stage.id)
                                             ? String(repeating: "★", count: progress.load().bestStars(for: stage.id))
                                               + String(repeating: "☆", count: 3 - progress.load().bestStars(for: stage.id))
                                             : L("story.locked"))
                                            .font(.caption)
                                    }.frame(maxWidth: .infinity)
                                }.disabled(!progress.load().isUnlocked(stage.id))
                            }
                        }
                        ForEach(StoryMilestone.allCases.filter { $0.earnedAfter.world == world }, id: \.rawValue) { milestone in
                            let earned = milestone.unlocked(in: progress.load())
                            Text((earned ? "✓ " : "◇ ") + L(milestone.titleKey) + " · " +
                                L(earned ? "story.milestone.earned" : "story.milestone.locked") + " · " + String.localizedStringWithFormat(L("story.milestone.stars"), milestone.requiredStars.formatted()) + " · " + L(milestone.detailKey))
                                .font(.caption).foregroundColor(earned ? .green : .white)
                        }
                    }
                }.padding(12)
            }
        }
        .padding(54)
        .onExitCommand { selectingStory = false }
    }
}

@MainActor
private struct TVPlayView: View {
    @StateObject private var state: TVPlaySession
    @Environment(\.scenePhase) private var appPhase
    @FocusState private var playingFocused: Bool
    private let home: () -> Void

    init(route: TVRoute, home: @escaping () -> Void) {
        _state = StateObject(wrappedValue: TVPlaySession(route: route))
        self.home = home
    }

    var body: some View {
        ZStack {
            SpriteView(scene: state.scene)
                .ignoresSafeArea()
                .focusable(state.panel == nil)
                .focused($playingFocused)
            VStack {
                HStack(alignment: .top) {
                    Text(state.counters).font(.title3.monospacedDigit().weight(.bold))
                        .padding(14).background(Color.black.opacity(0.75)).cornerRadius(12)
                    Spacer()
                    Text(PL("platform.controller.pause")).font(.callout)
                        .padding(10).background(Color.black.opacity(0.75)).cornerRadius(10)
                }
                Spacer()
                VStack(spacing: 9) {
                    if !state.hint.isEmpty {
                        Text(state.hint).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                    }
                    Text(PL("platform.controller.mapping")).font(.caption).multilineTextAlignment(.center)
                }
                .padding(16).background(Color.black.opacity(0.8)).cornerRadius(12)
            }.padding(36).allowsHitTesting(false)
            if let panel = state.panel {
                Color.black.opacity(0.62).ignoresSafeArea().accessibilityHidden(true)
                VStack(spacing: 20) {
                    Text(panel.title).font(.largeTitle.bold())
                    Text(panel.message).font(.title3).multilineTextAlignment(.center)
                    if !state.connected {
                        Text(PL("platform.controller.required")).font(.callout).foregroundColor(.yellow)
                    }
                    Button(panel.actionTitle) { state.primary() }.disabled(!state.connected)
                    if panel.paused {
                        Button(L("pause.restart")) { state.requestRestart() }
                    }
                    HStack {
                        Button(L(state.soundEnabled ? "pause.soundOn" : "pause.soundOff")) { state.toggleSound() }
                        Button(L(state.musicEnabled ? "audio.musicOn" : "audio.musicOff")) { state.toggleMusic() }
                    }
                    Button(L("pause.exit")) { state.deactivate(); home() }
                }
                .padding(38).frame(maxWidth: 1150)
                .background(Color.black.opacity(0.9)).cornerRadius(25)
            }
        }
        .onAppear { state.activate(); playingFocused = state.panel == nil }
        .onDisappear { state.deactivate() }
        .onChange(of: state.panel == nil) { playing in playingFocused = playing }
        .onChange(of: appPhase) { if $0 != .active { state.pause() } }
        .onExitCommand { if state.panel == nil { state.pause() } else { state.deactivate(); home() } }
        .onPlayPauseCommand { if state.panel == nil { state.pause() } else if state.panel?.paused == true { state.primary() } }
        .confirmationDialog(L("pause.restart"), isPresented: $state.confirmRestart, titleVisibility: .visible) {
            Button(L("pause.restart"), role: .destructive) { state.restartChapter() }
            Button(L("pause.cancel"), role: .cancel) {}
        } message: { Text(L("pause.confirm")) }
    }
}

/// TV UI drives the actual same fixed-step scenarios, scores and safe room checkpoints.
@MainActor
private final class TVPlaySession: ObservableObject, AdventureSceneHUD {
    struct Panel {
        let title: String
        let message: String
        let actionTitle: String
        let paused: Bool
    }

    @Published var panel: Panel?
    @Published var counters = ""
    @Published var hint = ""
    @Published var connected = false
    @Published var soundEnabled = true
    @Published var musicEnabled = true
    @Published var confirmRestart = false
    let scene: SKScene
    private var adventure: AdventureScene?
    private var endless: EndlessScene?
    private var stage: StoryStage?
    private var runner: RunCharacter?
    private var started = false
    private var active = false
    private var airJump = false
    private var shield = false
    private var lastCounters = (buttons: 0, seconds: 0)
    private var securedCompletion: (stageID: StoryStageID, result: StoryStageResult, newAbilities: [StoryMilestone])?
    private var primaryAction: (() -> Void)?
    private let input = GameControllerInput()
    private let progress = StoryProgressStore()
    private let checkpoints = ChapterCheckpointStore()
    private let records = EndlessRecordStore()

    init(route: TVRoute) {
        switch route {
        case let .story(id):
            let view = AdventureScene(size: CGSize(width: 1280, height: 720))
            scene = view; adventure = view
            stage = StoryCampaign.stage(id)
        case let .endless(character):
            let view = EndlessScene(character: character, seed: UInt64.random(in: UInt64.min...UInt64.max))
            scene = view; endless = view; runner = character
        }
        scene.scaleMode = .resizeFill
        if let view = adventure, let stage {
            view.configure(stage: stage, checkpoint: checkpoints.load(for: stage.id), progress: progress.load())
            view.hud = self
            show(phase: .intro)
        }
        if let view = endless {
            view.onChange = { [weak self] phase, score in self?.showEndless(phase: phase, score: score) }
            showEndless(phase: .ready, score: 0)
        }
    }

    func activate() {
        guard !active else { return }
        active = true
        soundEnabled = GameAudio.shared.enabled
        musicEnabled = GameAudio.shared.musicEnabled
        GameAudio.shared.beginGameplay()
        connected = GameControllerInput.hasExtendedGamepad
        input.onKey = { [weak self] key, pressed in self?.dispatch(key, pressed: pressed) }
        input.onConnection = { [weak self] available in
            guard let self else { return }
            self.connected = available
            if !available { self.pause() }
        }
        input.start()
        save()
    }

    func deactivate() {
        guard active else { return }
        active = false
        input.stop()
        adventure?.suspendForMenu(true)
        endless?.suspendForMenu(true)
        save()
        GameAudio.shared.endGameplay()
    }

    private func dispatch(_ key: GameControllerInput.Key, pressed: Bool) {
        guard active else { return }
        if key == .pause {
            if pressed && panel == nil { pause() }
            return
        }
        guard panel == nil else { return }
        if let adventure {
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
            adventure.setController(action, pressed: pressed)
        } else if pressed {
            if key == .jump { endless?.jump() }
            else if key == .fire || key == .interact { endless?.skill() }
        }
    }

    private func display(_ title: String, _ message: String, _ actionTitle: String,
                         paused: Bool = false, action: @escaping () -> Void) {
        input.discardHeldInput()
        panel = Panel(title: title, message: message, actionTitle: actionTitle, paused: paused)
        primaryAction = action
    }

    func primary() {
        guard connected else { return }
        let action = primaryAction
        primaryAction = nil
        panel = nil
        input.discardHeldInput()
        action?()
    }

    func pause() {
        guard panel == nil else { return }
        input.discardHeldInput()
        adventure?.suspendForMenu(true)
        endless?.suspendForMenu(true)
        GameAudio.shared.pauseGameplay()
        save()
        display(L("pause.title"), "", L("pause.resume"), paused: true) { [weak self] in
            self?.adventure?.suspendForMenu(false)
            self?.endless?.suspendForMenu(false)
            GameAudio.shared.beginGameplay()
        }
    }

    func toggleSound() {
        GameAudio.shared.enabled.toggle()
        soundEnabled = GameAudio.shared.enabled
    }

    func toggleMusic() {
        GameAudio.shared.musicEnabled.toggle()
        musicEnabled = GameAudio.shared.musicEnabled
    }

    func requestRestart() { confirmRestart = true }

    func restartChapter() {
        panel = nil
        primaryAction = nil
        input.discardHeldInput()
        adventure?.suspendForMenu(false)
        endless?.suspendForMenu(false)
        GameAudio.shared.beginGameplay()
        if let adventure {
            started = false
            adventure.reset()
            save()
        } else { endless?.restartCurrentRun() }
    }

    func show(phase: Phase) {
        guard let view = adventure, let stage else { return }
        let room = String.localizedStringWithFormat(L("story.room.number"), view.roomNumber.formatted(), view.roomCount.formatted())
        let clue = view.roomObjective.hintKey.map(L) ?? L("hint.button")
        switch phase {
        case .intro:
            if view.resumeLossReasonKey != nil || view.resumedExhaustedChapter {
                let exhausted = view.resumedExhaustedChapter
                let reason = view.resumeLossReasonKey.map(L) ?? ""
                let retry = exhausted ? L("story.hearts.exhausted") :
                    String.localizedStringWithFormat(L("story.hearts.retry"), view.remainingHearts.formatted())
                let checkpoint = String.localizedStringWithFormat(L("story.route.resumeRoom"),
                    (exhausted ? 1 : view.roomNumber).formatted(), view.roomCount.formatted())
                display(L("lost.title"), [reason, retry, checkpoint].filter { !$0.isEmpty }.joined(separator: "\n"),
                        L(exhausted ? "pause.restart" : "lost.retry")) { [weak self, weak view] in
                    self?.started = true
                    view?.begin()
                }
            } else if view.isFinalRescueRoom {
                display(L("story.final.rescue.title"), L("story.final.rescue.body"), L("story.room.continue")) { [weak self, weak view] in
                    self?.started = true
                    view?.begin()
                }
            } else if view.isTeddyRescueBeat && view.roomNumber > 1 {
                display(L("story.forest.rescue.title"), L("story.forest.rescue.body"), L("story.room.continue")) { [weak self, weak view] in
                    self?.started = true
                    view?.begin()
                }
            } else if started && view.roomNumber > 1 && connected && panel == nil {
                view.begin()
            } else {
                let chapterIntro = stage.id == StoryCampaign.first.id ? L("intro.body") : L(stage.titleKey + ".intro")
                let narrative = view.roomNumber == 1 ? chapterIntro + "\n" : ""
                display(view.roomNumber == 1 ? L(stage.titleKey) : (view.roomObjective.introKey.map(L) ?? L(stage.titleKey)),
                        narrative + room + " · " + clue,
                        L("story.room.continue")) { [weak self, weak view] in
                    self?.started = true
                    view?.begin()
                }
            }
        case .findButton: hint = room + " · " + clue
        case .findPlank: hint = room + " · " + L("hint.plank")
        case .repairBridge: hint = room + " · " + (view.roomObjective.hintKey.map(L) ?? L(stage.objective.interactionHintKey))
        case .escape: hint = room + " · " + L("story.chase.hint")
        case .lost:
            let exhausted = view.remainingHearts == 0
            let detail = exhausted ? L("story.hearts.exhausted") :
                String.localizedStringWithFormat(L("story.hearts.retry"), view.remainingHearts.formatted())
            let checkpoint = String.localizedStringWithFormat(L("story.route.resumeRoom"),
                (exhausted ? 1 : view.roomNumber).formatted(), view.roomCount.formatted())
            display(L("lost.title"), L(view.lossReasonKey) + "\n" + detail + "\n" + checkpoint,
                    L(exhausted ? "pause.restart" : "lost.retry")) { [weak self, weak view] in
                if exhausted { self?.started = false }
                view?.restart()
            }
        case .finished:
            let result = stage.ratingRules.rate(activeTime: view.stageActiveTime, buttonsCollected: view.stageButtonsCollected)
            if securedCompletion?.stageID != stage.id || securedCompletion?.result != result {
                secureStageCompletion(stage: stage, result: result)
            }
            let completed = progress.load()
            let newAbilities = securedCompletion?.newAbilities ?? []
            securedCompletion = nil
            let unlockedNotice = newAbilities.map { ability in
                L("story.milestone.unlocked") + " · " + L(ability.titleKey) + "\n" + L(ability.detailKey)
            }.joined(separator: "\n")
            let missed = StoryMilestone.allCases.first { $0.earnedAfter == stage.id && !$0.unlocked(in: completed) }
            let masteryNote = result.stars > 0 ? missed.map {
                String.localizedStringWithFormat(L("story.milestone.notYet"), L($0.titleKey), $0.requiredStars.formatted())
            } : nil
            let rewardNote = [unlockedNotice, masteryNote ?? ""].filter { !$0.isEmpty }.map { "\n" + $0 }.joined()
            let stars = result.stars.formatted() + " / 3 ★"
            if result.stars > 0, let next = StoryCampaign.next(after: stage.id), completed.isUnlocked(next.id) {
                display(L("story.cleared"), stars + " · " + (stage.completionStoryKey.map(L) ?? L("story.unlocked")) + rewardNote, L("story.next")) { [weak self, weak view] in
                    self?.stage = next
                    self?.started = false
                    view?.configure(stage: next, checkpoint: self?.checkpoints.load(for: next.id), progress: self?.progress.load() ?? StoryProgress())
                    self?.save()
                }
            } else {
                let title = result.stars == 0 ? L("story.score.notPassed") :
                    L(stage.isFinale ? "story.complete" : "story.cleared")
                let detail = result.stars == 0
                    ? String.localizedStringWithFormat(L("story.score.minimum"), stage.ratingRules.minimumButtonsForOneStar.formatted())
                    : (stage.completionStoryKey.map(L) ?? "")
                display(title, stars + " · " + detail + rewardNote, L("finished.replay")) { [weak self] in self?.restartChapter() }
            }
        }
    }

    func updateRunHUD(buttons: Int, seconds: Int) {
        guard let view = adventure, let stage else { return }
        lastCounters = (buttons, seconds)
        let lives = String.localizedStringWithFormat(L("story.hearts.count"), view.remainingHearts.formatted())
        let clock = String(format: "%d:%02d", seconds / 60, seconds % 60)
        counters = lives + " · " + String.localizedStringWithFormat(L("story.score.metrics"),
            buttons.formatted(), stage.ratingRules.totalButtons.formatted(), clock)
            + (airJump ? " ↑" : "") + (shield ? " ◈" : "")
            + view.availableMilestoneReserves.map { " " + $0.glyph }.joined()
            + " · " + String.localizedStringWithFormat(L("story.combat.ammo"), view.fireAmmo.formatted(), view.fireAmmoCapacity.formatted())
            + (view.stageEnemiesDefeated > 0 ? " · " + String.localizedStringWithFormat(L("story.combat.enemyCount"), view.stageEnemiesDefeated.formatted()) : "")
    }
    func updateCombatHUD(ammo: Int, enemies: Int) {
        updateRunHUD(buttons: lastCounters.buttons, seconds: lastCounters.seconds)
    }
    func updatePowerHUD(airJump: Bool, shield: Bool) {
        self.airJump = airJump; self.shield = shield
        updateRunHUD(buttons: lastCounters.buttons, seconds: lastCounters.seconds)
    }
    func didLightRoomLamp() { if let stage { hint = L(stage.objective.interactionHintKey) } }
    func updateRelayHUD(hero: RelayHero, expected: RelayHero?) {
        guard let objective = adventure?.roomObjective else { return }
        let name = hero == .rex ? "Rex" : "Teddy"
        if objective.isRelay || objective.isGuardian {
            hint = name + " · " +
                (expected.map { L(objective.hintKey ?? stage?.objective.interactionHintKey ?? "story.intro") + " · " + ($0 == .rex ? "Rex" : "Teddy") } ??
                 L("story.room.relay.complete"))
        } else {
            hint = name + " · " + L(objective.hintKey ?? stage?.objective.interactionHintKey ?? "story.intro")
        }
    }
    func checkpointChanged(_ checkpoint: ChapterCheckpoint) { checkpoints.save(checkpoint) }

    func secureStageCompletion(stage: StoryStage, result: StoryStageResult) {
        if securedCompletion?.stageID == stage.id && securedCompletion?.result == result { return }
        var completed = progress.load()
        let previous = completed.earnedAbilities
        if completed.record(result, for: stage.id) { progress.save(completed) }
        checkpoints.clear(for: stage.id)
        adventure?.setCampaignProgress(completed)
        let earned = StoryMilestone.allCases.filter {
            completed.earnedAbilities.contains($0) && !previous.contains($0)
        }
        securedCompletion = (stage.id, result, earned)
    }

    private func showEndless(phase: EndlessPhase, score: Int) {
        counters = String.localizedStringWithFormat(L("endless.points"), score.formatted())
        guard let character = runner else { return }
        switch phase {
        case .ready:
            display(L("mode.endless"), L("endless.tip"), L("endless.start")) { [weak self] in self?.endless?.start() }
        case .running:
            hint = "" // live scene renders hearts, energy, zone, combo and obstacle cues
        case .finished:
            let best = records.record(score, for: character)
            let summary = endless?.summaryText ?? ""
            display(L("endless.finish"), summary + "\n" + String.localizedStringWithFormat(L("endless.best"), best.formatted()),
                    L("lost.retry")) { [weak self] in self?.endless?.retry() }
        }
    }

    private func save() {
        if let checkpoint = adventure?.safeCheckpoint() { checkpoints.save(checkpoint) }
    }
}
#endif
