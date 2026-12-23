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

    public static func rayEntry(for target: StoryFireTarget, origin: Position, facing: StoryFireFacing) -> Double? {
        let forward = (target.center.x - origin.x) * facing.rawValue
        let dy = abs(target.center.y - origin.y)
        guard target.radius.isFinite, target.radius > 0, forward.isFinite,
              forward >= 0, dy <= target.radius else { return nil }
        let relative = dy / target.radius
        return max(0, forward - target.radius * sqrt(max(0, 1 - relative * relative)))
    }

    /// The Adventure engine made the single-hit decision using our exact ray
    /// geometry. Record only its chosen scenery target, never fire a second ray.
    @discardableResult
    public mutating func acceptResolvedProp(_ id: String) -> Bool {
        guard targets.contains(where: { $0.id == id }) else { return false }
        return resolvedTargets.insert(id).inserted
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
            guard let distance = Self.rayEntry(for:target,origin:origin,facing:facing) else { continue }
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

/// Original toy obstacles. A roller moves steadily within a safe platform;
/// a spring toy telegraphs a brief hop, then returns to the same support.
public struct ClockworkEnemy: Equatable {
    public enum Kind: String, Equatable { case roller, spring }
    public let kind: Kind
    public let minX: Double
    public let maxX: Double
    public let groundY: Double
    public let period: Double
    public let offset: Double
    public init(kind: Kind, minX: Double, maxX: Double, groundY: Double,
                period: Double = 2.6, offset: Double = 0) {
        precondition(minX.isFinite && maxX.isFinite && minX <= maxX &&
                     groundY.isFinite && period > 0 && period.isFinite && offset.isFinite)
        self.kind = kind; self.minX = minX; self.maxX = maxX
        self.groundY = groundY; self.period = period; self.offset = offset
    }
    public static let halfWidth: Double = 15
    public static let height: Double = 34

    public func position(at elapsed: Double) -> Position {
        let t = (max(0, elapsed) + offset) / period
        let center = (minX + maxX) / 2
        let wave = sin(t * 2 * .pi)
        let x = center + (maxX - minX) / 2 * wave
        let phase = t - floor(t)
        // A long planted warning/recovery phase and a small readable hop.
        let hop = kind == .spring && phase > 0.65
            ? 30 * sin((phase - 0.65) / 0.35 * .pi) : 0
        return Position(x, groundY + hop)
    }

    public func winding(at elapsed: Double) -> Bool {
        guard kind == .spring else { return false }
        let t = (max(0, elapsed) + offset) / period
        let phase = t - floor(t)
        return phase >= 0.48 && phase <= 0.65
    }
}

public struct StoryCombatShot: Equatable {
    public let origin: Position
    public let end: Position
    public let facing: StoryFireFacing
    public let hitEnemy: Int?
    public let hitPropID: String?
}

public enum EnemyDisableCause: Equatable { case stomp, flame }
public struct EnemyDisableEvent: Equatable {
    public let index: Int
    public let cause: EnemyDisableCause
    public let position: Position
}
