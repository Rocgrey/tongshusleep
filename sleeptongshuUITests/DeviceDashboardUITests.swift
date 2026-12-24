import XCTest

final class DeviceDashboardUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-probe", "-ui-testing-bio"]
    }
    private func reveal(_ element: XCUIElement) {
        for _ in 0..<10 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }
    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
    func testBIOShowsStepsAndVitalsWithoutHealthReadOrInventedSleep() {
        app.launch()
        XCTAssertTrue(app.buttons["sleepDashboardSource"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["sleepDashboardSource"].value as? String == "设备记录")
        let missing = app.staticTexts.matching(identifier: "sleepMissingChart").firstMatch
        app.revealSleepHomeElement(missing)
        XCTAssertTrue(missing.exists)
        XCTAssertFalse(app.staticTexts["systemSleepReadAt"].exists)
        app.revealSleepHomeElement(app.buttons["活动"])
        app.buttons["活动"].tap()
        capture("device-sleep-empty-with-real-input-boundary-synthetic")
        reveal(app.buttons["openDeviceSteps"])
        reveal(app.staticTexts["设备最近体征"])
        XCTAssertTrue(app.staticTexts["设备最近体征"].exists)
        capture("device-recent-vitals-synthetic")
        app.openGroveSection("趋势")
        app.segmentedControls["trendCategory"].buttons["步数"].tap()
        XCTAssertTrue(app.segmentedControls["stepsSource"].buttons["蓝牙设备"].isSelected)
        XCTAssertTrue(app.otherElements["stepsChart"].exists)
        capture("device-seven-day-steps-synthetic")
        app.segmentedControls["trendPeriod"].buttons["近 30 天"].tap()
        XCTAssertTrue(app.otherElements["stepsChart"].exists)
        capture("device-thirty-day-steps-synthetic")
    }
    func testDeviceSleepShowsImmediatelyAndExplicitSourceChoiceIsPreserved() {
        app.launchArguments += ["-ui-testing-device-sleep", "-ui-testing-system-sleep", "-system-sleep-empty"]
        app.launch()
        let source = app.buttons["sleepDashboardSource"]
        XCTAssertTrue(source.waitForExistence(timeout: 8))
        XCTAssertTrue(source.value as? String == "设备记录")
        reveal(app.otherElements["sleepStageTimeline"])
        XCTAssertTrue(app.otherElements["sleepStageTimeline"].exists)
        capture("device-sleep-timeline-synthetic")
        for _ in 0..<10 where !source.isHittable { app.swipeDown() }
        app.selectSleepSource("系统健康")
        app.revealSleepHomeElement(app.buttons["readHealthOverview"])
        app.buttons["readHealthOverview"].tap()
        app.revealSleepHomeElement(app.buttons["同步状态"])
        app.buttons["同步状态"].tap()
        app.revealSleepHomeElement(app.staticTexts["systemSleepReadAt"])
        XCTAssertTrue(app.staticTexts["systemSleepReadAt"].waitForExistence(timeout: 8))
        for _ in 0..<16 where !source.exists { app.swipeDown() }
        app.revealSleepHomeElement(source)
        XCTAssertTrue(source.value as? String == "系统健康")
        app.selectSleepSource("设备记录")
        XCTAssertTrue(source.value as? String == "设备记录")
        reveal(app.otherElements["sleepStageTimeline"])
        XCTAssertTrue(app.otherElements["sleepStageTimeline"].exists)
    }
}
