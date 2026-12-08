import XCTest

final class NightlyExperienceUITests: XCTestCase {
    func testAllThreeSourcesShowLabeledExamplesWithoutRealRecords() {
        continueAfterFailure = false
        let app = launch(["-ui-testing-empty-sleep", "-ui-testing-light"])
        let source = app.buttons["sleepDashboardSource"]
        XCTAssertTrue(source.value as? String == "设备记录")
        XCTAssertTrue(app.staticTexts["示例图 · 非本人数据"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["sleepStageTimeline"].exists)
        capture(app, "device-examples-not-personal")
        app.selectSleepSource("系统健康")
        XCTAssertTrue(app.staticTexts["示例图 · 非本人数据"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["sleepExampleSource"].label, "系统健康 · 等待真实记录")
        XCTAssertTrue(app.buttons["readHealthOverview"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "readHealthOverview").count, 1)
        capture(app, "system-health-examples-not-personal")
        app.selectSleepSource("全部记录")
        XCTAssertTrue(app.staticTexts["示例图 · 非本人数据"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["sleepExampleSource"].label, "全部记录 · 等待真实记录")
        let trends = app.buttons["grove-trends"]; app.revealElement(trends)
        XCTAssertTrue(trends.isHittable)
    }
    func testIncomingDeviceFixtureReplacesExamples() {
        continueAfterFailure = false
        let app = launch(["-ui-testing-empty-sleep", "-ui-testing-device-sleep", "-ui-testing-dark"])
        XCTAssertTrue(app.otherElements["sleepStageHero"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["示例图 · 非本人数据"].exists)
        XCTAssertTrue(app.staticTexts["设备界面测试示例 · 非真实数据"].exists)
        capture(app, "device-record-fixture-not-real")
        let source = app.buttons["sleepDashboardSource"]
        app.selectSleepSource("系统健康")
        XCTAssertTrue(app.staticTexts["示例图 · 非本人数据"].waitForExistence(timeout: 5))
        app.selectSleepSource("全部记录")
        XCTAssertTrue(app.otherElements["sleepStageHero"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["示例图 · 非本人数据"].exists)
    }
    func testBedtimeCardToolsAndScheduleUseRealDestinations() {
        continueAfterFailure = false
        let app = launch(["-ui-testing-empty-sleep", "-ui-testing-bedtime", "-ui-testing-dark"])
        XCTAssertFalse(app.buttons["openTonightCard"].exists)
        app.tabBars.buttons["助眠工具"].tap()
        let tonight = app.buttons["openTonightCard"]
        XCTAssertTrue(tonight.waitForExistence(timeout: 5))
        capture(app, "night-home-examples-not-personal")
        tonight.tap()
        XCTAssertTrue(app.navigationBars["今晚晚安卡"].waitForExistence(timeout: 5))
        capture(app, "goodnight-card")
        app.buttons["goodnightPractice"].tap()
        XCTAssertTrue(app.navigationBars["4-7-8 呼吸"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        let schedule = app.buttons.matching(NSPredicate(format: "label CONTAINS '我的作息计划'")).firstMatch
        app.revealElement(schedule); schedule.tap()
        XCTAssertTrue(app.navigationBars["作息与提醒"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["睡前晚安卡"].exists)
        XCTAssertTrue(app.switches["起床看睡眠"].exists)
        capture(app, "schedule-settings")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["今晚晚安卡"].waitForExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        let breathing = app.buttons["groveBreathing"]; app.revealElement(breathing); breathing.tap()
        XCTAssertTrue(app.navigationBars["4-7-8 呼吸"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["轻声语音引导"].exists)
        capture(app, "tools-breathing-preserved")
        app.navigationBars.buttons.firstMatch.tap()
        let music = app.buttons["groveNoise"]; app.revealElement(music); music.tap()
        XCTAssertTrue(app.navigationBars["音乐与白噪音"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["noisePlayPause"].exists)
    }
    func testClassroomSeriesExpandAndQuestionnaireExampleDisappearsForHistory() {
        continueAfterFailure = false
        let app = launch(["-ui-testing-light"])
        app.tabBars.buttons["睡眠学堂"].tap()
        XCTAssertTrue(app.buttons["classroomItem-insomnia-course"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["classroomLesson-course-l1"].exists)
        capture(app, "course-series")
        app.expandClassroomSeries("insomnia-course")
        let chapter = app.buttons["classroomLesson-course-l1"]; app.revealElement(chapter)
        XCTAssertTrue(chapter.isHittable)
        capture(app, "expanded-lessons")
        app.tabBars.buttons["测睡眠"].tap()
        XCTAssertTrue(app.staticTexts["复测趋势示例 · 非你的得分"].waitForExistence(timeout: 5))
        capture(app, "assessment-examples-not-personal")
        app.terminate()
        app.launchArguments += ["-ui-testing-psqi-history"]
        app.launch(); app.tabBars.buttons["测睡眠"].tap()
        XCTAssertFalse(app.staticTexts["复测趋势示例 · 非你的得分"].exists)
        let report = app.otherElements["psqiHistoryComparison"]; app.revealElement(report)
        XCTAssertTrue(report.exists)
    }
    func testLargeTypeTonightCardAndExampleChartsRemainReachable() {
        continueAfterFailure = false
        let app = launch(["-ui-testing-empty-sleep", "-ui-testing-bedtime", "-ui-testing-dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        app.tabBars.buttons["助眠工具"].tap()
        let tonight = app.buttons["openTonightCard"]; app.revealElement(tonight)
        XCTAssertTrue(tonight.isHittable)
        capture(app, "large-type-night-card")
        app.tabBars.buttons["睡眠"].tap()
        let connect = app.buttons["exampleConnectDevice"]; app.revealElement(connect)
        XCTAssertTrue(connect.isHittable)
        capture(app, "large-type-examples-not-personal")
    }
    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-reset-theme"] + arguments
        app.launch()
        return app
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let item = XCTAttachment(screenshot: app.screenshot())
        item.name = "v064-" + name; item.lifetime = .keepAlways; add(item)
    }
}
