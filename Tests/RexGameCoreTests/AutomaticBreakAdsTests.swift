import XCTest
@testable import RexGameCore

final class AutomaticBreakAdsTests: XCTestCase {
    private final class Fake: PreparedBreakAdProviding {
        var fill = BreakAdFill.readyChildSafe
        var acceptsPresentation = true
        private(set) var probes = 0
        private(set) var attempts: [UUID] = []
        func preparedFill(for event: GameBreak) -> BreakAdFill { probes += 1; return fill }
        func presentPreparedAd(for event: GameBreak) -> Bool { attempts.append(event.id); return acceptsPresentation }
    }

    private func sample(_ kind: GameBreak.Kind = .stageCompleted) -> GameBreak {
        GameBreak(id: UUID(), kind: kind)
    }

    private func context(_ time: TimeInterval = 100, online: Bool = true, foreground: Bool = true,
                         eligible: BreakAdContext.Eligibility = .approved) -> BreakAdContext {
        BreakAdContext(isOnline: online, isForeground: foreground, eligibility: eligible, uptime: time)
    }

    func testFailClosedWithoutProviderOrWithoutUnambiguousChildSafeContext() {
        let scheduler = AutomaticBreakAds(limits: .init(minimumNaturalBreaks: 1))
        let fake = Fake()
        XCTAssertEqual(scheduler.offer(sample(), in: context()), .unavailable)
        XCTAssertEqual(scheduler.offer(sample(), in: context(online: false), provider: fake), .offline)
        XCTAssertEqual(scheduler.offer(sample(), in: context(eligible: .declined), provider: fake), .declined)
        XCTAssertEqual(scheduler.offer(sample(), in: context(eligible: .unknown), provider: fake), .notEligible)
        XCTAssertEqual(fake.probes, 0)
        XCTAssertTrue(fake.attempts.isEmpty)
    }

    func testBackgroundBreakCannotReappearWhenAppReturns() {
        let scheduler = AutomaticBreakAds(limits: .init(minimumNaturalBreaks: 1))
        let fake = Fake()
        let finishedRun = sample(.endlessFinished)
        XCTAssertEqual(scheduler.offer(finishedRun, in: context(foreground: false), provider: fake), .inactive)
        XCTAssertEqual(scheduler.offer(finishedRun, in: context(), provider: fake), .duplicate)
        XCTAssertEqual(fake.probes, 0)
    }

    func testNoFillDoesNotPresentOrRetryAndOnlyNewBreakCanShow() {
        let scheduler = AutomaticBreakAds(limits: .init(minimumNaturalBreaks: 1))
        let fake = Fake()
        fake.fill = .noFill
        let completed = sample()
        XCTAssertEqual(scheduler.offer(completed, in: context(), provider: fake), .noFill)
        XCTAssertTrue(fake.attempts.isEmpty)
        fake.fill = .readyChildSafe
        XCTAssertEqual(scheduler.offer(completed, in: context(101), provider: fake), .duplicate)
        XCTAssertEqual(scheduler.offer(sample(.endlessFinished), in: context(120), provider: fake), .presented)
        XCTAssertEqual(fake.attempts.count, 1)
    }

    func testProviderCanDeclineToStartWithoutSpendingTheCap() {
        let scheduler = AutomaticBreakAds(limits: .init(minimumNaturalBreaks: 1, cooldown: 90, sessionMaximum: 1))
        let fake = Fake()
        fake.acceptsPresentation = false
        let completed = sample()
        XCTAssertEqual(scheduler.offer(completed, in: context(), provider: fake), .presentationDeclined)
        XCTAssertEqual(scheduler.offer(completed, in: context(101), provider: fake), .duplicate)
        fake.acceptsPresentation = true
        XCTAssertEqual(scheduler.offer(sample(), in: context(102), provider: fake), .presented)
        XCTAssertEqual(scheduler.offer(sample(), in: context(400), provider: fake), .sessionLimit)
    }

    func testCooldownDuplicatesBreakCountAndSessionCapAcrossModes() {
        let scheduler = AutomaticBreakAds(limits: .init(minimumNaturalBreaks: 2, cooldown: 180, sessionMaximum: 2))
        let fake = Fake()
        let opening = sample()
        XCTAssertEqual(scheduler.offer(opening, in: context(1), provider: fake), .insufficientBreaks)
        XCTAssertEqual(scheduler.offer(opening, in: context(2), provider: fake), .duplicate)
        let run = sample(.endlessFinished)
        XCTAssertEqual(scheduler.offer(run, in: context(3), provider: fake), .presented)
        XCTAssertEqual(scheduler.offer(sample(), in: context(4), provider: fake), .cooldown)
        XCTAssertEqual(scheduler.offer(sample(.endlessFinished), in: context(182), provider: fake), .cooldown)
        XCTAssertEqual(scheduler.offer(sample(), in: context(183), provider: fake), .presented)
        XCTAssertEqual(scheduler.offer(sample(), in: context(400), provider: fake), .sessionLimit)
        XCTAssertEqual(fake.attempts.count, 2)
    }

    func testRejectsInvalidOrBackwardsClock() {
        let scheduler = AutomaticBreakAds(limits: .init(minimumNaturalBreaks: 1, cooldown: 0))
        let fake = Fake()
        XCTAssertEqual(scheduler.offer(sample(), in: context(Double.nan), provider: fake), .invalidClock)
        XCTAssertEqual(scheduler.offer(sample(), in: context(100), provider: fake), .presented)
        XCTAssertEqual(scheduler.offer(sample(), in: context(80), provider: fake), .invalidClock)
        XCTAssertEqual(fake.attempts.count, 1)
    }
}
