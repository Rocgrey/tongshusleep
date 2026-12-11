import XCTest

final class BIAUITests: XCTestCase {
    private func open(report: Bool = false, light: Bool = false, large: Bool = false, fixedReferenceGroup: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-bio-connected", "-ui-testing-reset-theme", "-ui-testing-reduce-motion"]
        if fixedReferenceGroup { app.launchArguments += ["-biaReferenceSex", "male"] }
        if report { app.launchArguments += ["-ui-testing-bia-report"] }
        if light { app.launchArguments += ["-ui-testing-light"] }
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["用户中心"].waitForExistence(timeout: 8))
        app.tabBars.buttons["用户中心"].tap()
        app.revealElement(app.buttons["biaEntry"])
        app.buttons["biaEntry"].tap()
        completeProfile(app)
        return app
    }
    private func completeProfile(_ app: XCUIApplication) {
        XCTAssertTrue(app.textFields["biaProfileHeight"].waitForExistence(timeout: 5))
        // Form lazily creates rows; the save row is not present above the fold at XXXL.
        if app.buttons["biaProfileContinue"].exists { XCTAssertFalse(app.buttons["biaProfileContinue"].isEnabled) }
        for (id, value) in [("biaProfileHeight", "170"), ("biaProfileWeight", "65")] {
            let field = app.textFields[id]; app.revealElement(field); field.tap(); field.typeText(value)
            app.toolbars.buttons["完成"].tap()
        }
        app.revealElement(app.buttons["biaProfileSex"])
        app.buttons["biaProfileSex"].tap()
        app.buttons["男"].tap()
        app.revealElement(app.textFields["biaProfileAge"])
        app.textFields["biaProfileAge"].tap(); app.textFields["biaProfileAge"].typeText("35")
        app.toolbars.buttons["完成"].tap()
        shot(app, "v0611-bia-profile-synthetic-input")
        let save = app.buttons["biaProfileContinue"]; app.revealElement(save); save.tap()
    }
    func testMonitoringDoesNotDuplicateBIAEntry() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-bio-connected", "-ui-testing-reduce-motion", "-ui-testing-reset-theme"]
        app.launch()
        app.openGroveSection("监测与设备")
        app.segmentedControls["monitorMode"].buttons["设备检测"].tap()
        XCTAssertFalse(app.buttons["biaEntry"].exists)
        shot(app, "monitoring-without-duplicate-bia-entry")
    }
    func testCenterShowsBIAOnlyForConnectedBIO7349() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let base = ["-ui-testing", "-ui-testing-reduce-motion", "-ui-testing-reset-theme", "-ui-testing-bia-report"]
        for connection in [nil, "-ui-testing-other-connected", "-ui-testing-bio-connected"] as [String?] {
            app.launchArguments = base + (connection.map { [$0] } ?? [])
            app.launch()
            XCTAssertTrue(app.tabBars.buttons["用户中心"].waitForExistence(timeout: 8))
            app.tabBars.buttons["用户中心"].tap()
            app.revealElement(app.buttons["enhancedSettings"])
            XCTAssertEqual(app.buttons.matching(identifier: "biaEntry").count, connection == "-ui-testing-bio-connected" ? 1 : 0)
            shot(app, connection == "-ui-testing-bio-connected" ? "center-bia-connected-test-state" : connection == nil ? "center-bia-disconnected-test-state" : "center-bia-other-device-test-state")
            app.terminate()
        }
    }
    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name
        attachment.lifetime = .keepAlways; add(attachment)
    }
    func testEmptyGuideDoesNotInventAReportOrEnableDisconnectedMeasurement() {
        let app = open()
        XCTAssertTrue(app.images["biaMeasurementGuide"].waitForExistence(timeout: 5))
        app.revealElement(app.buttons["startBIA"])
        XCTAssertTrue(app.buttons["startBIA"].isEnabled)
        XCTAssertEqual(app.buttons.matching(identifier: "startBIA").count, 1)
        XCTAssertTrue(app.buttons["startBIA"].isHittable)
        XCTAssertFalse(app.otherElements["biaReportOverview"].exists)
        shot(app, "bia-bottom-measurement-guide")
        app.buttons["startBIA"].tap()
        XCTAssertTrue(app.navigationBars["测量前准备"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.images["biaMeasurementGuide"].exists)
        XCTAssertFalse(app.buttons["confirmStartBIA"].isEnabled)
        shot(app, "v069-bia-measurement-confirmation")
        app.buttons["取消"].tap()
        XCTAssertFalse(app.otherElements["biaReportOverview"].exists)
    }
    func testSyntheticReportShowsUnitsHistoryAndMetricHelp() {
        let app = open(report: true)
        XCTAssertTrue(app.staticTexts["界面测试示例 · 非真实测量"].waitForExistence(timeout: 5))
        shot(app, "bia-report-synthetic-dark")
        let history = app.buttons["biaHistory-2"]
        revealReportElement(app, history)
        XCTAssertTrue(app.buttons["startBIA"].isHittable)
        shot(app, "bia-history-list")
        history.tap()
        XCTAssertEqual(history.value as? String, "当前报告")
        XCTAssertEqual(app.buttons["biaHistoryPicker"].value as? String, "序号 2")
        let muscle = app.buttons["biaMetricHelp-muscleMassKg"]
        revealReportElement(app, muscle); muscle.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "协议返回 kg")).firstMatch.waitForExistence(timeout: 3))
        shot(app, "bia-metric-explanation-synthetic")
        app.buttons["完成"].tap()
        XCTAssertFalse(app.buttons["biaTrend-muscleMassKg"].exists)
        shot(app, "bia-metric-no-line-chart-synthetic")
        let picker = app.buttons["biaHistoryPicker"]
        revealReportElement(app, picker); picker.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "序号 0")).firstMatch.waitForExistence(timeout: 3))
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "序号 0")).firstMatch.tap()
        XCTAssertTrue(picker.exists)
    }
    func testLightAndAccessibilityTextKeepControlsReachable() {
        let app = open(report: true, light: true, large: true)
        app.revealElement(app.buttons["startBIA"])
        XCTAssertTrue(app.buttons["startBIA"].isEnabled)
        shot(app, "bia-synthetic-light-accessibility")
        let help = app.buttons["biaMetricHelp-bodyFatPercentage"]
        revealReportElement(app, help); help.tap()
        XCTAssertTrue(app.navigationBars["体脂肪率"].waitForExistence(timeout: 3))
        shot(app, "bia-light-accessibility-help")
        app.buttons["完成"].tap()
    }
    func testReferenceBarsShowOutOfRangeAndKeepGoingWithoutMixingUnits() {
        let app = open(report: true)
        let fat = app.descendants(matching: .any).matching(identifier: "biaRange-bodyFatPercentage").firstMatch
        revealReportElement(app, fat)
        XCTAssertTrue(fat.label.contains("科普参考"))
        let fatConclusion = app.buttons["biaConclusion-bodyFatPercentage-help"]
        revealReportElement(app, fatConclusion)
        XCTAssertTrue(fatConclusion.label.contains("偏高"))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "科普参考，非诊断")).firstMatch.exists)
        revealReportElement(app, app.staticTexts["biaTitle-bodyFatPercentage"])
        shot(app, "bia-featured-metric")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "biaRange-muscleMassKg").firstMatch.exists)
        let water = app.descendants(matching: .any).matching(identifier: "biaRange-bodyWaterPercentage").firstMatch
        revealReportElement(app, water)
        let advice = app.buttons["biaAdvice-bodyWaterPercentage-help"]
        revealReportElement(app, advice)
        XCTAssertTrue(app.buttons["biaConclusion-bodyWaterPercentage-help"].label.contains("请继续保持"))
        XCTAssertTrue(advice.label.contains("请继续保持"))
        revealReportElement(app, app.staticTexts["biaTitle-bodyWaterPercentage"])
        shot(app, "bia-reference-bar")
        let help = app.buttons["biaMetricHelp-bodyWaterPercentage"]
        revealReportElement(app, help); help.tap()
        XCTAssertTrue(app.staticTexts["结论：请继续保持"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["建议：请继续保持"].exists)
    }
    func testFocusDisclosureAndAllModeKeepEveryMetricAndMissingValues() {
        let app = open(report: true, light: true)
        let others = app.buttons["biaOtherMetrics"]
        scrollForward(app, to: others)
        XCTAssertFalse(app.staticTexts["biaTitle-boneMassKg"].exists)
        others.tap()
        let bone = app.staticTexts["biaTitle-boneMassKg"]
        scrollForward(app, to: bone)
        XCTAssertTrue(bone.exists)
        shot(app, "bia-expanded-secondary-metrics")
        let scope = app.segmentedControls["biaMetricScope"]
        revealReportElement(app, scope)
        scope.buttons["全部 22 项"].tap()
        XCTAssertTrue(scope.buttons["全部 22 项"].isSelected)
        let missing = app.staticTexts["biaValue-idealWeightKg"]
        scrollForward(app, to: missing)
        XCTAssertEqual(missing.label, "—")
        shot(app, "bia-all-metrics-missing-kept-empty")
        let last = app.staticTexts["biaTitle-proteinFactor"]
        scrollForward(app, to: last)
        XCTAssertTrue(last.exists)
        XCTAssertTrue(app.buttons["startBIA"].isHittable)
    }
    func testReferenceGroupChangesRangeWithoutChangingDeviceValue() {
        let app = open(report: true, light: true, fixedReferenceGroup: false)
        let group = app.buttons["biaReferenceGroup"]
        revealReportElement(app, group); group.tap()
        app.buttons["biaReferenceFemale"].tap()
        let range = app.descendants(matching: .any).matching(identifier: "biaRange-bodyFatPercentage").firstMatch
        revealReportElement(app, range)
        XCTAssertTrue(range.label.contains("20、28"))
        XCTAssertTrue(app.buttons["biaConclusion-bodyFatPercentage-help"].label.contains("请继续保持"))
        shot(app, "v0610-bia-female-parameter-reference-test-data")
        revealReportElement(app, group); group.tap()
        app.buttons["biaReferenceMale"].tap()
        revealReportElement(app, range)
        XCTAssertTrue(range.label.contains("10、20"))
        XCTAssertTrue(app.buttons["biaConclusion-bodyFatPercentage-help"].label.contains("腹部、内脏脂肪"))
    }
    func testProfileCanBeEditedAndLongNumberedAdviceCanBeExpanded() {
        continueAfterFailure = false
        let app = open(report: true)
        let profile = app.buttons["biaEditProfile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5)); profile.tap()
        XCTAssertEqual(app.textFields["biaProfileHeight"].value as? String, "170.0")
        XCTAssertEqual(app.textFields["biaProfileWeight"].value as? String, "65.0")
        app.buttons["取消"].tap()
        let expand = app.buttons["biaAdvice-bodyFatPercentage-expand"]
        revealReportElement(app, expand); expand.tap()
        XCTAssertEqual(expand.label, "收起")
        let text = app.staticTexts["biaAdvice-bodyFatPercentage"]
        XCTAssertTrue(text.label.contains("4. 规律排便"))
        shot(app, "v0611-bia-expanded-original-advice")
    }
    func testHistorySelectionUpdatesReportAndQuickMenuStillWorks() {
        let app = open(report: true)
        let row = app.buttons["biaHistory-1"]
        scrollForward(app, to: row)
        row.tap()
        XCTAssertEqual(row.value as? String, "当前报告")
        XCTAssertEqual(app.buttons["biaHistoryPicker"].value as? String, "序号 1")
        let value = app.staticTexts["biaValue-bodyFatPercentage"]
        scrollForward(app, to: value)
        XCTAssertEqual(value.label, "22.2")
        let picker = app.buttons["biaHistoryPicker"]
        revealReportElement(app, picker); picker.tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "序号 0")).firstMatch.tap()
        scrollForward(app, to: value)
        XCTAssertEqual(value.label, "22")
    }
    private func scrollForward(_ app: XCUIApplication, to element: XCUIElement) {
        revealReportElement(app, element)
    }
    private func revealReportElement(_ app: XCUIApplication, _ element: XCUIElement) {
        // isHittable can be true for a row whose center is still behind the fixed dock.
        for _ in 0..<100 {
            let top = app.navigationBars.firstMatch.frame.maxY + 8
            let bottom = app.otherElements["biaMeasurementDock"].frame.minY - 8
            if element.exists && element.isHittable && element.frame.minY >= top && element.frame.maxY <= bottom { return }
            let forward = !element.exists || element.frame.maxY > bottom
            app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: forward ? 0.65 : 0.32))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: forward ? 0.45 : 0.52)))
        }
        XCTAssertTrue(element.exists && element.isHittable)
        XCTAssertLessThanOrEqual(element.frame.maxY, app.otherElements["biaMeasurementDock"].frame.minY - 8)
    }
}
