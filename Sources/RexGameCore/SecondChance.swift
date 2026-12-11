/// A distribution currently has no ad provider. A restricted storefront can
/// keep this absent without changing gameplay or the free restart.
public protocol SecondChanceProvider {
    var isAvailable: Bool { get }
    func requestReward(completion: @escaping (Bool) -> Void)
}

public struct SecondChancePolicy {
    private var used = false
    public init() {}

    public func canOffer(providerAvailable: Bool) -> Bool { providerAvailable && !used }

    // Called only for an explicit user opt-in after a verified provider reward.
    public mutating func applyReward(_ earned: Bool, to game: inout Adventure) -> Bool {
        guard earned, !used, game.resumeFromRepair() else { return false }
        used = true
        return true
    }
}
