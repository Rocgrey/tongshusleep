import XCTest

final class SleepHomeCardsUITests: XCTestCase {
    private func launch(_ args: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-empty-sleep", "-ui-testing-reset-theme", "-ui-testing-reduce-motion"] + args
        app.launch()
        XCTAssertTrue(app.staticTexts["桐深睡眠"].waitForExistence(timeout: 8))
        return app
    }

    func testEmptySourcesUseExamplesAndKeepLocalStoreEmpty() {
        let app = launch(["-ui-testing-light"])
        shot(app, "home-light-example")
        for title in ["设备记录", "系统健康", "全部记录"] {
            app.selectSleepSource(title)
            let marker = app.staticTexts["sleepExampleSource"]
            app.revealSleepHomeElement(marker)
            XCTAssertEqual(marker.label, title + " · 等待真实记录")
            XCTAssertTrue(app.otherElements["sleepStageTimeline"].exists)
            XCTAssertFalse(app.staticTexts["暂无系统睡眠"].exists)
            XCTAssertFalse(app.staticTexts["从第一晚开始"].exists)
            shot(app, "example-" + title)
        }
        let trend = app.otherElements["sleepExampleTrend"]
        app.revealSleepHomeElement(trend)
        shot(app, "example-trend")
        let monitoring = app.buttons["grove-monitoring"]
        app.revealSleepHomeElement(monitoring); monitoring.tap()
        let local = app.buttons["localData"]
        app.revealElement(local); local.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "0 条")).firstMatch.waitForExistence(timeout: 5))
        shot(app, "examples-not-persisted")
    }

    func testRealDeviceRecordUsesFiveCardsAndKeepsDetailsCollapsed() {
        let app = launch(["-ui-testing-device-sleep", "-ui-testing-dense-bio", "-ui-testing-dark"])
        let controls = app.buttons["sleepDashboardSource"]
        app.revealSleepHomeElement(controls)
        let date = app.buttons["选择睡眠日期"]
        let original = date.value as? String
        app.buttons["上一晚"].tap()
        XCTAssertNotEqual(date.value as? String, original)
        app.buttons["下一晚"].tap()
        XCTAssertEqual(date.value as? String, original)
        let timeline = app.otherElements["sleepStageTimeline"]
        app.revealSleepHomeElement(timeline)
        XCTAssertFalse(app.otherElements["sleepExampleCharts"].exists)
        XCTAssertFalse(app.buttons["睡眠参考分说明"].exists)
        shot(app, "real-layout-device-fixture")
        let vitals = app.otherElements["bioNightChart"]
        app.revealSleepHomeElement(vitals)
        shot(app, "body-signals-device-fixture")
        let trend = app.segmentedControls["homeTrendRange"]
        app.revealSleepHomeElement(trend); trend.buttons["近 30 天"].tap()
        XCTAssertTrue(app.otherElements["sleepRealTrend"].exists)
        shot(app, "real-trend-device-fixture")
        let explanation = app.buttons["解读"]
        app.revealSleepHomeElement(explanation)
        XCTAssertFalse(app.buttons["sleepAnalysisHelp"].exists)
        explanation.tap()
        let help = app.buttons["sleepAnalysisHelp"]
        app.revealSleepHomeElement(help); help.tap()
        XCTAssertTrue(app.staticTexts["这一晚的解读"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["openSleepUpload"].exists)
        shot(app, "interpretation-help")
    }

    func testLargeTypeKeepsSourcesExamplesAndShortcutsReachable() {
        let app = launch(["-ui-testing-dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        app.revealSleepHomeElement(app.buttons["openTonightCard"])
        shot(app, "home-large-type")
        app.selectSleepSource("系统健康")
        app.revealSleepHomeElement(app.buttons["readHealthOverview"])
        XCTAssertEqual(app.buttons.matching(identifier: "readHealthOverview").count, 1)
        shot(app, "health-example-large-type")
        app.revealSleepHomeElement(app.buttons["grove-classroom"])
        app.buttons["grove-classroom"].tap()
        XCTAssertTrue(app.segmentedControls["classroomSections"].waitForExistence(timeout: 5))
    }

    func testHealthOverviewEmptyReusesReadOnlyExampleCards() {
        let app = launch(["-ui-testing-light"])
        app.tabBars.buttons["用户中心"].tap()
        app.openGroveSection("健康")
        let example = app.otherElements["sleepExampleOverview"]
        app.revealElement(example)
        XCTAssertTrue(app.staticTexts["示例图 · 非本人数据"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "readHealthOverview").count, 1)
        XCTAssertFalse(app.staticTexts["等待健康记录"].exists)
        shot(app, "health-empty-example")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "v067-" + name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
