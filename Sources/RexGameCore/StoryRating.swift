import Foundation

public struct StoryStageResult: Equatable, Codable {
    public let stars: Int
    public let buttonsCollected: Int
    public let activeTime: Double

    fileprivate init(stars: Int, buttonsCollected: Int, activeTime: Double) {
        self.stars = stars
        self.buttonsCollected = buttonsCollected
        self.activeTime = activeTime
    }
}

public struct StoryRatingRules: Equatable {
    public let totalButtons: Int
    public var availableButtons: Int { totalButtons }
    public let twoStarTimeLimit: Double
    public let threeStarTimeLimit: Double

    public init(totalButtons: Int, threeStarTimeLimit: Double, twoStarTimeLimit: Double) {
        precondition(totalButtons >= 0 && threeStarTimeLimit.isFinite && threeStarTimeLimit > 0
                     && twoStarTimeLimit.isFinite && twoStarTimeLimit >= threeStarTimeLimit)
        self.totalButtons = totalButtons
        self.threeStarTimeLimit = threeStarTimeLimit
        self.twoStarTimeLimit = twoStarTimeLimit
    }

    public var minimumButtonsForOneStar: Int {
        totalButtons / 3 + (totalButtons % 3 == 0 ? 0 : 1)
    }

    public var minimumButtonsForTwoStars: Int {
        totalButtons - totalButtons / 3
    }

    public func rate(activeTime: Double, buttonsCollected: Int, completed: Bool = true) -> StoryStageResult {
        let buttons = max(0, min(totalButtons, buttonsCollected))
        let time = activeTime.isFinite && activeTime > 0 ? activeTime : 0
        let stars: Int
        if !completed || time == 0 || buttonsCollected != buttons || buttons < minimumButtonsForOneStar {
            stars = 0
        } else if buttons == totalButtons && time <= threeStarTimeLimit {
            stars = 3
        } else if buttons >= minimumButtonsForTwoStars && time <= twoStarTimeLimit {
            stars = 2
        } else {
            stars = 1
        }
        return StoryStageResult(stars: stars, buttonsCollected: buttons, activeTime: time)
    }
}

public extension StoryStage {
    var ratingRules: StoryRatingRules {
        let chapter = rooms
        let buttons = chapter.reduce(0) { $0 + $1.level.collectibleButtons(for: $1.challenge).count }
        // Estimation, not a stopwatch: traversal distance plus room changes,
        // switches, elevated routes, and time to reach the optional buttons.
        let routeSeconds = chapter.reduce(0.0) { total, room in
            let level = room.level
            let traverse = max(0, level.destination.x - level.spawn.x) / 210
            let targets = Double(room.challenge.targets.count) * 3
            let supports = Double(level.movingTerrain.count) * 4
            let climb = room.challenge.isBridgeRepair ? 8.0 : 0.0
            let timing = Double(room.challenge.sentryLanes.count) * 2 + Double(room.challenge.cargoStations.count) * 2
            return total + traverse + targets + supports + climb + timing + 4
        }
        let gold = (max(20, routeSeconds * 1.30 + Double(buttons) * 1.5)).rounded(.up)
        return StoryRatingRules(totalButtons: buttons, threeStarTimeLimit: gold,
                                twoStarTimeLimit: (gold * 1.5).rounded(.up))
    }
}

public struct StoryProgress: Equatable {
    fileprivate struct Record: Equatable, Codable {
        var stars: Int
        var result: StoryStageResult?
        var fastest: Double?
        var maxButtons: Int?
    }

    fileprivate var records: [StoryStageID: Record] = [:]
    public var cleared: Set<StoryStageID> { Set(records.keys) }

    public init() {}

