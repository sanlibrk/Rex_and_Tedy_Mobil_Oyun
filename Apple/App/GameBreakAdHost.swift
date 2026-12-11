import UIKit
import RexGameCore

/// The shared in-memory session gate across Story and Endless Run.
/// Normal/device/release builds do not link or initialize an ad provider.
@MainActor
final class GameBreakAdHost {
    private let preload: () -> Void
    private let policy: AutomaticBreakAds
    private let online: () -> Bool
    private let eligibility: () -> BreakAdContext.Eligibility
    private let provider: (UIViewController) -> PreparedBreakAdProviding?

    init(
        policy: AutomaticBreakAds = AutomaticBreakAds(),
        online: @escaping () -> Bool = { false },
        eligibility: @escaping () -> BreakAdContext.Eligibility = { .unknown },
        provider: @escaping (UIViewController) -> PreparedBreakAdProviding? = { _ in nil },
        preload: @escaping () -> Void = {}
    ) {
        self.policy = policy
        self.online = online
        self.eligibility = eligibility
        self.provider = provider
        self.preload = preload
    }

    static func configuredForBuild() -> GameBreakAdHost {
        #if DEBUG && REX_UNITY_ADS_PROOF && targetEnvironment(simulator)
        if let fixture = RexUnityAdsTestFixture.enabledForThisProcess() {
            let ads = RexUnityAdsSandbox(fixture: fixture)
            return GameBreakAdHost(
                online: { ads.connected },
                eligibility: { .approved }, // Only the isolated explicit fixture, never a child audience claim.
                provider: { ads.presenter(from: $0) },
                preload: { ads.preloadAwayFromBreak() }
            )
        }
        #endif
        return GameBreakAdHost()
    }

    fileprivate static func isActiveGameWindow(_ controller: UIViewController) -> Bool {
        guard UIApplication.shared.applicationState == .active,
              let window = controller.viewIfLoaded?.window, window.isKeyWindow else { return false }
        return window.windowScene.map { $0.activationState == .foregroundActive } ?? true
    }

    func prepareOutsideBreak(from controller: UIViewController) {
        preload()
        #if DEBUG && REX_UNITY_ADS_PROOF && targetEnvironment(simulator)
        if RexUnityAdsTestFixture.enabledForThisProcess() != nil {
            startConsoleProof(from: controller)
        }
        if Bundle.main.bundleIdentifier == "org.example.rexunityads",
           ProcessInfo.processInfo.arguments.contains("--rex-unity-ads-offline-proof") {
            let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("rex-unity-ads-offline.txt")
            let message = RexUnityAdsTestFixture.enabledForThisProcess() == nil
                ? "PASS: game menu reached; no Unity placement and no SDK init"
                : "FAIL: a Unity staging fixture was unexpectedly enabled"
            try? message.write(to: file, atomically: true, encoding: .utf8)
        }
        #endif
    }


    #if DEBUG && REX_UNITY_ADS_PROOF && targetEnvironment(simulator)
    private var startedConsoleProof = false

    private func startConsoleProof(from controller: UIViewController) {
        guard !startedConsoleProof else { return }
        startedConsoleProof = true
        pollConsoleProof(from: controller, secondsRemaining: 25)
    }

