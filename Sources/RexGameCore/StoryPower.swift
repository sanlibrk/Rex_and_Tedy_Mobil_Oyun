import Foundation

public enum StoryPowerReward: Equatable, Sendable {
    case airJump
    case shield
    case ember
}

public enum StoryCrateBreak: Equatable, Sendable {
    case stomp
    case flame
}

public struct StorySupplyCrate: Equatable {
    public let id: String
    public let center: Position
    public let reward: StoryPowerReward

    public init(id: String, center: Position, reward: StoryPowerReward) {
        self.id = id
        self.center = center
        self.reward = reward
    }

    public var top: Double { center.y + StoryPowerState.crateHalfHeight }
}

public struct StoryPowerDrop: Equatable {
    public let crateID: String
    public let position: Position
    public let reward: StoryPowerReward
    public let brokenUsing: StoryCrateBreak
}

/// Room-local object and pickup state. The challenge author, not a random
/// generator, selects the crate/loot. No networking or permanent power-ups.
public struct StoryPowerState {
    public static let crateHalfWidth: Double = 19
    public static let crateHalfHeight: Double = 18
    public static let pickupRadius: Double = 27
    public static let airJumpLifetime: Double = 24
    public static let shieldLifetime: Double = 28

    public let crates: [StorySupplyCrate]
    public private(set) var brokenCrateIDs: Set<String> = []
    public private(set) var drops: [StoryPowerDrop] = []
    public private(set) var airJumpRemaining: Double = 0
    public private(set) var shieldRemaining: Double = 0

    public init(crates: [StorySupplyCrate] = []) {
        var ids: Set<String> = []
        self.crates = crates.filter {
            !$0.id.isEmpty && $0.center.x.isFinite && $0.center.y.isFinite &&
                $0.top.isFinite && ids.insert($0.id).inserted
        }
    }

    public func isBroken(_ id: String) -> Bool { brokenCrateIDs.contains(id) }

    @discardableResult
    public mutating func breakCrate(_ id: String, using cause: StoryCrateBreak) -> StoryPowerDrop? {
        guard !brokenCrateIDs.contains(id), let crate = crates.first(where: { $0.id == id }) else { return nil }
        let drop = StoryPowerDrop(crateID: id, position: Position(crate.center.x, crate.top),
                                  reward: crate.reward, brokenUsing: cause)
        brokenCrateIDs.insert(id)
        drops.append(drop)
        return drop
    }

    /// Use previous/new player *feet*, not center. A downward sweep must cross
    /// the unbroken crate top while overlapping that crate horizontally. The
    /// highest crossed crate wins; ties go to the earliest authored crate.
    @discardableResult
    public mutating func stomp(from before: Position, to after: Position,
                               footHalfWidth: Double = 10) -> StoryPowerDrop? {
        guard before.x.isFinite, before.y.isFinite, after.x.isFinite, after.y.isFinite,
              footHalfWidth.isFinite, footHalfWidth >= 0, footHalfWidth <= 32,
              before.y > after.y else { return nil }
        let fall = before.y - after.y
        let travelX = after.x - before.x
        guard fall.isFinite, travelX.isFinite else { return nil }

        var best: StorySupplyCrate?
        for crate in crates where !brokenCrateIDs.contains(crate.id) {
            let top = crate.top
            guard before.y >= top, after.y <= top else { continue }
            let crossingX = before.x + travelX * ((before.y - top) / fall)
            guard abs(crossingX - crate.center.x) <= Self.crateHalfWidth + footHalfWidth else { continue }
            if best.map({ top > $0.top }) ?? true { best = crate }
        }
        guard let crate = best else { return nil }
        return breakCrate(crate.id, using: .stomp)
    }

    /// Collect the closest available drop overlapping the supplied body point;
    /// use feet + half the normal standing sprite height in the host. A repeat
    /// pickup of one reward refreshes its deadline rather than stacking charges.
    @discardableResult
    public mutating func collect(near point: Position, allowEmber: Bool = true) -> StoryPowerDrop? {
        guard point.x.isFinite, point.y.isFinite else { return nil }
        var nearest: (index: Int, distance: Double)?
        for (i, drop) in drops.enumerated() {
            guard allowEmber || drop.reward != .ember else { continue }
            let dx = drop.position.x - point.x
            let dy = drop.position.y - point.y
            let d = dx * dx + dy * dy
            guard d <= Self.pickupRadius * Self.pickupRadius else { continue }
            if nearest.map({ d < $0.distance }) ?? true { nearest = (i, d) }
        }
        guard let hit = nearest else { return nil }
        let drop = drops.remove(at: hit.index)
        grant(drop.reward)
        return drop
    }

    /// Three distinct buttons in a room charge a single, usable power. It
    /// refreshes rather than stacks, and never restores the chapter's hearts.
    public static let buttonsPerCharge = 3

    /// Called with unique engine-owned pickup counts before/after a physics step.
    @discardableResult
    public mutating func chargeAfterButtons(previous: Int, current: Int, reward: StoryPowerReward) -> Bool {
        guard previous >= 0, current > previous,
              current / Self.buttonsPerCharge > previous / Self.buttonsPerCharge else { return false }
        grant(reward)
        return true
    }

    public mutating func grant(_ reward: StoryPowerReward) {
        switch reward {
        case .airJump: airJumpRemaining = Self.airJumpLifetime
        case .shield: shieldRemaining = Self.shieldLifetime
        case .ember: break // Transferred into the Adventure ammo inventory by the host.
        }
    }

    /// Only advance with active gameplay time; nothing drains on pause.
    public mutating func advance(_ elapsed: Double) {
        guard elapsed.isFinite, elapsed > 0 else { return }
        airJumpRemaining = max(0, airJumpRemaining - elapsed)
        shieldRemaining = max(0, shieldRemaining - elapsed)
    }

    /// The engine should call only after its existing normal/coyote jump fails
    /// and a new jump press arrives while Rex is in the air.
    @discardableResult
    public mutating func consumeAirJump() -> Bool {
        guard airJumpRemaining > 0 else { return false }
        airJumpRemaining = 0
        return true
    }

    /// Consume for a single recoverable chaser tag, not pits, forced screen
    /// bounds, intentional resets or ordinary player death.
    @discardableResult
    public mutating func consumeShield() -> Bool {
        guard shieldRemaining > 0 else { return false }
        shieldRemaining = 0
        return true
    }

    public mutating func reset() {
        brokenCrateIDs.removeAll(keepingCapacity: true)
        drops.removeAll(keepingCapacity: true)
        airJumpRemaining = 0
        shieldRemaining = 0
    }
}
