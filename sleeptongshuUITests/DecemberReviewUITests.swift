import XCTest

final class DecemberReviewUITests: XCTestCase {
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-reset-theme", "-ui-testing-reduce-motion", "-ui-testing-light"] + extra
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["测睡眠"].waitForExistence(timeout: 8))
        return app
    }
    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "v0612-synthetic-" + name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testClockAnswerHasOneVisibleConfirmationAndAdvances() {
        let app = launch()
        app.tabBars.buttons["测睡眠"].tap()
        app.revealElement(app.buttons["startPSQI"]); app.buttons["startPSQI"].tap()
        XCTAssertTrue(app.datePickers["psqiClock"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["确认这个时间"].exists)
        let next = app.buttons["psqiNext"]
        XCTAssertTrue(next.isHittable); XCTAssertTrue(next.label.contains("确认并继续"))
        shot(app, "psqi-compact-clock")
        next.tap()
        XCTAssertTrue(app.textFields["psqiNumber"].waitForExistence(timeout: 4))
        shot(app, "psqi-next-question")
    }
    func testBodyAgeLeadsAndAppearanceUsesSelectableSwatches() {
        let app = launch(["-ui-testing-health"])
        app.openGroveSection("健康")
        XCTAssertTrue(app.staticTexts["身体年龄参考"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["fitnessAgeHelp"].isHittable)
        XCTAssertFalse(app.staticTexts["系统睡眠"].exists)
        shot(app, "body-age-first")
        app.buttons["closeGroveModule"].tap()
        app.tabBars.buttons["用户中心"].tap()
        let settings = app.buttons["enhancedSettings"]; app.revealElement(settings); settings.tap()
        app.buttons["外观"].tap()
        let blush = app.buttons["canopyPalette-blush"]; app.revealElement(blush); blush.tap()
        XCTAssertEqual(blush.value as? String, "已选择")
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        shot(app, "appearance-swatches")
    }
    func testStageSheetHasConsistentHeightAndTrendShowsCalendarDates() {
        let app = launch(["-ui-testing-empty-sleep"])
        let timeline = app.otherElements["sleepStageTimeline"]
        XCTAssertTrue(timeline.waitForExistence(timeout: 5))
        app.revealSleepHomeElement(timeline)
        timeline.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.navigationBars["阶段详情"].waitForExistence(timeout: 4))
        shot(app, "stage-fixed-sheet")
        let top = app.navigationBars["阶段详情"].frame.minY
        app.buttons["完成"].tap()
        timeline.coordinate(withNormalizedOffset: .init(dx: 0.7, dy: 0.5)).tap()
        XCTAssertTrue(app.navigationBars["阶段详情"].waitForExistence(timeout: 4))
        XCTAssertEqual(app.navigationBars["阶段详情"].frame.minY, top, accuracy: 3)
        app.buttons["完成"].tap()
        app.openGroveSection("趋势")
        XCTAssertTrue(app.otherElements["sleepTrendChart"].waitForExistence(timeout: 5))
        shot(app, "seven-calendar-dates-empty")
    }
    func testEveningTipUsesCompactSheetAndCanBeDismissed() {
        let app = launch()
        app.tabBars.buttons["助眠工具"].tap()
        let card = app.buttons["openTonightCard"]; app.revealElement(card); card.tap()
        let habits = app.buttons["goodnightHabits"]; app.revealElement(habits); habits.tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "调暗灯光")).firstMatch.tap()
        XCTAssertTrue(app.buttons["知道了"].waitForExistence(timeout: 4))
        shot(app, "evening-tip-sheet")
        app.buttons["知道了"].tap()
        XCTAssertTrue(app.navigationBars["睡前小习惯"].waitForExistence(timeout: 4))
    }
}
