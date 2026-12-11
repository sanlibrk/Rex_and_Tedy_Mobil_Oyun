import UIKit
import RexGameCore

/// The shared in-memory session gate across Story and Endless Run.
/// The default composition has no provider, connectivity check, or consent
/// subsystem; as shipped by this change it never presents or requests an ad.
@MainActor
final class GameBreakAdHost {
    private let beginStagingPreload: () -> Void
    private let policy: AutomaticBreakAds
    private let online: () -> Bool
    private let eligibility: () -> BreakAdContext.Eligibility
    private let provider: (UIViewController) -> PreparedBreakAdProviding?

    init(
        policy: AutomaticBreakAds = AutomaticBreakAds(),
        online: @escaping () -> Bool = { false },
        eligibility: @escaping () -> BreakAdContext.Eligibility = { .unknown },
        provider: @escaping (UIViewController) -> PreparedBreakAdProviding? = { _ in nil },
        beginStagingPreload: @escaping () -> Void = {}
    ) {
        self.policy = policy
        self.online = online
        self.eligibility = eligibility
        self.provider = provider
        self.beginStagingPreload = beginStagingPreload
    }

    static func configuredForRunningBuild() -> GameBreakAdHost {
        #if DEBUG && REX_AD_INTEGRATION && targetEnvironment(simulator)
        if RexSuperAwesomeStage.isExplicitlyEnabled {
            let stage = RexSuperAwesomeStage()
            return GameBreakAdHost(
                online: { stage.isOnline },
                eligibility: { .approved }, // Isolated public test creative only.
                provider: { stage.presenter(from: $0) },
                beginStagingPreload: { stage.preloadOnceWhenOnline() }
            )
        }
        #endif
        return GameBreakAdHost()
    }

    fileprivate static func isPlayableForeground(_ controller: UIViewController) -> Bool {
        guard UIApplication.shared.applicationState == .active,
              let window = controller.viewIfLoaded?.window, window.isKeyWindow else { return false }
        // This app still supports its original AppDelegate window lifecycle.
        // A scene-backed window must separately be the active scene.
        return window.windowScene.map { $0.activationState == .foregroundActive } ?? true
    }

    #if DEBUG && REX_AD_INTEGRATION && targetEnvironment(simulator)
    private var didStartProof = false
    private func startStagingProof(from controller: UIViewController) {
        guard RexStagingProof.isEnabled, !didStartProof else { return }
        didStartProof = true
        pollStagingProof(from: controller, remaining: 25)
    }