    private func pollConsoleProof(from controller: UIViewController, secondsRemaining: Int) {
        if RexUnityProof.state == .loaded {
            let stillAtMenu: () -> Bool = { [weak controller] in
                guard let controller else { return false }
                return controller.isViewLoaded && controller.presentedViewController == nil
            }
            // Two synthetic results exercise the real shared game-break policy.
            offer(GameBreak(id: UUID(), kind: .stageCompleted), from: controller, stillAtBreak: stillAtMenu)
            offer(GameBreak(id: UUID(), kind: .endlessFinished), from: controller, stillAtBreak: stillAtMenu)
            DispatchQueue.main.asyncAfter(deadline: .now() + 45) {
                if RexUnityProof.state == .loaded || RexUnityProof.state == .presentationRequested ||
                   RexUnityProof.state == .displayed {
                    RexUnityProof.record(.observationEnded)
                }
            }
            return
        }
        guard !RexUnityProof.isTerminal else { return }
        guard secondsRemaining > 0 else { RexUnityProof.record(.timedOut); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self, weak controller] in
            guard let self, let controller else { return }
            self.pollConsoleProof(from: controller, secondsRemaining: secondsRemaining - 1)
        }
    }
    #endif

    func offer(_ event: GameBreak, from controller: UIViewController, stillAtBreak: @escaping () -> Bool) {
        // Let the terminal screen become visible first. Never wait on network or
        // keep the offer after a modal exit, backgrounding, or a free retry.
        DispatchQueue.main.async { [weak self, weak controller] in
            guard let self, let controller else { return }
            let active = stillAtBreak() &&
                Self.isActiveGameWindow(controller) &&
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

#if DEBUG && REX_UNITY_ADS_PROOF && targetEnvironment(simulator)
import Network
import UnityAds

@MainActor
private enum RexUnityProof {
    enum State: String {
        case idle, testConfigured, loadRequested, loaded, presentationRequested, displayed, closed
        case initializationFailed, loadUnavailable, displayFailed, timedOut, observationEnded, unexpectedInteraction
    }
    private(set) static var state: State = .idle
    static var isTerminal: Bool {
        switch state {
        case .closed, .initializationFailed, .loadUnavailable, .displayFailed, .timedOut,
             .observationEnded, .unexpectedInteraction: return true
        default: return false
        }
    }

    static func record(_ event: State) {
        guard !isTerminal, RexUnityAdsTestFixture.enabledForThisProcess() != nil else { return }
        state = event
        let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("rex-unity-qa-states.txt")
        let previous = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        try? (previous + event.rawValue + "\n").write(to: file, atomically: true, encoding: .utf8)
    }
}

private struct RexUnityAdsTestFixture {
    let gameID: String
    let interstitialID: String

    static func enabledForThisProcess() -> Self? {
        let process = ProcessInfo.processInfo
        let env = process.environment
        // Attest the independently verified dashboard state before any SDK call.
        // Unity configures exclusively-child audiences at the GAME level; its
        // per-user COPPA signal applies only to mixed-audience apps.
        guard Bundle.main.bundleIdentifier == "org.example.rexunityads",
              process.arguments.contains("--rex-unity-ads-test"),
              env["REX_UNITY_QA_CHILD_DIRECTED"] == "verified",
              env["REX_UNITY_QA_FORCE_TEST_ON"] == "verified",
              env["REX_UNITY_QA_TEST_DEVICE_ROUTE"] == "verified",
              let gameID = env["REX_UNITY_QA_GAME_ID"],
              gameID.range(of: "^[0-9]{6,14}$", options: .regularExpression) != nil,
              let placement = env["REX_UNITY_QA_PLACEMENT_ID"],
              placement.range(of: "^[A-Za-z0-9_-]{1,100}$", options: .regularExpression) != nil else { return nil }
        return Self(gameID: gameID, interstitialID: placement)
    }
}

@MainActor
private final class RexUnityAdsSandbox {
    private enum Cache {
        case waitingToStart, starting, loading, ready(UADSInterstitialAd, expires: TimeInterval), noFill, consumed
    }

    let fixture: RexUnityAdsTestFixture
    private var cache = Cache.waitingToStart
    private let monitor = NWPathMonitor()
    private var startedMonitor = false
    private(set) var connected = false
    private let showEvents = RexUnityShowDelegate()

    init(fixture: RexUnityAdsTestFixture) { self.fixture = fixture }

    func preloadAwayFromBreak() {
        guard !startedMonitor else { return }
        startedMonitor = true
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            DispatchQueue.main.async {
                guard let self else { return }
                self.connected = online
                if online { self.initializeTestOnly() }
            }
        }
        monitor.start(queue: DispatchQueue(label: "rex.ads.unity.test-connectivity"))
    }

    private func initializeTestOnly() {
        guard connected, !RexUnityProof.isTerminal, case .waitingToStart = cache else { return }
        cache = .starting
        // No ATT prompt, application identifiers supplied by the player,
        // age fields, user identifiers, bidding or mediation metadata.
        let config = UADSInitializationConfigurationBuilder(gameId: fixture.gameID)
            .with(testMode: true)
            .with(logLevel: .disabled)
            .build()
        RexUnityProof.record(.testConfigured)
        UnityAds.initialize(config) { [weak self] error in
            let failed = error != nil
            DispatchQueue.main.async {
                guard let self, case .starting = self.cache else { return }
                guard !RexUnityProof.isTerminal else { return }
                guard self.connected, !failed else {
                    self.cache = .noFill
                    RexUnityProof.record(.initializationFailed)
                    return
                }
                // The child-directed dashboard state already applies at init.
                // Supplemental SDK consent controls run before the first load.
                UnityAds.setUserConsent(false)
                UnityAds.setUserOptOut(true)
                self.loadTestInterstitial()
            }
        }
    }

    private func loadTestInterstitial() {
        cache = .loading
        let configuration = UADSLoadConfigurationBuilder(placementId: fixture.interstitialID).build()
        RexUnityProof.record(.loadRequested)
        UADSInterstitialAd.load(configuration) { [weak self] ad, error in
            let failed = error != nil
            DispatchQueue.main.async {
                guard let self, case .loading = self.cache else { return }
                guard !RexUnityProof.isTerminal else { return }
                guard !failed, let ad else {
                    self.cache = .noFill
                    RexUnityProof.record(.loadUnavailable)
                    return
                }
                RexUnityProof.record(.loaded)
                // Callback can cache or invalidate only. It cannot present.
                self.cache = .ready(ad, expires: ProcessInfo.processInfo.systemUptime + 90)
                ad.onAdExpired = { [weak self] _ in
                    DispatchQueue.main.async {
                        guard let self, case .ready = self.cache else { return }
                        self.cache = .noFill
                    }
                }
            }
        }
    }

    func presenter(from controller: UIViewController) -> PreparedBreakAdProviding {
        RexPreparedUnityAd(
            read: { [weak self] in
                guard let self, self.connected else { return .unavailable }
                switch self.cache {
                case .ready(_, let expires) where ProcessInfo.processInfo.systemUptime < expires:
                    // A fixture-only classification. Production needs independent review.
                    return .readyChildSafe
                case .noFill: return .noFill
                default: return .unavailable
                }
            },
            present: { [weak self, weak controller] in
                guard let self, let controller, self.connected,
                      case .ready(let ad, let expires) = self.cache,
                      ProcessInfo.processInfo.systemUptime < expires,
                      GameBreakAdHost.isActiveGameWindow(controller),
                      controller.presentedViewController == nil, !controller.isBeingDismissed else { return false }
                self.cache = .consumed
                self.showEvents.inFlight = ad
                RexUnityProof.record(.presentationRequested)
                let config = UADSShowConfigurationBuilder().with(viewController: controller).build()
                ad.show(config, delegate: self.showEvents)
                return true
            }
        )
    }
}

private final class RexUnityShowDelegate: NSObject, UADSInterstitialShowDelegate {
    // Retain the SDK presentation instance until an actual terminal callback.
    var inFlight: UADSInterstitialAd?
    func showDidStart(_ unityAd: UADSInterstitialAd) {
        DispatchQueue.main.async { RexUnityProof.record(.displayed) }
    }
    func showDidClick(_ unityAd: UADSInterstitialAd) {
        DispatchQueue.main.async { RexUnityProof.record(.unexpectedInteraction) }
    }
    func showDidComplete(_ unityAd: UADSInterstitialAd, with finishState: UADSShowFinishState) { finish(.closed) }
    // 4.22 API reference and integration example spell the callback differently.
    func showDidFail(_ unityAd: UADSInterstitialAd, error: UnityAdsError) { finish(.displayFailed) }
    func showDidFailed(_ unityAd: UADSInterstitialAd, error: UnityAdsError) { finish(.displayFailed) }
    private func finish(_ terminal: RexUnityProof.State) {
        DispatchQueue.main.async { [weak self] in
            self?.inFlight = nil
            RexUnityProof.record(terminal)
        }
    }
}

private final class RexPreparedUnityAd: PreparedBreakAdProviding {
    private let read: @MainActor () -> BreakAdFill
    private let present: @MainActor () -> Bool

    init(read: @escaping @MainActor () -> BreakAdFill, present: @escaping @MainActor () -> Bool) {
        self.read = read
        self.present = present
    }

    func preparedFill(for event: GameBreak) -> BreakAdFill {
        guard Thread.isMainThread else { return .unavailable }
        return MainActor.assumeIsolated { read() }
    }

    func presentPreparedAd(for event: GameBreak) -> Bool {
        guard Thread.isMainThread else { return false }
        return MainActor.assumeIsolated { present() }
    }
}
#endif
