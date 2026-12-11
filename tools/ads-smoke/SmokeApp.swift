// Standalone fixture. Never add to the game target or test on a real device.
#if !targetEnvironment(simulator)
#error("Rex Ads Smoke is Simulator-only")
#endif

import UIKit
import SuperAwesome

private struct BreakLatch {
    enum State: Equatable { case idle, waiting, ready, consumed }
    private(set) var state = State.idle
    mutating func load() { if state == .idle { state = .waiting } }
    mutating func fill() { if state == .waiting { state = .ready } }
    mutating func skip() { state = .consumed }
    mutating func take(eligible: Bool) -> Bool {
        let show = state == .ready && eligible
        skip()
        return show
    }
    static func fixturePasses() -> Bool {
        var slow = Self()
        slow.load()
        let waitingSkips = !slow.take(eligible: true)
        slow.fill()
        let lateCannotShow = !slow.take(eligible: true)
        var ready = Self()
        ready.load(); ready.fill()
        let readyCanShow = ready.take(eligible: true)
        let cannotRepeat = !ready.take(eligible: true)
        var inactive = Self()
        inactive.load(); inactive.fill()
        let inactiveSkips = !inactive.take(eligible: false)
        return waitingSkips && lateCannotShow && readyCanShow && cannotRepeat && inactiveSkips
    }
}

@main
@MainActor
final class SmokeApp: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ app: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = SmokeController()
        self.window = window
        window.makeKeyAndVisible()
        return true
    }
}

@MainActor
final class SmokeController: UIViewController {
    private let placement = 30473
    private var latch = BreakLatch()
    private var attempted = false
    private var retryCount = 0
    private let status = UILabel()

    private var networkAuthorized: Bool {
        Bundle.main.bundleIdentifier == "org.example.rexadsmoke" &&
        ProcessInfo.processInfo.arguments.contains("--allow-isolated-staging-test")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        status.numberOfLines = 0
        status.text = BreakLatch.fixturePasses()
            ? "Offline fixture passed. SDK is not initialized. Retry is always available."
            : "Offline fixture failed."
        if ProcessInfo.processInfo.arguments.contains("--offline-ci-check"), !networkAuthorized {
            // Exercise the same button handler; the safety guard must return before SDK initialization.
            preload()
            let result = BreakLatch.fixturePasses() && status.text == "Offline: no SDK call or request."
            if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                try? (result ? "PASS: offline gate; SDK untouched" : "FAIL").write(
                    to: dir.appendingPathComponent("ads-offline-ci.txt"), atomically: true, encoding: .utf8
                )
            }
        }
        let stack = UIStackView(arrangedSubviews: [
            status,
            button("Preload one authorized test only", #selector(preload)),
            button("Reach break / show only if ready", #selector(reachBreak)),
            button("Free retry / invalidate load", #selector(freeRetry))
        ])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor)
        ])
    }

    private func button(_ title: String, _ selector: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.addTarget(self, action: selector, for: .touchUpInside)
        return button
    }

    @objc private func preload() {
        guard networkAuthorized else { status.text = "Offline: no SDK call or request."; return }
        guard !attempted, latch.state == .idle else { return }
        attempted = true
        latch.load()
        status.text = "Staging test requested. You can retry without waiting."
        AwesomeAds.initSDK(configuration: Configuration(environment: .staging, logging: false, options: nil)) { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.latch.state == .waiting else { return }
                InterstitialAd.setConfigurationStaging()
                InterstitialAd.enableTestMode()
                InterstitialAd.setOrientationLandscape()
                InterstitialAd.enableCloseButtonNoDelay()
                InterstitialAd.setParentalGate(true)
                InterstitialAd.setCallback({ [weak self] placementID, event in
                    DispatchQueue.main.async {
                        guard let self, placementID == self.placement else { return }
                        switch event {
                        case .adLoaded, .adAlreadyLoaded:
                            if self.latch.state == .waiting {
                                self.latch.fill()
                                self.status.text = "Test fill ready for the next explicit break."
                            }
                        case .adEmpty, .adFailedToLoad:
                            if self.latch.state == .waiting {
                                self.latch.skip()
                                self.status.text = "No test fill. Free retry still available."
                            }
                        case .adShown: self.status.text = "Test shown; inspect immediate close and parental cancel."
                        case .adFailedToShow, .adClosed, .adEnded:
                            self.status.text = "Test ended or failed; free retry available."
                        default: break
                        }
                    }
                }, forPlacement: self.placement)
                InterstitialAd.load(self.placement)
            }
        }
    }

    @objc private func reachBreak() {
        let eligible = networkAuthorized && attempted && BreakLatch.fixturePasses() &&
            UIApplication.shared.applicationState == .active &&
            viewIfLoaded?.window?.windowScene?.activationState == .foregroundActive &&
            presentedViewController == nil
        if latch.take(eligible: eligible), InterstitialAd.hasAdAvailable() {
            InterstitialAd.play(placement, fromVC: self)
        } else {
            status.text = "Break complete with no ad. Free retry is not delayed."
        }
    }

    @objc private func freeRetry() {
        latch.skip()
        retryCount += 1
        status.text = "Free retry \(retryCount) completed. Late fill cannot interrupt."
    }
}
