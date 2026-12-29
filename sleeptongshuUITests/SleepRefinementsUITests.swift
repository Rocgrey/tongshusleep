import XCTest

final class SleepRefinementsUITests: XCTestCase {
    private func launch(dark: Bool = false, large: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-empty-sleep", "-ui-testing-reset-theme", "-ui-testing-reduce-motion", dark ? "-ui-testing-dark" : "-ui-testing-light"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] }
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["助眠工具"].waitForExistence(timeout: 8))
        return app
    }

    func testToolsOrderCompactCardsAndConfigurableGoodnightReminder() {
        let app = launch()
        app.tabBars.buttons["助眠工具"].tap()
        let breathing = app.buttons["groveBreathing"], product = app.buttons["groveProducts"], tonight = app.buttons["openTonightCard"]
        XCTAssertTrue(tonight.waitForExistence(timeout: 5))
        XCTAssertLessThan(breathing.frame.minY, product.frame.minY)
        XCTAssertLessThan(product.frame.minY, tonight.frame.minY)
        XCTAssertEqual(breathing.frame.height, tonight.frame.height, accuracy: 3)
        shot(app, "tools-light")
        tonight.tap()
        XCTAssertTrue(app.navigationBars["今晚晚安卡"].waitForExistence(timeout: 5))
        let music = app.buttons["goodnightMusic"], habits = app.buttons["goodnightHabits"], snooze = app.buttons["goodnightSnooze"]
        app.revealElement(snooze)
        XCTAssertEqual(music.frame.height, habits.frame.height, accuracy: 1)
        XCTAssertEqual(habits.frame.height, snooze.frame.height, accuracy: 1)
        let duration = app.buttons["goodnightReminderDuration"]
        duration.tap()
        app.buttons["15 分钟"].tap()
        XCTAssertTrue(snooze.label.contains("15分钟后提醒我"))
        shot(app, "goodnight-light-15-minutes")
    }

    func testSeriesHeadingsAndOriginalLessonsRemainAvailable() {
        let app = launch()
        app.tabBars.buttons["睡眠学堂"].tap()
        for (id, title) in [("insomnia-course", "失眠诊疗指南学习"), ("cbti", "改善睡眠方法"), ("sleep-harm", "失眠的危害")] {
            let item = app.buttons["classroomItem-" + id]
            app.revealElement(item)
            XCTAssertTrue(item.label.contains(title))
        }
        app.expandClassroomSeries("insomnia-course")
        app.revealElement(app.buttons["classroomLesson-course-l1"])
        XCTAssertTrue(app.buttons["classroomLesson-course-l1"].isHittable)
        shot(app, "classroom-series-and-lessons")
    }

    func testDarkLargeTypeGoodnightControlsRemainReachable() {
        let app = launch(dark: true, large: true)
        app.tabBars.buttons["助眠工具"].tap()
        app.revealElement(app.buttons["openTonightCard"])
        shot(app, "tools-dark-large-type")
        app.buttons["openTonightCard"].tap()
        for key in ["goodnightMusic", "goodnightHabits", "goodnightSnooze"] {
            app.revealElement(app.buttons[key])
            XCTAssertTrue(app.buttons[key].isHittable)
        }
        shot(app, "goodnight-dark-large-type")
    }

    func testDisconnectedCenterDoesNotPresentCachedBatteryAsCurrent() {
        let app = launch()
        app.tabBars.buttons["用户中心"].tap()
        XCTAssertTrue(app.staticTexts["未连接手环"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["deviceBatteryValue"].exists)
        XCTAssertFalse(app.staticTexts["照顾好每一个自己"].exists)
        shot(app, "center-disconnected")
    }

    func testEachNightMetricOpensItsOwnChartWithoutHeartRatePicker() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-device-sleep", "-ui-testing-dense-bio", "-ui-testing-dark", "-ui-testing-reset-theme", "-ui-testing-reduce-motion"]
        app.launch()
        app.revealSleepHomeElement(app.buttons["sleepMoreVitals"])
        app.buttons["sleepMoreVitals"].tap()
        for kind in ["heart", "oxygen", "respiration", "systolic", "diastolic", "hrv", "stress", "temperature"] {
            let tile = app.buttons["nightMetric-" + kind]
            app.revealSleepHomeElement(tile)
            XCTAssertTrue(tile.isHittable)
        }
        shot(app, "night-metric-grid-test-data")
        for (kind, title) in [("temperature", "体温"), ("oxygen", "血氧"), ("respiration", "呼吸率")] {
            let tile = app.buttons["nightMetric-" + kind]
            app.revealElement(tile)
            tile.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 3))
            XCTAssertTrue(app.otherElements["nightMetricDetailChart"].exists)
            XCTAssertFalse(app.buttons["bioNightMetric"].exists)
            shot(app, "night-metric-" + kind + "-test-data")
            app.buttons["关闭"].tap()
        }
    }

    func testEmptyKB09DoesNotDisplaySavedHK90OrInstantMeasurement() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-empty-sleep", "-ui-testing-device-sleep", "-ui-testing-hk90",
                               "-ui-testing-kb09-connected", "-ui-testing-reset-theme", "-ui-testing-reduce-motion"]
        app.launch()
        XCTAssertTrue(app.staticTexts["kb09SleepSource"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["sleepInterpretation"].exists)
        XCTAssertFalse(app.buttons["exampleConnectDevice"].exists)
        shot(app, "kb09-empty-with-other-history")
        app.selectSleepSource("全部记录")
        XCTAssertTrue(app.buttons["sleepInterpretation"].waitForExistence(timeout: 5))
        app.tabBars.buttons["用户中心"].tap()
        app.revealElement(app.buttons["groveMonitoring"])
        app.buttons["groveMonitoring"].tap()
        app.buttons["monitorModeDevice"].tap()
        XCTAssertTrue(app.buttons["syncKB09"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["locateHK90"].exists)
        XCTAssertFalse(app.buttons["measureHK90"].exists)
        XCTAssertFalse(app.buttons["measureKB09"].exists)
        XCTAssertTrue(app.buttons["wearableVitals"].label.contains("0 条"))
        shot(app, "kb09-sync-only")
        app.buttons["wearableVitals"].tap()
        XCTAssertTrue(app.staticTexts["这几天没有记录"].waitForExistence(timeout: 5))
    }

    func testHK90DeviceShowsBatteryFindAndHistory() {
        checkHKBand("HK90")
    }

    func testHK50DeviceShowsBatteryFindAndHistory() {
        checkHKBand("HK50")
    }

    private func checkHKBand(_ model: String) {
        let prefix = model.lowercased()
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-empty-sleep", "-ui-testing-device-sleep", "-ui-testing-hk90",
                               "-ui-testing-hk90-optional-vitals", "-ui-testing-\(prefix)-connected", "-ui-testing-reduce-motion",
                               "-ui-testing-reset-theme", "-ui-testing-light"]
        app.launch()
        app.revealSleepHomeElement(app.buttons["openDeviceSteps"])
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "呼吸率")).firstMatch.exists)
        shot(app, "\(prefix)-sleep-signals")
        for (kind, title, reading, unit) in [("heart", "心率", "63", "次/分"), ("oxygen", "血氧", "98", "%")] {
            let button = app.buttons["\(prefix)Open-\(kind)"]
            app.revealSleepHomeElement(button)
            XCTAssertTrue(button.label.contains(reading))
            button.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts[unit].exists)
            XCTAssertTrue(app.staticTexts["平均值"].exists)
            shot(app, "\(prefix)-\(kind)-day")
            app.segmentedControls.buttons["周"].tap()
            XCTAssertTrue(app.staticTexts["最小值"].exists)
            app.segmentedControls.buttons["月"].tap()
            XCTAssertTrue(app.staticTexts["最大值"].exists)
            app.navigationBars[title].buttons.firstMatch.tap()
        }
        let stress = app.buttons["\(prefix)Open-stress"]
        app.revealSleepHomeElement(stress)
        XCTAssertTrue(stress.label.contains("当日1次"))
        stress.tap()
        XCTAssertTrue(app.navigationBars["压力"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["最小值"].exists)
        shot(app, "\(prefix)-stress-day")
        app.segmentedControls.buttons["周"].tap()
        XCTAssertTrue(app.staticTexts["最大值"].exists)
        app.navigationBars["压力"].buttons.firstMatch.tap()
        let hrv = app.buttons["\(prefix)Open-hrv"]
        app.revealSleepHomeElement(hrv)
        hrv.tap()
        XCTAssertTrue(app.navigationBars["HRV"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons["月"].tap()
        XCTAssertTrue(app.staticTexts["毫秒"].exists)
        shot(app, "\(prefix)-hrv-month")
        app.navigationBars["HRV"].buttons.firstMatch.tap()
        app.tabBars.buttons["用户中心"].tap()
        XCTAssertEqual(app.staticTexts["deviceBatteryValue"].label, "72%")
        app.revealElement(app.buttons["groveMonitoring"])
        app.buttons["groveMonitoring"].tap()
        app.buttons["monitorModeDevice"].tap()
        XCTAssertTrue(app.buttons["locate\(model)"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["measure\(model)"].isEnabled)
        XCTAssertTrue(app.buttons["sync\(model)"].isEnabled)
        XCTAssertEqual(app.staticTexts["deviceBatteryValue"].label, "72%")
        XCTAssertFalse(app.buttons["\(prefix)Open-heart"].exists)
        XCTAssertFalse(app.buttons["\(prefix)Open-oxygen"].exists)
        XCTAssertFalse(app.buttons["wearableVitals"].exists)
        shot(app, "\(prefix)-controls")
    }

    func testHK90StepsWithoutSleep() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-empty-sleep", "-ui-testing-hk90-connected", "-ui-testing-reduce-motion"]
        app.launch()
        XCTAssertTrue(app.staticTexts["hk90SleepSource"].waitForExistence(timeout: 8))
        app.revealSleepHomeElement(app.buttons["openDeviceSteps"])
        XCTAssertTrue(app.buttons["hk90VitalHistory"].exists)
        XCTAssertFalse(app.buttons["hk90Open-stress"].exists)
        XCTAssertFalse(app.buttons["hk90Open-hrv"].exists)
        XCTAssertFalse(app.buttons["hk90Open-heart"].exists)
        XCTAssertFalse(app.buttons["hk90Open-oxygen"].exists)
        app.buttons["openDeviceSteps"].tap()
        XCTAssertTrue(app.navigationBars["设备步数"].waitForExistence(timeout: 5))
    }

    func testHK90OptionalMetricsOnlyAppearWithNightSamples() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-empty-sleep", "-ui-testing-device-sleep",
                               "-ui-testing-hk90", "-ui-testing-reset-theme", "-ui-testing-reduce-motion"]
        let oxygenSummary = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "平均血氧")).firstMatch
        let more = app.buttons["sleepMoreVitals"]
        app.launch()
        app.revealSleepHomeElement(more)
        XCTAssertFalse(oxygenSummary.exists)
        more.tap()
        app.revealSleepHomeElement(app.buttons["nightMetric-heart"])
        for title in ["血氧", "压力", "体温"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title + "，无记录")).firstMatch.exists)
        }
        for kind in ["oxygen", "stress", "temperature"] {
            XCTAssertFalse(app.buttons["nightMetric-" + kind].exists)
        }
        app.terminate()
        app.launchArguments += ["-ui-testing-hk90-optional-vitals"]
        app.launch()
        app.revealSleepHomeElement(more)
        XCTAssertTrue(oxygenSummary.exists)
        for title in ["平均心率", "平均血氧"] {
            let summary = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
            app.revealSleepHomeElement(summary)
            summary.tap()
            XCTAssertTrue(app.navigationBars[String(title.dropFirst(2))].waitForExistence(timeout: 5))
            app.buttons["关闭"].tap()
        }
        app.revealSleepHomeElement(more)
        more.tap()
        for kind in ["oxygen", "stress", "temperature"] {
            app.revealSleepHomeElement(app.buttons["nightMetric-" + kind])
        }
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "v069-" + name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
