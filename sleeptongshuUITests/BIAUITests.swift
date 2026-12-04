import XCTest

final class BIAUITests: XCTestCase {
    private func open(report: Bool = false, light: Bool = false, large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-reset-theme", "-ui-testing-reduce-motion"]
        if report { app.launchArguments += ["-ui-testing-bia-report"] }
        if light { app.launchArguments += ["-ui-testing-light"] }
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["用户中心"].waitForExistence(timeout: 8))
        app.tabBars.buttons["用户中心"].tap()
        app.revealElement(app.buttons["biaEntry"])
        app.buttons["biaEntry"].tap()
        return app
    }
    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name
        attachment.lifetime = .keepAlways; add(attachment)
    }
    func testEmptyGuideDoesNotInventAReportOrEnableDisconnectedMeasurement() {
        let app = open()
        XCTAssertTrue(app.images["biaMeasurementGuide"].waitForExistence(timeout: 5))
        app.revealElement(app.buttons["startBIA"])
        XCTAssertFalse(app.buttons["startBIA"].isEnabled)
        XCTAssertFalse(app.otherElements["biaReportOverview"].exists)
        shot(app, "bia-empty-guide-no-device")
    }
    func testSyntheticReportShowsUnitsHistoryAndMetricHelp() {
        let app = open(report: true)
        XCTAssertTrue(app.staticTexts["界面测试示例 · 非真实测量"].waitForExistence(timeout: 5))
        shot(app, "bia-report-synthetic-dark")
        let muscle = app.buttons["肌肉量结论与建议"]
        app.revealElement(muscle); muscle.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "单位是 kg，不是百分比")).firstMatch.waitForExistence(timeout: 3))
        shot(app, "bia-metric-explanation-synthetic")
        app.buttons["完成"].tap()
        shot(app, "bia-metric-trends-synthetic")
        let picker = app.buttons["biaHistoryPicker"]
        app.revealElement(picker); picker.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "序号 0")).firstMatch.waitForExistence(timeout: 3))
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "序号 0")).firstMatch.tap()
        XCTAssertTrue(picker.exists)
    }
    func testLightAndAccessibilityTextKeepControlsReachable() {
        let app = open(report: true, light: true, large: true)
        app.revealElement(app.buttons["startBIA"])
        XCTAssertFalse(app.buttons["startBIA"].isEnabled)
        shot(app, "bia-synthetic-light-accessibility")
        let help = app.buttons["体脂肪率结论与建议"]
        app.revealElement(help); help.tap()
        XCTAssertTrue(app.navigationBars["体脂肪率"].waitForExistence(timeout: 3))
        app.buttons["完成"].tap()
    }
    func testReferenceBarsShowOutOfRangeAndKeepGoingWithoutMixingUnits() {
        let app = open(report: true)
        let fat = app.descendants(matching: .any).matching(identifier: "biaRange-bodyFatPercentage").firstMatch
        app.revealElement(fat)
        XCTAssertTrue(fat.label.contains("厂商截图参考"))
        XCTAssertEqual(app.staticTexts["biaConclusion-bodyFatPercentage"].label, "参考偏高")
        shot(app, "bia-vendor-reference-fat-synthetic")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "biaRange-muscleMassKg").firstMatch.exists)
        let water = app.descendants(matching: .any).matching(identifier: "biaRange-bodyWaterPercentage").firstMatch
        app.revealElement(water)
        app.revealElement(app.staticTexts["biaAdvice-bodyWaterPercentage"])
        XCTAssertEqual(app.staticTexts["biaConclusion-bodyWaterPercentage"].label, "请继续保持")
        XCTAssertEqual(app.staticTexts["biaAdvice-bodyWaterPercentage"].label, "请继续保持")
        shot(app, "bia-vendor-reference-water-synthetic")
        let help = app.buttons["身体水分率结论与建议"]
        app.revealElement(help); help.tap()
        XCTAssertTrue(app.staticTexts["结论：请继续保持"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["建议：请继续保持"].exists)
    }
}
