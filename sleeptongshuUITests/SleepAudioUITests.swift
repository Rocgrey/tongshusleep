import XCTest

final class SleepAudioUITests: XCTestCase {
    func testTimerChoicePersistsAcrossLaunches() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-dark"]
        app.launch()
        app.tabBars.buttons["助眠工具"].tap()
        let music = app.buttons["groveNoise"]
        app.revealElement(music)
        let tonight = app.buttons["openTonightCard"]
        XCTAssertEqual(music.frame.width, tonight.frame.width, accuracy: 1)
        XCTAssertEqual(music.frame.height, tonight.frame.height, accuracy: 1)
        let cards = XCTAttachment(screenshot: app.screenshot())
        cards.name = "music-card"; cards.lifetime = .keepAlways; add(cards)
        music.tap()
        let timer = app.buttons["noiseTimer"]
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        timer.tap()
        app.buttons["15 分钟"].tap()
        app.terminate()
        app.launchArguments += ["-ui-testing-notification-route", "noise"]
        app.launch()
        XCTAssertTrue(timer.waitForExistence(timeout: 8))
        XCTAssertTrue(timer.label.contains("15") || (timer.value as? String)?.contains("15") == true)
        XCTAssertTrue(app.buttons["noisePlayPause"].label.contains("播放"))
        timer.tap()
        app.buttons["30 分钟"].tap()
        app.terminate()
    }

    func testSoundPlaybackAndPurposeFiltersInLightAndDark() {
        continueAfterFailure = false
        for mode in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing", "-ui-testing-reset-theme", "-ui-testing-" + mode,
                                   "-ui-testing-notification-route", "noise"]
            app.launch()
            XCTAssertTrue(app.buttons["noisePlayPause"].waitForExistence(timeout: 10))
            app.buttons["noisePlayPause"].tap()
            XCTAssertTrue(app.staticTexts["正在陪伴你"].waitForExistence(timeout: 8))
            let smart = app.switches["smartSleepStop"]
            XCTAssertTrue(smart.waitForExistence(timeout: 5))
            if smart.value as? String != "1" { smart.coordinate(withNormalizedOffset: .init(dx: 0.94, dy: 0.5)).tap() }
            XCTAssertTrue(app.staticTexts["smartSleepStatus"].waitForExistence(timeout: 4))
            XCTAssertTrue(app.staticTexts["smartSleepStatus"].label.contains("按定时停止"))
            let playing = XCTAttachment(screenshot: app.screenshot())
            playing.name = "licensed-audio-" + mode + "-test-data"; playing.lifetime = .keepAlways; add(playing)
            smart.coordinate(withNormalizedOffset: .init(dx: 0.94, dy: 0.5)).tap()
            XCTAssertTrue(app.staticTexts["smartSleepStatus"].waitForNonExistence(timeout: 3))
            app.buttons["noisePlayPause"].tap()
            XCTAssertTrue(app.buttons["noisePlayPause"].label.contains("播放"))
            XCTAssertFalse(app.buttons["currentSoundCredits"].exists)
            app.buttons["noiseStop"].tap()
            XCTAssertTrue(app.buttons["noisePlayPause"].label.contains("播放"))
            let purpose = app.segmentedControls["soundCategory"]
            app.revealElement(purpose)
            XCTAssertTrue(purpose.buttons["降频放松"].exists)
            XCTAssertTrue(purpose.buttons["屏蔽噪音"].exists)
            XCTAssertTrue(purpose.buttons["安抚情绪"].exists)
            app.terminate()
        }
    }
}
