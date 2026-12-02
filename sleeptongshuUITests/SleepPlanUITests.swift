import XCTest

final class SleepPlanUITests: XCTestCase {
    func testFirstCheckInIsOncePerDayRestoresAndAppearsInAssets() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let args = ["-ui-testing", "-ui-testing-reset-theme", "-ui-testing-light", "-ui-testing-journey-store", UUID().uuidString]
        app.launchArguments = args; app.launch()
        app.tabBars.buttons["助眠工具"].tap()
        XCTAssertTrue(app.buttons["groveProducts"].isHittable)
        capture(app, "tools-product-plan")
        let entry = app.buttons["sleepPlanEntry"]; reveal(app, entry); entry.tap()
        let check = app.buttons["dailyCheckIn"]
        reveal(app, check); XCTAssertTrue(check.isEnabled); check.tap()
        XCTAssertTrue(app.staticTexts["checkInNotice"].waitForExistence(timeout: 5))
        XCTAssertFalse(check.isEnabled)
        XCTAssertEqual(app.staticTexts["planStreak"].label, "连续 1 天")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "claimSleepPlan").firstMatch.exists)
        capture(app, "first-check-in-test-data")
        app.terminate(); app.launchArguments = args; app.launch()
        app.tabBars.buttons["助眠工具"].tap()
        reveal(app, entry); entry.tap()
        reveal(app, check); XCTAssertFalse(check.isEnabled)
        XCTAssertEqual(app.staticTexts["planStreak"].label, "连续 1 天")
        app.tabBars.buttons["用户中心"].tap()
        XCTAssertFalse(app.buttons["groveProducts"].exists)
        let assets = app.buttons["sleepAssetsEntry"]; reveal(app, assets); assets.tap()
        XCTAssertEqual(app.staticTexts["sleepStars"].label, "10")
        capture(app, "assets-first-day-test-data")
    }
    func testTwentyFirstDayUnlocksCustomerContactAndPersistsCompletion() {
        continueAfterFailure = false
        let app = XCUIApplication(), token = UUID().uuidString
        app.launchArguments = ["-ui-testing", "-ui-testing-reset-theme", "-ui-testing-dark", "-ui-testing-journey-20", "-ui-testing-journey-store", token]
        app.launch(); app.tabBars.buttons["助眠工具"].tap()
        let entry = app.buttons["sleepPlanEntry"]; reveal(app, entry); entry.tap()
        XCTAssertEqual(app.staticTexts["planStreak"].label, "连续 20 天")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "claimSleepPlan").firstMatch.exists)
        let check = app.buttons["dailyCheckIn"]; reveal(app, check); check.tap()
        let claim = app.descendants(matching: .any).matching(identifier: "claimSleepPlan").firstMatch
        reveal(app, claim); XCTAssertTrue(claim.isHittable)
        XCTAssertTrue(app.buttons["shareSleepPlan"].exists)
        capture(app, "completed-contact-test-data")
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-dark", "-ui-testing-journey-store", token]
        app.launch(); app.tabBars.buttons["用户中心"].tap()
        let assets = app.buttons["sleepAssetsEntry"]; reveal(app, assets); assets.tap()
        XCTAssertEqual(app.staticTexts["sleepStars"].label, "210")
        capture(app, "assets-completed-test-data")
        reveal(app, claim); XCTAssertTrue(claim.isHittable)
    }
    func testLargeTypePlanAndPreservedToolsAndProductReturn() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-reset-theme", "-ui-testing-dark", "-ui-testing-journey-21", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch(); app.tabBars.buttons["助眠工具"].tap()
        let product = app.buttons["groveProducts"]; reveal(app, product); product.tap()
        XCTAssertTrue(app.navigationBars["掌心安睡仪"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        let plan = app.buttons["sleepPlanEntry"]; reveal(app, plan); plan.tap()
        capture(app, "large-type-completed-plan-test-data")
        let claim = app.descendants(matching: .any).matching(identifier: "claimSleepPlan").firstMatch; reveal(app, claim)
        XCTAssertTrue(claim.isHittable)
        capture(app, "large-type-contact-test-data")
        app.navigationBars.buttons.firstMatch.tap()
        for identifier in ["groveBreathing", "groveNoise", "soundNeed-beforeBed", "soundNeed-nightWaking", "soundNeed-earlyWaking", "soundNeed-lightSleep"] {
            let element = app.buttons[identifier]; reveal(app, element); XCTAssertTrue(element.isHittable)
        }
    }
    private func reveal(_ app: XCUIApplication, _ element: XCUIElement) {
        for _ in 0..<40 {
            if element.exists && element.isHittable { return }
            let up = !element.exists || element.frame.minY > app.frame.midY
            app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: up ? 0.70 : 0.30)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: up ? 0.49 : 0.51)))
        }
        XCTAssertTrue(element.exists && element.isHittable, app.debugDescription)
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = "v063-" + name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