    fileprivate init(stored: [String: Record]) {
        for stage in StoryCampaign.levels {
            guard var entry = stored[stage.id.saveKey], (1...3).contains(entry.stars) else { break }
            if let result = entry.result,
               result.stars != entry.stars || !result.activeTime.isFinite ||
               result.activeTime <= 0 || result.buttonsCollected < 0 ||
               result.buttonsCollected > stage.ratingRules.totalButtons {
                entry.result = nil
            }
            if let time = entry.fastest, !time.isFinite || time <= 0 { entry.fastest = nil }
            if let buttons = entry.maxButtons, buttons < 0 || buttons > stage.ratingRules.totalButtons { entry.maxButtons = nil }
            records[stage.id] = entry
        }
    }

    public func bestStars(for id: StoryStageID) -> Int { records[id]?.stars ?? 0 }
    public func bestResult(for id: StoryStageID) -> StoryStageResult? { records[id]?.result }
    public func bestActiveTime(for id: StoryStageID) -> Double? { records[id]?.fastest }
    public func mostButtons(for id: StoryStageID) -> Int? { records[id]?.maxButtons }

    public func isUnlocked(_ id: StoryStageID) -> Bool {
        guard let index = StoryCampaign.levels.firstIndex(where: { $0.id == id }) else { return false }
        return index == 0 || bestStars(for: StoryCampaign.levels[index - 1].id) >= 1
    }

    @discardableResult
    public mutating func record(_ result: StoryStageResult, for id: StoryStageID) -> Bool {
        guard result.stars >= 1, isUnlocked(id), let stage = StoryCampaign.stage(id),
              result == stage.ratingRules.rate(activeTime: result.activeTime, buttonsCollected: result.buttonsCollected)
        else { return false }
        let previous = records[id]
        var entry = previous ?? Record(stars: result.stars)
        if let best = entry.result {
            if result.stars > best.stars ||
                (result.stars == best.stars && (result.buttonsCollected > best.buttonsCollected ||
                    (result.buttonsCollected == best.buttonsCollected && result.activeTime < best.activeTime))) {
                entry.result = result
            }
        } else if result.stars >= entry.stars { entry.result = result }
        entry.stars = max(entry.stars, result.stars)
        entry.fastest = min(entry.fastest ?? result.activeTime, result.activeTime)
        entry.maxButtons = max(entry.maxButtons ?? result.buttonsCollected, result.buttonsCollected)
        guard previous != entry else { return false }
        records[id] = entry
        return true
    }
}

public struct StoryProgressStore {
    private let storage: UserDefaults
    private let key = "RexAndTeddy.story.progress.v3"
    private let previousRatedKey = "RexAndTeddy.story.progress.v2"
    private let legacyKey = "RexAndTeddy.story.progress.v1"

    public init(storage: UserDefaults = .standard) { self.storage = storage }

    public func load() -> StoryProgress {
        if storage.object(forKey: key) != nil {
            guard let data = storage.data(forKey: key),
                  let records = try? JSONDecoder().decode([String: StoryProgress.Record].self, from: data)
            else { return StoryProgress() }
            return StoryProgress(stored: records)
        }
        // The shorter, physically changed chapters make older time and pickup
        // records incomparable. Preserve earned stars/unlocks, not stale scores.
        if let data = storage.data(forKey: previousRatedKey),
           let previous = try? JSONDecoder().decode([String: StoryProgress.Record].self, from: data) {
            return StoryProgress(stored: previous.mapValues { StoryProgress.Record(stars: $0.stars) })
        }
        // Previous versions had no star grade. Preserve known earned progress
        // as 1 star, without inventing a time or button record.
        let keys = Set(storage.stringArray(forKey: legacyKey) ?? [])
        let migrated = StoryCampaign.levels.prefix { keys.contains($0.id.saveKey) }
        return StoryProgress(stored: Dictionary(uniqueKeysWithValues:
            migrated.map { ($0.id.saveKey, StoryProgress.Record(stars: 1)) }))
    }

