import XCTest

final class BodyAgeUITests: XCTestCase {
    func testLightChartSelectionAndSingleColumnTrainingFactors() {
        let app = launch(dark: false)
        let chart = app.staticTexts["我的近期变化"]
        reveal(chart, app: app)
        XCTAssertTrue(chart.exists)
        capture(app, "body-age-light-test-data")
        let previous = app.buttons["上一条年龄记录"]
        reveal(previous, app: app)
        let value = app.staticTexts["bodyAgeSelectedDay"]
        let before = value.label
        previous.tap()
        XCTAssertNotEqual(value.label, before)
        let running = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "跑步训练")).firstMatch
        reveal(running, app: app)
        XCTAssertTrue(running.exists)
        let cycling = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "骑行训练")).firstMatch
        reveal(cycling, app: app)
        XCTAssertTrue(cycling.exists)
        XCTAssertEqual(cycling.frame.minX, running.frame.minX, accuracy: 2)
        capture(app, "body-age-training-factors-test-data")
    }

    func testDarkLargeTypeAndMissingValuesRemainReadable() {
        let app = launch(dark: true)
        let chart = app.staticTexts["我的近期变化"]
        reveal(chart, app: app)
        XCTAssertTrue(chart.exists)
        capture(app, "body-age-dark-large-test-data")
        let domain = app.staticTexts["三个部分，一起了解自己"]
        reveal(domain, app: app)
        capture(app, "body-age-domains-dark-test-data")
        let regularity = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "睡眠规律")).firstMatch
        reveal(regularity, app: app)
        // Missing values stay blank in the row; their explanation lives beside it.
        let missing = app.staticTexts["—"].firstMatch
        XCTAssertTrue(missing.exists)
        let info = app.buttons["factorHelp-regularity"]
        reveal(info, app: app); info.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "未读取到记录")).firstMatch.waitForExistence(timeout: 5))
        capture(app, "body-age-missing-factor-test-data")
    }

    private func launch(dark: Bool) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-health", "-healthManualProfile", "NO", dark ? "-ui-testing-dark" : "-ui-testing-light"]
        if dark { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] }
        app.launch(); app.openGroveSection("健康")
        return app
    }
    private func reveal(_ item: XCUIElement, app: XCUIApplication) {
        for _ in 0..<22 where !item.isHittable {
            if item.exists && item.frame.maxY < 120 { app.swipeDown(velocity: .slow) }
            else { app.swipeUp(velocity: .slow) }
        }
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = name; image.lifetime = .keepAlways; add(image)
    }
}
