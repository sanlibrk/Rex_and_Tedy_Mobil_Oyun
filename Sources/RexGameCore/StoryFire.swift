import Foundation

public enum StoryFireFacing: Double, Equatable, Sendable {
    case left = -1, right = 1
}

public struct StoryFireTarget: Equatable {
    public enum Kind: Equatable, Sendable { case lamp, paper, cobweb, supplyCrate }

    public let id: String
    public let kind: Kind
    public let center: Position
    public let radius: Double

    public init(id: String, kind: Kind, center: Position, radius: Double = 18) {
        self.id = id
        self.kind = kind
        self.center = center
        self.radius = radius
    }
}

public struct StoryFireBurst: Equatable {
    public let origin: Position
    public let end: Position
    public let facing: StoryFireFacing
    public let resolvedTargetID: String?
}

/// Room-scoped, local-only fire rules. Instantiate per room; neither story progress
/// nor a user's permanent records belong here. One breath lights or clears at most
/// one approved static target, never another character.
public struct StoryFireState {
    public static let reach: Double = 144
    public static let cooldown: Double = 0.7

    public let targets: [StoryFireTarget]
    public private(set) var resolvedTargets: Set<String> = []
    public private(set) var remainingCooldown: Double = 0

    public init(targets: [StoryFireTarget] = []) {
        var ids: Set<String> = []
        self.targets = targets.filter { target in
            !target.id.isEmpty &&
                target.center.x.isFinite && target.center.y.isFinite &&
                target.radius.isFinite && target.radius > 0 &&
                ids.insert(target.id).inserted
        }
    }

    public func isResolved(_ id: String) -> Bool { resolvedTargets.contains(id) }

    /// Use an explicit room-design list for mandatory targets; optional fire
    /// targets need not be present in that list.
    public func requiredTargetsResolved(_ ids: Set<String>) -> Bool {
        ids.isSubset(of: resolvedTargets)
    }

    public mutating func reset() {
        resolvedTargets.removeAll(keepingCapacity: true)
        remainingCooldown = 0
    }

    /// Advance using the same running simulation clock as movement. The host
    /// must not call this while a level is paused/covered/inactive.
    public mutating func advance(_ elapsed: Double) {
        guard elapsed.isFinite, elapsed > 0 else { return }
        remainingCooldown = max(0, remainingCooldown - elapsed)
    }

    /// Origin is the mouth position, in room coordinates. If one exists,
    /// occludedAt is the nonnegative distance along the ray to the nearest solid
    /// wall; the wall wins an exact tie. Platforms should occlude only when they
    /// actually cross that horizontal ray. Already resolved scenery cannot block
    /// another breath.
    @discardableResult
    public mutating func breathe(from origin: Position, facing: StoryFireFacing,
                                 occludedAt: Double? = nil, excluding targetIDs: Set<String> = []) -> StoryFireBurst? {
        guard remainingCooldown == 0, origin.x.isFinite, origin.y.isFinite else { return nil }
        if let wall = occludedAt, !wall.isFinite || wall < 0 { return nil }
        let direction = facing.rawValue
        let limit = min(Self.reach, occludedAt ?? Self.reach)
        guard (origin.x + direction * limit).isFinite else { return nil }

        var nearest: (target: StoryFireTarget, distance: Double)?
        for target in targets where !resolvedTargets.contains(target.id) && !targetIDs.contains(target.id) {
            let forward = (target.center.x - origin.x) * direction
            let dy = abs(target.center.y - origin.y)
            guard forward.isFinite, forward >= 0, dy <= target.radius else { continue }
            let relative = dy / target.radius
            let halfChord = target.radius * sqrt(max(0, 1 - relative * relative))
            let distance = max(0, forward - halfChord)
            guard distance <= limit, occludedAt.map({ distance < $0 }) ?? true else { continue }
            if nearest.map({ distance < $0.distance }) ?? true { nearest = (target, distance) }
        }

        remainingCooldown = Self.cooldown
        if let hit = nearest { resolvedTargets.insert(hit.target.id) }
        let travel = nearest?.distance ?? limit
        return StoryFireBurst(origin: origin, end: Position(origin.x + direction * travel, origin.y),
                              facing: facing, resolvedTargetID: nearest?.target.id)
    }
}
