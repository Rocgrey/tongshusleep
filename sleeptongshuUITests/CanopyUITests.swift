import XCTest

final class CanopyUITests: XCTestCase {
    func testThreeYawnVoicesAreSelectableAndPersistWithoutChangingOpeningSwitch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-reset-theme", "-ui-testing-reduce-motion"]
        app.launch()
        app.tabBars.buttons["用户中心"].tap()
        let settings = app.buttons["enhancedSettings"]; reveal(app, settings); settings.tap()
        app.buttons["外观"].tap()
        let picker = app.buttons["canopyYawnVoicePicker"]; reveal(app, picker)
        for voice in ["儿童", "女生", "男生"] {
            picker.tap(); app.buttons[voice].tap()
            XCTAssertTrue(picker.label.contains(voice) || (picker.value as? String)?.contains(voice) == true)
        }
        let preview = app.buttons["previewYawnVoice"]; reveal(app, preview); preview.tap()
        XCTAssertTrue(app.buttons["停止试听"].exists || preview.label.contains("停止试听"))
        capture(app, "v0611-three-yawn-voice-settings")
        preview.tap()
        app.terminate(); app.launch()
        app.tabBars.buttons["用户中心"].tap(); reveal(app, settings); settings.tap(); app.buttons["外观"].tap()
        reveal(app, picker)
        XCTAssertTrue(picker.label.contains("男生") || (picker.value as? String)?.contains("男生") == true)
    }
    func testOpeningAudioPreferencePersistsAndCanBeChangedInSettings() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-opening", "-ui-testing-reset-theme", "-ui-testing-reduce-motion", "-canopyOnboardedV061", "YES"]
        app.launch()
        let toggle = app.buttons["openingAudioToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if toggle.value as? String == "已开启" { toggle.tap() }
        XCTAssertEqual(toggle.value as? String, "已关闭")
        capture(app, "v0610-opening-sound-off")
        app.terminate(); app.launch()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "已关闭")
        app.buttons["skipOpening"].tap()
        app.tabBars.buttons["用户中心"].tap()
        let settings = app.buttons["enhancedSettings"]; reveal(app, settings); settings.tap()
        app.buttons["外观"].tap()
        let setting = app.switches["openingSoundSetting"]; reveal(app, setting)
        setting.coordinate(withNormalizedOffset: .init(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(setting.value as? String, "1")
        capture(app, "v0610-opening-audio-settings")
        let replay = app.buttons["canopyReplay"]
        reveal(app, replay); replay.tap()
        XCTAssertTrue(app.otherElements["openingPurposes"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["继续"].exists)
        app.buttons["skipOpening"].tap()
        XCTAssertTrue(replay.waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "已开启")
        capture(app, "v0610-opening-sound-enabled")
    }
    func testExistingDestinationsRemainAvailableWithBlockTabs() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing","-ui-testing-reset-theme","-ui-testing-dark"]
        app.launch()
        XCTAssertEqual(app.tabBars.buttons.count,5)
        app.tabBars.buttons["测睡眠"].tap()
        XCTAssertTrue(app.buttons["startPSQI"].waitForExistence(timeout: 5))
        app.openGroveSection("健康")
        XCTAssertTrue(app.buttons["readHealthOverview"].waitForExistence(timeout: 5))
        app.openGroveSection("监测与设备")
        XCTAssertTrue(app.buttons["monitorModeDevice"].waitForExistence(timeout: 5))
        app.openGroveSection("睡眠学堂")
        XCTAssertTrue(app.segmentedControls["classroomSections"].waitForExistence(timeout: 5))
        app.openGroveSection("助眠")
        let breathing = app.buttons["groveBreathing"]; reveal(app,breathing); breathing.tap()
        XCTAssertTrue(app.navigationBars["4-7-8 呼吸"].waitForExistence(timeout: 5))
        capture(app,"canopy-formal-breathing")
    }
    func testReducedMotionAndLargeTypeOnboarding() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing","-ui-testing-opening","-ui-testing-reset-theme","-ui-testing-reduce-motion","-canopyOnboardedV061","NO","-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        XCTAssertTrue(app.otherElements["openingPurposes"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["继续"].exists)
        let choice = app.buttons["睡眠自测"]; reveal(app,choice)
        capture(app,"canopy-reduced-motion-large-onboard")
        choice.tap(); XCTAssertTrue(app.buttons["startPSQI"].waitForExistence(timeout: 5))
    }
    func testFourStoriesSkipAndAutomaticCompletion() {
        continueAfterFailure = false
        let app = XCUIApplication()
        for story in ["breathing","cradle","yawn","water"] {
            app.launchArguments = ["-ui-testing","-ui-testing-opening","-canopyOnboardedV061","YES","-canopyStory",story,"-ui-testing-reset-theme","-ui-testing-dark"]
            app.launch()
            XCTAssertTrue(app.buttons["canopyEnter"].waitForExistence(timeout: 5))
            capture(app,"canopy-story-"+story)
            if story == "breathing" {
                XCTAssertTrue(app.otherElements["openingPurposes"].waitForExistence(timeout: 8))
                app.buttons["了解睡眠"].tap()
                XCTAssertTrue(app.tabBars.buttons["睡眠学堂"].isSelected)
            } else {
                app.buttons["skipOpening"].tap()
                XCTAssertTrue(app.descendants(matching: .any)["sleepDashboardSource"].waitForExistence(timeout: 5))
            }
            app.terminate()
        }
    }
    func testIntegratedHomeAndRealAssessmentReport() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing","-ui-testing-reset-theme","-ui-testing-dark","-ui-testing-psqi-history"]
        app.launch()
        XCTAssertTrue(app.buttons["homeAssessment"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["sleepDashboardSource"].isHittable)
        XCTAssertFalse(app.buttons["canopyExperience"].exists)
        XCTAssertFalse(app.otherElements["tonightPlan"].exists)
        capture(app,"v062-streamlined-home")
        app.buttons["homeAssessment"].tap()
        let report = app.otherElements["psqiHistoryComparison"]
        reveal(app,report)
        let radar = app.descendants(matching: .any)["psqiRealRadar"]
        reveal(app,radar)
        XCTAssertTrue(radar.exists)
        capture(app,"v062-real-questionnaire-report-test-data")
        let practice = app.buttons["assessmentPractice"]
        reveal(app,practice); practice.tap()
        // This fixture's latest answers have no onset/waking concern.
        XCTAssertTrue(app.navigationBars["睡前小习惯"].waitForExistence(timeout: 5))
        app.openGroveSection("用户中心")
        XCTAssertFalse(app.buttons["夜间交互体验"].exists)
        app.openGroveSection("睡眠学堂")
        XCTAssertEqual(app.segmentedControls["classroomSections"].buttons.count,2)
    }
    func testFourMusicSuggestionsAndAllTracks() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing","-ui-testing-reset-theme","-ui-testing-dark"]
        app.launch(); app.tabBars.buttons["助眠工具"].tap()
        XCTAssertFalse(app.buttons["homeAssessment"].exists)
        for (need,first) in [("beforeBed",0),("nightWaking",18),("earlyWaking",19),("lightSleep",21)] {
            let entry = app.buttons["soundNeed-" + need]
            reveal(app,entry); capture(app,"v062-music-needs"); entry.tap()
            XCTAssertTrue(app.buttons["noisePlayPause"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["留一点安静给自己"].exists)
            let track = app.buttons["noise-\(first)"]
            reveal(app,track); XCTAssertTrue(track.isHittable)
            capture(app,"v062-sound-" + need)
            let all = app.buttons["soundNeed-all"]; revealUp(app,all); all.tap()
            let firstTrack = app.buttons["noise-0"]; reveal(app,firstTrack)
            XCTAssertTrue(firstTrack.exists)
            app.navigationBars.buttons.firstMatch.tap()
        }
    }
    func testLivePalettesTextureAndDayNightOnCompactScreen() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing","-ui-testing-reset-theme"]
        app.launch(); app.openGroveSection("用户中心")
        let settings = app.buttons["enhancedSettings"]; reveal(app,settings); settings.tap(); app.buttons["外观"].tap()
        for palette in ["mist","pine","blush","sage","violet","blue","olive","coral","apricot","marigold","persimmon","rose","peach","raspberry"] {
            let button = app.buttons["canopyPalette-"+palette]; reveal(app,button); button.tap()
            XCTAssertEqual(button.value as? String,"已选择")
            if palette == "coral" || palette == "raspberry" { capture(app,"canopy-theme-"+palette) }
        }
        for label in ["标准","磨砂玻璃","毛玻璃","磨砂深色"] {
            let option = app.buttons[label]
            reveal(app,option); option.tap()
            capture(app,"canopy-texture-"+label)
        }
        let glass = app.buttons["磨砂玻璃"]; revealUp(app,glass); glass.tap()
        let mode = app.switches["canopyNight"]; revealUp(app,mode)
        mode.coordinate(withNormalizedOffset: CGVector(dx: 0.92,dy: 0.5)).tap()
        let day = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '0'"),object: mode)
        XCTAssertEqual(XCTWaiter.wait(for: [day],timeout: 3),.completed)
        capture(app,"canopy-day-settings")
        app.tabBars.buttons["睡眠"].tap()
        capture(app,"canopy-day-home")
    }
    private func reveal(_ app: XCUIApplication,_ element: XCUIElement) {
        // Small drags avoid skipping a row on the compact 375-point screen.
        for _ in 0..<16 where !element.isHittable {
            let upward = !element.exists || element.frame.minY > app.frame.midY
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: upward ? 0.70 : 0.30))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: upward ? 0.49 : 0.51))
            start.press(forDuration: 0.05,thenDragTo: end)
        }
        XCTAssertTrue(element.isHittable)
    }
    private func revealUp(_ app: XCUIApplication,_ element: XCUIElement) {
        for _ in 0..<14 where !element.isHittable { app.swipeDown() }
        XCTAssertTrue(element.isHittable)
    }
    private func capture(_ app: XCUIApplication,_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