    private func pollStagingProof(from controller: UIViewController, remaining: Int) {
        switch RexStagingProof.state {
        case .loaded:
            // Two labelled synthetic results, only after the load was observed.
            // This independently exercises the same policy and presenter as the game.
            let stillAtProofMenu: () -> Bool = { [weak controller] in
                guard let controller else { return false }
                return controller.isViewLoaded && controller.presentedViewController == nil
            }
            offer(GameBreak(id: UUID(), kind: .stageCompleted), from: controller, stillAtBreak: stillAtProofMenu)
            offer(GameBreak(id: UUID(), kind: .endlessFinished), from: controller, stillAtBreak: stillAtProofMenu)
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
                switch RexStagingProof.state {
                case .loaded: RexStagingProof.record(.loadedNotPresented)
                case .presentationAttempt: RexStagingProof.record(.presentationUnconfirmed)
                default: break
                }
            }
        case .noFill, .loadFailed, .timedOut:
            return
        default:
            guard remaining > 0 else { RexStagingProof.record(.timedOut); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self, weak controller] in
                guard let self, let controller else { return }
                self.pollStagingProof(from: controller, remaining: remaining - 1)
            }
        }
    }
    #endif

    func preloadOutsideGameBreak(from controller: UIViewController) {
        beginStagingPreload()
        #if DEBUG && REX_AD_INTEGRATION && targetEnvironment(simulator)
        startStagingProof(from: controller)
        if Bundle.main.bundleIdentifier == "org.example.rexadsintegration",
           ProcessInfo.processInfo.arguments.contains("--rex-ad-integration-offline-check") {
            let marker = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("rex-ad-integration-offline.txt")
            let result = RexSuperAwesomeStage.isExplicitlyEnabled
                ? "FAIL: staging selected" : "PASS: game menu reached; staging adapter not initialized"
            try? result.write(to: marker, atomically: true, encoding: .utf8)
        }
        #endif
    }

    func offer(_ event: GameBreak, from controller: UIViewController, stillAtBreak: @escaping () -> Bool) {
        // Let the terminal screen become visible first. Never wait on network or
        // keep the offer after a modal exit, backgrounding, or a free retry.
        DispatchQueue.main.async { [weak self, weak controller] in
            guard let self, let controller else { return }
            let active = stillAtBreak() &&
                Self.isPlayableForeground(controller) &&
                controller.presentedViewController == nil &&
                controller.parent?.presentedViewController == nil &&
                !controller.isBeingDismissed &&
                controller.parent?.isBeingDismissed != true
            let connected = active && self.online()
            let eligible = connected ? self.eligibility() : .unknown
            let context = BreakAdContext(isOnline: connected, isForeground: active,
                                         eligibility: eligible, uptime: ProcessInfo.processInfo.systemUptime)
            let prepared = eligible == .approved ? self.provider(controller) : nil
            self.policy.offer(event, in: context, provider: prepared)
        }
    }
}

#if DEBUG && REX_AD_INTEGRATION && targetEnvironment(simulator)
import Network
import SuperAwesome

@MainActor
private enum RexStagingProof {
    enum State: String {
        case awaiting, stagingConfigured, testLoadRequested, loaded, noFill, loadFailed, timedOut
        case presentationAttempt, shown, displayFailed, loadedNotPresented, presentationUnconfirmed
    }
    static var state: State = .awaiting
    static var isEnabled: Bool {
        RexSuperAwesomeStage.isExplicitlyEnabled &&
        ProcessInfo.processInfo.arguments.contains("--rex-ad-staging-proof")
    }
    static func record(_ next: State) {
        guard isEnabled, state != .timedOut else { return }
        state = next
        let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("rex-ad-staging-proof.txt")
        // This file contains only app-defined enums, never URLs, payloads or user data.
        let previous = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        try? (previous + next.rawValue + "\n").write(to: file, atomically: true, encoding: .utf8)
    }
}

/// SuperAwesome's direct product, pinned at 10.2.6 in the isolated build.
/// No production initialization, IDs, audience flags, adapters or credentials.
@MainActor
private final class RexSuperAwesomeStage {
    private enum Cache {
        case idle, requesting, ready(until: TimeInterval), noFill, consumed
    }

    private static let placement = 30_473 // Public vendor test placement.
    static var isExplicitlyEnabled: Bool {
        Bundle.main.bundleIdentifier == "org.example.rexadsintegration" &&
        ProcessInfo.processInfo.arguments.contains("--rex-superawesome-staging")
    }

    private var cache: Cache = .idle
    private var monitorStarted = false
    private let monitor = NWPathMonitor()
    private(set) var isOnline = false

