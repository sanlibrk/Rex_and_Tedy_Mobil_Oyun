import XCTest

/// Actual production UI interactions on a scratch simulator. No App Store
/// build-only feature or hidden gameplay entrypoint is introduced.
final class RexFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
    }

    private func tap(_ id: String, timeout: TimeInterval = 10) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: timeout), id)
        XCTAssertTrue(button.isHittable, id)
        button.tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func stageButton(world: Int, chapter: Int) -> XCUIElement {
        tap("story.world.select.\(world)")
        let stage = app.buttons["stage-\(world)-\(chapter)"]
        let scroll = app.scrollViews["story.chapter.scroll"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 8))
        XCTAssertTrue(stage.waitForExistence(timeout: 8), "Chapter list must contain \(world)-\(chapter)")
        XCTAssertTrue(stage.isEnabled, "Seeded chapter should be unlocked")
        // Short directional drags instead of high-momentum swipes. The old
        // one-direction loop overshot Pillow Forest into Night Station.
        for _ in 0..<12 where !stage.isHittable {
            let below = stage.frame.midY > scroll.frame.midY
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: below ? 0.82 : 0.18))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: below ? 0.36 : 0.64))
            start.press(forDuration: 0.08, thenDragTo: end)
        }
        XCTAssertTrue(stage.isHittable, "Chapter \(world)-\(chapter) cannot be reached")
        return stage
    }

    private func openStage(_ world: Int, _ chapter: Int) {
        tap("menu.story")
        stageButton(world: world, chapter: chapter).tap()
        XCTAssertTrue(app.buttons["game.pause"].waitForExistence(timeout: 15))
        let primary = app.buttons["game.primary"]
        if primary.waitForExistence(timeout: 2), primary.isHittable { primary.tap() }
        XCTAssertTrue(app.staticTexts["game.hud"].waitForExistence(timeout: 8))
    }

    private func pauseAndExit() {
        tap("game.pause")
        tap("pause.exit")
        XCTAssertTrue(app.buttons["menu.story"].waitForExistence(timeout: 10))
    }

    func testMenuAudioPauseContinueAndEndless() {
        XCTAssertTrue(app.buttons["menu.story"].waitForExistence(timeout: 15))
        capture("01-main-menu")
        tap("menu.audio")
        let effects = app.buttons["audio.effects"]
        let music = app.buttons["audio.music"]
        XCTAssertTrue(effects.waitForExistence(timeout: 8))
        let beforeEffects = effects.label, beforeMusic = music.label
        effects.tap(); XCTAssertNotEqual(effects.label, beforeEffects)
        XCTAssertEqual(music.label, beforeMusic)
        music.tap(); XCTAssertNotEqual(music.label, beforeMusic)
        music.tap(); effects.tap()
        capture("02-audio-settings")
        tap("audio.close")
        tap("menu.story")
        XCTAssertTrue(app.staticTexts["story.journey.progress"].waitForExistence(timeout: 8))
        capture("03-chapter-selection")
        stageButton(world: 1, chapter: 1).tap()
        let primary = app.buttons["game.primary"]
        if primary.waitForExistence(timeout: 2), primary.isHittable { primary.tap() }
        XCTAssertTrue(app.staticTexts["game.hud"].waitForExistence(timeout: 10))
        capture("04-story-play")
        let movement = app.buttons["game.control.right"]
        XCTAssertTrue(movement.isHittable)
        movement.press(forDuration: 0.45)
        tap("game.pause")
        XCTAssertTrue(app.buttons["pause.resume"].waitForExistence(timeout: 5))
        capture("05-pause")
        tap("pause.restart")
        let confirmation = app.alerts.firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        let cancel = confirmation.buttons["Vazgeç"]
        if cancel.exists { cancel.tap() }
        else { confirmation.buttons["Cancel"].tap() }
        tap("pause.resume")
        XCTAssertTrue(app.buttons["game.pause"].waitForExistence(timeout: 5))
        pauseAndExit()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["menu.continue"].waitForExistence(timeout: 10))
        tap("menu.continue")
        if primary.waitForExistence(timeout: 2), primary.isHittable { primary.tap() }
        XCTAssertTrue(app.buttons["game.pause"].waitForExistence(timeout: 5))
        capture("06-checkpoint-continue")
        pauseAndExit()
        tap("menu.endless.rex")
        tap("endless.primary")
        // The live runner reaches its first gap in roughly three seconds.
        // XCTest's repeated waitForExistence polls each consume a second;
        // perform the real inputs before the runner can fall unaided.
        let jump = app.buttons["endless.jump"]
        let skill = app.buttons["endless.skill"]
        XCTAssertTrue(skill.exists && skill.isHittable)
        XCTAssertTrue(jump.exists && jump.isHittable)
        skill.tap()
        XCTAssertTrue(jump.isHittable)
        capture("07-endless-mode")
        // Pause/exit remains available whether the run is live or finished.
        pauseAndExit()
    }

    func testEndlessRecordAfterDeathRetryAndRelaunchWithDirectExit() {
        func number(_ label: String) -> Int {
            Int(label.components(separatedBy: ":").last?.filter { $0.isNumber } ?? "") ?? -1
        }
        let rex = app.buttons["menu.endless.rex"]
        let teddy = app.buttons["menu.endless.teddy"]
        XCTAssertTrue(rex.waitForExistence(timeout: 15))
        let priorRex = number(rex.label)
        let priorTeddy = number(teddy.label)
        XCTAssertGreaterThanOrEqual(priorRex, 0)
        XCTAssertGreaterThanOrEqual(priorTeddy, 0)

        func finishRun(_ id: String, oldBest: Int) -> (Int, String) {
            tap(id); tap("endless.primary")
            let exit = app.buttons["endless.exit"]
            // Actual run with no inputs: all three hearts are lost.
            XCTAssertTrue(exit.waitForExistence(timeout: 60))
            XCTAssertTrue(exit.isHittable)
            let hud = app.staticTexts["endless.hud"]
            let result = app.staticTexts["endless.result"]
            XCTAssertTrue(result.exists && hud.exists)
            let score = number(hud.label), best = number(result.label)
            XCTAssertGreaterThan(score, 0)
            XCTAssertEqual(best, max(oldBest, score))
            let date = app.staticTexts["endless.record.date"]
            XCTAssertTrue(date.exists && date.isHittable)
            if score > oldBest {
                XCTAssertTrue(date.label.contains(":"), "A new record includes local time")
                XCTAssertTrue(date.label.contains(where: { $0.isNumber }))
            }
            return (best, date.label)
        }
        let (bestRex, rexDate) = finishRun("menu.endless.rex", oldBest: priorRex)
        capture("17-endless-final-death")
        tap("endless.primary") // Retry, never visit the menu.
        app.terminate()
        app.launch()
        XCTAssertTrue(rex.waitForExistence(timeout: 15))
        XCTAssertEqual(number(rex.label), bestRex)
        XCTAssertEqual(app.staticTexts["menu.endless.rex.date"].label, rexDate)
        XCTAssertEqual(number(teddy.label), priorTeddy)

        let (bestTeddy, teddyDate) = finishRun("menu.endless.teddy", oldBest: priorTeddy)
        tap("endless.exit")
        XCTAssertTrue(rex.waitForExistence(timeout: 10))
        XCTAssertEqual(number(rex.label), bestRex)
        XCTAssertEqual(number(teddy.label), bestTeddy)
        XCTAssertEqual(app.staticTexts["menu.endless.rex.date"].label, rexDate)
        XCTAssertEqual(app.staticTexts["menu.endless.teddy.date"].label, teddyDate)
    }

    /// The real cold-launch scene must automatically reach the menu. Verify
    /// both persisted switches through the actual settings UI, not hidden
    /// launch arguments or a test-only entry point.
    func testColdLaunchAudioPreferencesSurviveRelaunch() {
        tap("menu.audio", timeout: 15)
        let effects = app.buttons["audio.effects"]
        let music = app.buttons["audio.music"]
        XCTAssertTrue(effects.waitForExistence(timeout: 8))
        XCTAssertTrue(music.exists)
        let initialEffects = effects.label
        let initialMusic = music.label
        effects.tap()
        XCTAssertNotEqual(effects.label, initialEffects)
        XCTAssertEqual(music.label, initialMusic)
        music.tap()
        XCTAssertNotEqual(music.label, initialMusic)
        let savedEffects = effects.label
        let savedMusic = music.label
        tap("audio.close")
        app.terminate()
        app.launch()
        tap("menu.audio", timeout: 15)
        XCTAssertTrue(effects.waitForExistence(timeout: 8))
        XCTAssertEqual(effects.label, savedEffects)
        XCTAssertEqual(music.label, savedMusic)
        // Restore settings so storefront captures and other scenarios are
        // independent of test execution order.
        effects.tap()
        music.tap()
        XCTAssertEqual(effects.label, initialEffects)
        XCTAssertEqual(music.label, initialMusic)
        tap("audio.close")
        XCTAssertTrue(app.buttons["menu.story"].waitForExistence(timeout: 10))
    }

    /// Each scenario is selected through the normal chapter menu after the
    /// runner seeds fictional unlocked progress/checkpoints on this simulator.
    func testCaptureMechanicsFromLocalCheckpoints() {
        let scenarios = [
            (1, 1, "08-team-relay"),
            (1, 2, "09-cargo-puzzle"),
            (1, 3, "10-timed-passage"),
            (1, 10, "11-guardian"),
            (2, 1, "12-moving-ferry"),
            (3, 4, "13-chase"),
            (3, 10, "14-final-rescue")
        ]
        for (world, chapter, title) in scenarios {
            openStage(world, chapter)
            capture(title)
            pauseAndExit()
        }
        // Fictional checkpoint enters a real combat room through the regular
        // menu. Fire must spend a finite charge even when it misses.
        openStage(1, 4)
        let fire = app.buttons["game.control.fire"]
        XCTAssertTrue(fire.waitForExistence(timeout: 8))
        XCTAssertTrue(fire.isHittable && fire.isEnabled)
        XCTAssertEqual((fire.value as? String)?.replacingOccurrences(of: " ", with: ""), "1/4")
        fire.tap()
        let depleted = NSPredicate { _, _ in
            (fire.value as? String)?.replacingOccurrences(of: " ", with: "") == "0/4"
        }
        expectation(for: depleted, evaluatedWith: fire)
        waitForExpectations(timeout: 5)
        XCTAssertFalse(fire.isEnabled)
        capture("15-combat-ammo")
        let move = app.buttons["game.control.right"]
        XCTAssertTrue(move.isHittable)
        move.press(forDuration: 0.46)
        // The real shot breaks the nearby supply crate; the walk collects
        // its two-charge drop AND the separate one-charge road ember.
        let collected = NSPredicate { _, _ in
            (fire.value as? String)?.replacingOccurrences(of: " ", with: "") == "3/4"
        }
        expectation(for: collected, evaluatedWith: fire)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(fire.isEnabled)
        capture("16-combat-collected-ember")
        // The replenished breath is usable and spends exactly one charge.
        fire.tap()
        let spentAgain = NSPredicate { _, _ in
            (fire.value as? String)?.replacingOccurrences(of: " ", with: "") == "2/4"
        }
        expectation(for: spentAgain, evaluatedWith: fire)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(fire.isEnabled)
        pauseAndExit()
    }
}
