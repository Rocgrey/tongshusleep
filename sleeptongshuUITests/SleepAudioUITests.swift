import XCTest

final class SleepAudioUITests: XCTestCase {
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