    func preloadOnceWhenOnline() {
        guard Self.isExplicitlyEnabled, !monitorStarted else { return }
        monitorStarted = true
        monitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            DispatchQueue.main.async {
                guard let self else { return }
                self.isOnline = connected
                if connected { self.requestOnce() }
            }
        }
        monitor.start(queue: DispatchQueue(label: "rex.ads.staging.connectivity"))
    }

    private func requestOnce() {
        guard Self.isExplicitlyEnabled, isOnline, RexStagingProof.state != .timedOut,
              case .idle = cache else { return }
        cache = .requesting
        // The init call must precede ALL other SDK entry points, or the SDK can
        // initialize itself with defaults on 10.2.6. No caller can supply config.
        let config = Configuration(environment: .staging, logging: false, options: nil)
        RexStagingProof.record(.stagingConfigured)
        AwesomeAds.initSDK(configuration: config) { [weak self] in
            DispatchQueue.main.async {
                guard let self, Self.isExplicitlyEnabled, case .requesting = self.cache else { return }
                guard self.isOnline, RexStagingProof.state != .timedOut else {
                    self.cache = .noFill
                    RexStagingProof.record(.noFill)
                    return
                }
                InterstitialAd.setConfigurationStaging()
                InterstitialAd.enableTestMode()
                InterstitialAd.setOrientationLandscape()
                InterstitialAd.enableCloseButtonNoDelay()
                InterstitialAd.setParentalGate(true)
                InterstitialAd.setCallback({ [weak self] id, event in
                    DispatchQueue.main.async {
                        guard let self, id == Self.placement else { return }
                        switch event {
                        case .adLoaded, .adAlreadyLoaded:
                            guard case .requesting = self.cache else { return }
                            // Callback only fills the cache. Never present from it.
                            self.cache = .ready(until: ProcessInfo.processInfo.systemUptime + 90)
                            RexStagingProof.record(.loaded)
                        case .adEmpty:
                            guard case .requesting = self.cache else { return }
                            self.cache = .noFill
                            RexStagingProof.record(.noFill)
                        case .adFailedToLoad:
                            guard case .requesting = self.cache else { return }
                            self.cache = .noFill
                            RexStagingProof.record(.loadFailed)
                        case .adShown:
                            guard case .consumed = self.cache else { return }
                            RexStagingProof.record(.shown)
                        case .adFailedToShow:
                            guard case .consumed = self.cache else { return }
                            RexStagingProof.record(.displayFailed)
                        default:
                            break
                        }
                    }
                }, forPlacement: Self.placement)
                RexStagingProof.record(.testLoadRequested)
                InterstitialAd.load(Self.placement)
            }
        }
    }

    func presenter(from controller: UIViewController) -> PreparedBreakAdProviding {
        PreparedStagePresenter(snapshot: { [weak self] in
            guard let self, Self.isExplicitlyEnabled, self.isOnline else { return .unavailable }
            switch self.cache {
            case .ready(let until) where ProcessInfo.processInfo.systemUptime < until:
                return InterstitialAd.hasAdAvailable() ? .readyChildSafe : .noFill // Staging fixture only.
            case .noFill: return .noFill
            default: return .unavailable
            }
        }, show: { [weak self, weak controller] in
            guard let self, let controller, Self.isExplicitlyEnabled, self.isOnline,
                  case .ready(let until) = self.cache, ProcessInfo.processInfo.systemUptime < until,
                  GameBreakAdHost.isPlayableForeground(controller),
                  !controller.isBeingDismissed, controller.parent?.isBeingDismissed != true,
                  controller.presentedViewController == nil, InterstitialAd.hasAdAvailable() else { return false }
            self.cache = .consumed
            RexStagingProof.record(.presentationAttempt)
            InterstitialAd.play(Self.placement, fromVC: controller)
            return true
        })
    }
}

/// Methods are called synchronously by GameBreakAdHost on the main actor.
/// Check the thread as a fail-open guard before assuming the actor.
private final class PreparedStagePresenter: PreparedBreakAdProviding {
    private let snapshot: @MainActor () -> BreakAdFill
    private let show: @MainActor () -> Bool

    init(snapshot: @escaping @MainActor () -> BreakAdFill, show: @escaping @MainActor () -> Bool) {
        self.snapshot = snapshot
        self.show = show
    }

    func preparedFill(for event: GameBreak) -> BreakAdFill {
        guard Thread.isMainThread else { return .unavailable }
        return MainActor.assumeIsolated { snapshot() }
    }

    func presentPreparedAd(for event: GameBreak) -> Bool {
        guard Thread.isMainThread else { return false }
        return MainActor.assumeIsolated { show() }
    }
}
#endif
