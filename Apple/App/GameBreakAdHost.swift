import UIKit
import RexGameCore

/// The shared in-memory session gate across Story and Endless Run.
/// The default composition has no provider, connectivity check, or consent
/// subsystem; as shipped by this change it never presents or requests an ad.
@MainActor
final class GameBreakAdHost {
    private let policy: AutomaticBreakAds
    private let online: () -> Bool
    private let eligibility: () -> BreakAdContext.Eligibility
    private let provider: (UIViewController) -> PreparedBreakAdProviding?

    init(
        policy: AutomaticBreakAds = AutomaticBreakAds(),
        online: @escaping () -> Bool = { false },
        eligibility: @escaping () -> BreakAdContext.Eligibility = { .unknown },
        provider: @escaping (UIViewController) -> PreparedBreakAdProviding? = { _ in nil }
    ) {
        self.policy = policy
        self.online = online
        self.eligibility = eligibility
        self.provider = provider
    }

    func offer(_ event: GameBreak, from controller: UIViewController, stillAtBreak: @escaping () -> Bool) {
        // Let the terminal screen become visible first. Never wait on network or
        // keep the offer after a modal exit, backgrounding, or a free retry.
        DispatchQueue.main.async { [weak self, weak controller] in
            guard let self, let controller else { return }
            let active = stillAtBreak() &&
                UIApplication.shared.applicationState == .active &&
                controller.viewIfLoaded?.window?.windowScene?.activationState == .foregroundActive &&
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