    public func save(_ progress: StoryProgress) {
        let records = Dictionary(uniqueKeysWithValues: progress.records.map { ($0.key.saveKey, $0.value) })
        if let data = try? JSONEncoder().encode(records) {
            storage.set(data, forKey: key)
            storage.removeObject(forKey: previousRatedKey)
            storage.removeObject(forKey: legacyKey)
        }
    }

    public func reset() {
        storage.removeObject(forKey: key)
        storage.removeObject(forKey: previousRatedKey)
        storage.removeObject(forKey: legacyKey)
    }
}

/// A chapter owns exactly three lives. Room transitions never replenish them.
public struct ChapterHearts: Equatable, Codable {
    public static let maximum = 3
    public private(set) var remaining: Int

    public init(remaining: Int = ChapterHearts.maximum) {
        self.remaining = max(0, min(Self.maximum, remaining))
    }

    /// Called once for a transition into the lost phase, not on every frame.
    @discardableResult
    public mutating func lose() -> Bool {
        guard remaining > 0 else { return false }
        remaining -= 1
        return true
    }

    public var exhausted: Bool { remaining == 0 }
    public mutating func restartChapter() { remaining = Self.maximum }
}

/// Save only a safe room boundary and banked results, never transient physics.
public struct ChapterCheckpoint: Codable, Equatable {
    private let schema: Int
    public let stageID: StoryStageID
    public let roomIndex: Int
    public let bankedButtons: Int
    public let activeTime: Double
    public let remainingHearts: Int

    public init(stageID: StoryStageID, roomIndex: Int, bankedButtons: Int,
                activeTime: Double, remainingHearts: Int) {
        schema = 2
        self.stageID = stageID
        self.roomIndex = roomIndex
        self.bankedButtons = bankedButtons
        self.activeTime = activeTime
        self.remainingHearts = remainingHearts
    }

    public var isValid: Bool {
        guard schema == 2, let stage = StoryCampaign.stage(stageID),
              stage.rooms.indices.contains(roomIndex), (0...ChapterHearts.maximum).contains(remainingHearts),
              bankedButtons >= 0, activeTime.isFinite, activeTime >= 0 else { return false }
        if remainingHearts == 0 { return roomIndex == 0 && bankedButtons == 0 && activeTime == 0 }
        let possible = stage.rooms.prefix(roomIndex).reduce(0) {
            $0 + $1.level.collectibleButtons(for: $1.challenge).count
        }
        return bankedButtons <= possible
    }
}

public struct ChapterCheckpointStore {
    private struct Envelope: Codable {
        var records: [String: ChapterCheckpoint] = [:]
        var latest: StoryStageID?
    }
    private let storage: UserDefaults
    private let key = "RexAndTeddy.story.checkpoints.v1"
    public init(storage: UserDefaults = .standard) { self.storage = storage }

    private func envelope() -> Envelope {
        guard let data = storage.data(forKey: key),
              let decoded = try? JSONDecoder().decode(Envelope.self, from: data)
        else { return Envelope() }
        return decoded
    }

    public func load(for id: StoryStageID) -> ChapterCheckpoint? {
        guard let value = envelope().records[id.saveKey], value.stageID == id,
              value.isValid else { return nil }
        return value
    }

    public func latest() -> ChapterCheckpoint? {
        guard let id = envelope().latest else { return nil }
        return load(for: id)
    }

    // One encoded value keeps chapter progress, life count and last-played identity together.
    public func save(_ checkpoint: ChapterCheckpoint) {
        guard checkpoint.isValid else { return }
        var value = envelope()
        value.records[checkpoint.stageID.saveKey] = checkpoint
        value.latest = checkpoint.stageID
        if let data = try? JSONEncoder().encode(value) { storage.set(data, forKey: key) }
    }

    public func clear(for stage: StoryStageID) {
        var value = envelope()
        value.records.removeValue(forKey: stage.saveKey)
        if value.latest == stage { value.latest = nil }
        if let data = try? JSONEncoder().encode(value) { storage.set(data, forKey: key) }
    }
}
