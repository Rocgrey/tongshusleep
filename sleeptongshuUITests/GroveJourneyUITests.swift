import XCTest

final class GroveJourneyUITests: XCTestCase {
    func testOpeningPurposeAndCentralAssessment() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-opening", "-canopyOnboardedV061", "NO", "-ui-testing-light"]
        app.launch()
        XCTAssertTrue(app.buttons["canopyEnter"].waitForExistence(timeout: 5))
        app.buttons["canopyEnter"].tap()
        XCTAssertTrue(app.otherElements["openingPurposes"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["继续"].exists)
        XCTAssertFalse(app.staticTexts["选一份今晚的声音"].exists)
        capture(app, "opening-choices")
        app.buttons["睡眠自测"].tap()
        XCTAssertTrue(app.buttons["startPSQI"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.tabBars.buttons.element(boundBy: 2).label, "测睡眠")
        capture(app, "v060-central-selftest")
        app.tabBars.buttons["助眠工具"].tap()
        let breathing = app.buttons["groveBreathing"]
        for _ in 0..<24 where !breathing.isHittable {
            let up = !breathing.exists || breathing.frame.minY > app.frame.midY
            app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: up ? 0.70 : 0.30)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: up ? 0.49 : 0.51)))
        }
        XCTAssertTrue(breathing.isHittable)
        app.tabBars.buttons["测睡眠"].tap()
        XCTAssertTrue(app.buttons["startPSQI"].waitForExistence(timeout: 5))
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-opening", "-ui-testing-light"]
        app.launch()
        XCTAssertTrue(app.otherElements["openingPurposes"].waitForExistence(timeout: 12))
        app.buttons["改善睡眠"].tap()
        XCTAssertTrue(app.tabBars.buttons["助眠工具"].isSelected)
        XCTAssertFalse(app.navigationBars["晚安"].exists)
    }
    func testFirstLaunchGoesStraightFromStoryToChoicesBeforeLogin() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-opening", "-ui-testing-account", "-ui-testing-account-service", "-canopyOnboardedV061", "NO", "-canopyStory", "breathing", "-ui-testing-dark"]
        app.launch()
        XCTAssertTrue(app.otherElements["openingPurposes"].waitForExistence(timeout: 9))
        XCTAssertFalse(app.buttons["继续"].exists)
        for title in ["了解睡眠", "改善睡眠", "睡眠自测"] {
            XCTAssertTrue(app.buttons[title].waitForExistence(timeout: 3))
        }
        capture(app, "opening-first-install")
        app.buttons["改善睡眠"].tap()
        XCTAssertTrue(app.segmentedControls["accountMode"].waitForExistence(timeout: 5))
    }
    func testNotificationBypassesPurposeSelection() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-opening", "-canopyOnboardedV061", "NO", "-ui-testing-notification-route", "noise"]
        app.launch()
        XCTAssertTrue(app.buttons["noisePlayPause"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["openingPurposes"].exists)
    }
    func testRelocatedProductCanReturnToTools() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-light"]
        app.launch(); app.openGroveSection("掌心安睡仪")
        XCTAssertTrue(app.navigationBars["掌心安睡仪"].waitForExistence(timeout: 5))
        let back = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.isHittable); back.tap()
        XCTAssertTrue(app.buttons["groveProducts"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["助眠工具"].isSelected)
    }
    func testHomeAndCompactHealthHelp() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-health", "-ui-testing-light"]
        app.launch()
        XCTAssertTrue(app.buttons["homeAssessment"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["tonightPlan"].exists)
        capture(app, "v062-home-test-data")
        app.openGroveSection("健康")
        let factor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'factorHelp-'")).firstMatch
        for _ in 0..<16 where !factor.isHittable { app.swipeUp() }
        XCTAssertTrue(factor.isHittable)
        capture(app, "v060-compact-factors-test-data")
        factor.tap()
        XCTAssertTrue(app.buttons["关闭说明"].waitForExistence(timeout: 5))
        app.buttons["关闭说明"].tap()
        let info = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'healthInfo-'")).firstMatch
        for _ in 0..<20 where !info.isHittable { app.swipeUp() }
        XCTAssertTrue(info.isHittable)
        capture(app, "v060-health-rows-test-data")
        info.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '统计方式' AND label CONTAINS '最近记录'")).firstMatch.waitForExistence(timeout: 5))
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
