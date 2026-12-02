import XCTest

final class GroveJourneyUITests: XCTestCase {
    func testOpeningPurposeAndCentralAssessment() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-opening", "-canopyOnboardedV061", "NO", "-ui-testing-light"]
        app.launch()
        XCTAssertTrue(app.buttons["canopyEnter"].waitForExistence(timeout: 5))
        app.buttons["canopyEnter"].tap()
        app.buttons["canopyOnboardNext"].tap()
        app.buttons["canopyOnboardNext"].tap()
        XCTAssertTrue(app.otherElements["openingPurposes"].waitForExistence(timeout: 5))
        capture(app, "v060-opening")
        app.buttons["睡眠正困扰着我"].tap()
        XCTAssertTrue(app.buttons["startPSQI"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.tabBars.buttons.element(boundBy: 2).label, "测睡眠")
        capture(app, "v060-central-selftest")
        app.tabBars.buttons["助眠"].tap()
        XCTAssertTrue(app.buttons["homeAssessment"].waitForExistence(timeout: 5))
        app.buttons["homeAssessment"].tap()
        XCTAssertTrue(app.buttons["startPSQI"].waitForExistence(timeout: 5))
        app.tabBars.buttons["睡眠"].tap()
        app.buttons["homeAssessment"].tap()
        XCTAssertTrue(app.buttons["startPSQI"].waitForExistence(timeout: 5))
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-opening", "-ui-testing-light"]
        app.launch()
        XCTAssertTrue(app.buttons["tonightCheckIn"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.otherElements["openingPurposes"].exists)
    }
    func testNotificationBypassesPurposeSelection() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-opening", "-canopyOnboardedV061", "NO", "-ui-testing-notification-route", "noise"]
        app.launch()
        XCTAssertTrue(app.buttons["noisePlayPause"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["openingPurposes"].exists)
    }
    func testRelocatedProductCanReturnToCenter() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-light"]
        app.launch(); app.openGroveSection("掌心安睡仪")
        XCTAssertTrue(app.navigationBars["掌心安睡仪"].waitForExistence(timeout: 5))
        let back = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.isHittable); back.tap()
        XCTAssertTrue(app.buttons["enhancedSettings"].waitForExistence(timeout: 5))
    }
    func testHomeAndCompactHealthHelp() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-health", "-ui-testing-light"]
        app.launch()
        XCTAssertTrue(app.otherElements["tonightPlan"].waitForExistence(timeout: 10))
        capture(app, "v060-tonight-plan-test-data")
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
