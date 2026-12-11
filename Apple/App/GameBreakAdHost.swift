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

    func prepareOutsideBreak() {
        preload()
        #if DEBUG && REX_UNITY_ADS_PROOF && targetEnvironment(simulator)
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

private struct RexUnityAdsTestFixture {
    let gameID: String
    let interstitialID: String

    static func enabledForThisProcess() -> Self? {
        // The integration checkout deliberately has NO game or placement IDs.
        // A separate reviewed, synthetic staging fixture is required. Do not
        // read real publisher IDs, customer data, defaults or environment here.
        guard Bundle.main.bundleIdentifier == "org.example.rexunityads",
              ProcessInfo.processInfo.arguments.contains("--rex-unity-ads-test") else { return nil }
        return nil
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
        guard connected, case .waitingToStart = cache else { return }
        cache = .starting
        // No ATT prompt, application identifiers supplied by the player,
        // age fields, user identifiers, bidding or mediation metadata.
        let config = UADSInitializationConfigurationBuilder(gameId: fixture.gameID)
            .with(testMode: true)
            .build()
        UnityAds.initialize(config) { [weak self] error in
            let failed = error != nil
            DispatchQueue.main.async {
                guard let self, case .starting = self.cache else { return }
                guard self.connected, !failed else { self.cache = .noFill; return }
                self.loadTestInterstitial()
            }
        }
    }

    private func loadTestInterstitial() {
        cache = .loading
        let configuration = UADSLoadConfigurationBuilder(placementId: fixture.interstitialID).build()
        UADSInterstitialAd.load(configuration) { [weak self] ad, error in
            let failed = error != nil
            DispatchQueue.main.async {
                guard let self, case .loading = self.cache else { return }
                guard !failed, let ad else { self.cache = .noFill; return }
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
    func showDidStart(_ unityAd: UADSInterstitialAd) {}
    func showDidClick(_ unityAd: UADSInterstitialAd) {}
    func showDidComplete(_ unityAd: UADSInterstitialAd, with finishState: UADSShowFinishState) { finish() }
    func showDidFail(_ unityAd: UADSInterstitialAd, error: UnityAdsError) { finish() }
    private func finish() { DispatchQueue.main.async { [weak self] in self?.inFlight = nil } }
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
