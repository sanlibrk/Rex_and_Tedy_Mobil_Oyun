import Foundation

public struct GameBreak: Hashable {
    public enum Kind: Hashable { case stageCompleted, endlessFinished }
    public let id: UUID
    public let kind: Kind

    public init(id: UUID, kind: Kind) {
        self.id = id
        self.kind = kind
    }
}

public struct BreakAdContext {
    /// Treat unknown or ineligible audiences as not eligible.
    public enum Eligibility: Equatable { case approved, declined, unknown }

    public let isOnline: Bool
    public let isForeground: Bool
    public let eligibility: Eligibility
    public let uptime: TimeInterval

    public init(isOnline: Bool, isForeground: Bool, eligibility: Eligibility, uptime: TimeInterval) {
        self.isOnline = isOnline
        self.isForeground = isForeground
        self.eligibility = eligibility
        self.uptime = uptime
    }
}

public enum BreakAdFill: Equatable {
    case unavailable, noFill, readyChildSafe
}

/// An adapter is a cache and a presenter only. These operations must return
/// immediately. No request, validation wait, retry or asynchronous load may start
/// from either method. Use the supplied event to decide whether a cached placement
/// is valid and reject any mismatched/expired or unverified child-safe fill.
public protocol PreparedBreakAdProviding: AnyObject {
    func preparedFill(for event: GameBreak) -> BreakAdFill
    /// true only when presentation was initiated; otherwise the game continues.
    func presentPreparedAd(for event: GameBreak) -> Bool
}

public struct BreakAdLimits {
    public let minimumNaturalBreaks: Int
    public let cooldown: TimeInterval
    public let sessionMaximum: Int

    public init(minimumNaturalBreaks: Int = 2, cooldown: TimeInterval = 180, sessionMaximum: Int = 3) {
        self.minimumNaturalBreaks = max(1, minimumNaturalBreaks)
        self.cooldown = cooldown.isFinite ? max(0, cooldown) : 180
        self.sessionMaximum = max(0, sessionMaximum)
    }
}

public final class AutomaticBreakAds {
    public enum Decision: Equatable {
        case duplicate, inactive, offline, declined, notEligible, invalidClock
        case insufficientBreaks, cooldown, sessionLimit
        case unavailable, noFill, presentationDeclined, presented
    }

    private let limits: BreakAdLimits
    private var seen = Set<UUID>()
    private var lastContextTime: TimeInterval?
    private var lastPresentedAt: TimeInterval?
    private var eligibleBreaks = 0
    private var presentations = 0
    private var evaluatingProvider = false

    public init(limits: BreakAdLimits = BreakAdLimits()) { self.limits = limits }

    /// Main-thread/game-loop serialized, session-local, and deliberately
    /// synchronous: no work continues after the transition has moved on.
    @discardableResult public func offer(
        _ event: GameBreak,
        in context: BreakAdContext,
        provider: PreparedBreakAdProviding? = nil
    ) -> Decision {
        guard seen.insert(event.id).inserted else { return .duplicate }
        guard context.isForeground else { return .inactive }
        guard context.isOnline else { return .offline }
        switch context.eligibility {
        case .declined: return .declined
        case .unknown: return .notEligible
        case .approved: break
        }
        guard context.uptime.isFinite, context.uptime >= 0,
              lastContextTime.map({ context.uptime >= $0 }) ?? true else { return .invalidClock }
        lastContextTime = context.uptime
        guard !evaluatingProvider, let provider else { return .unavailable }
        guard presentations < limits.sessionMaximum else { return .sessionLimit }
        if eligibleBreaks < limits.minimumNaturalBreaks { eligibleBreaks += 1 }
        if let time = lastPresentedAt, context.uptime - time < limits.cooldown { return .cooldown }
        guard eligibleBreaks >= limits.minimumNaturalBreaks else { return .insufficientBreaks }
        evaluatingProvider = true
        defer { evaluatingProvider = false }
        switch provider.preparedFill(for: event) {
        case .unavailable: return .unavailable
        case .noFill: return .noFill
        case .readyChildSafe: break
        }
        guard provider.presentPreparedAd(for: event) else { return .presentationDeclined }
        presentations += 1
        eligibleBreaks = 0
        lastPresentedAt = context.uptime
        return .presented
    }
}
