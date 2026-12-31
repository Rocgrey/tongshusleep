import XCTest

final class GoodEveningUITests: XCTestCase {
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-empty-sleep", "-ui-testing-reset-theme", "-ui-testing-reduce-motion"] + extra
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["助眠工具"].waitForExistence(timeout: 10))
        return app
    }
    func testMissingAndActualRecordRatingsAreDistinguished() {
        let app = launch(["-ui-testing-light"])
        XCTAssertTrue(app.staticTexts["晚上好"].exists)
        XCTAssertTrue(app.staticTexts.matching(identifier: "sleepMissingChart").firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["sleepNightRatingValue"].exists)
        shot(app, "sleep-missing-record")
        app.terminate()
        _ = launch(["-ui-testing-device-sleep", "-ui-testing-dark"])
        XCTAssertTrue(app.staticTexts["个人记录参考 · 非诊断"].waitForExistence(timeout: 5))
        shot(app, "sleep-device-fixture-not-real")
    }
    func testTopReminderCanBeChangedAndCancelledAndBandLinkWorks() {
        let app = launch(["-ui-testing-light"])
        app.tabBars.buttons["助眠工具"].tap()
        app.revealElement(app.buttons["openTonightCard"])
        app.buttons["openTonightCard"].tap()
        let snooze = app.buttons["goodnightSnooze"]
        XCTAssertTrue(snooze.waitForExistence(timeout: 5))
        XCTAssertTrue(snooze.isHittable)
        app.buttons["goodnightReminderDuration"].tap()
        app.buttons["15 分钟"].tap()
        XCTAssertTrue(snooze.label.contains("15分钟后提醒我"))
        app.buttons["goodnightCancelReminder"].tap()
        XCTAssertEqual(app.staticTexts["goodnightReminderNotice"].label, "已取消本次提醒")
        shot(app, "goodnight-cancelled-test")
        app.revealElement(app.buttons["goodnightConnectBand"])
        app.buttons["goodnightConnectBand"].tap()
        let monitor = app.navigationBars["设备监测"]
        XCTAssertTrue(monitor.waitForExistence(timeout: 5))
        monitor.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["今晚晚安卡"].waitForExistence(timeout: 5))
    }
    func testHeadphoneEntryOpensSystemRouteAndPairingGuide() {
        let app = launch(["-ui-testing-dark", "-ui-testing-l6-input"])
        app.tabBars.buttons["用户中心"].tap()
        app.revealElement(app.buttons["groveMonitoring"])
        app.buttons["groveMonitoring"].tap()
        let entry = app.buttons["headphoneConnectionEntry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()
        XCTAssertTrue(app.staticTexts["L6 已找到"].waitForExistence(timeout: 5))
        app.buttons["暂不连接"].tap()
        XCTAssertTrue(app.staticTexts["L6 蓝牙耳机"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["forgetL6"].exists)
        XCTAssertTrue(app.staticTexts["systemConnectedL6"].label.contains("未选为输出"))
        XCTAssertEqual(app.staticTexts["headphoneCurrentOutput"].label, "iPhone")
        XCTAssertFalse(app.buttons["headphoneRescan"].exists)
        XCTAssertFalse(app.staticTexts["附近蓝牙设备"].exists)
        XCTAssertFalse(app.staticTexts["headphoneScanStatus"].exists)
        shot(app, "headphone-simulated-input-only")
        app.revealElement(app.buttons["headphonePairingArt"])
        app.buttons["headphonePairingArt"].tap()
        XCTAssertTrue(app.navigationBars["L6 配对步骤"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["4 · 返回 APP，查看 L6 是否为当前声音输出"].waitForExistence(timeout: 5))
        shot(app, "headphone-pairing-guide")
    }
    func testMonitoringHeadphonesDoNotStartNearbyScan() {
        let app = launch(["-ui-testing-light", "-ui-testing-l6-scan"])
        app.tabBars.buttons["用户中心"].tap()
        app.revealElement(app.buttons["groveMonitoring"])
        app.buttons["groveMonitoring"].tap()
        app.buttons["headphoneConnectionEntry"].tap()
        XCTAssertTrue(app.buttons["headphonePairingArt"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["headphoneRescan"].exists)
        XCTAssertFalse(app.staticTexts["L6 已找到"].exists)
        XCTAssertFalse(app.staticTexts["卧室音箱"].exists)
    }
    func testL6DiscoveryConfirmationAndForget() {
        let app = launch(["-ui-testing-light", "-ui-testing-l6-scan"])
        app.tabBars.buttons["助眠工具"].tap()
        app.revealElement(app.buttons["openTonightCard"])
        app.buttons["openTonightCard"].tap()
        app.revealElement(app.buttons["headphoneConnectionEntry"])
        app.buttons["headphoneConnectionEntry"].tap()
        let prompt = app.staticTexts["L6 已找到"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        shot(app, "l6-confirm")
        app.buttons["暂不连接"].tap()
        XCTAssertTrue(prompt.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["forgetL6"].exists)
        XCTAssertTrue(app.buttons.containing(.staticText, identifier: "卧室音箱").firstMatch.isEnabled)
        app.buttons["headphoneRescan"].tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        app.buttons["连接 L6"].tap()
        let forget = app.buttons["forgetL6"]
        XCTAssertTrue(forget.waitForExistence(timeout: 5))
        shot(app, "l6-bound")
        forget.tap()
        app.alerts.buttons["取消"].tap()
        XCTAssertTrue(forget.exists)
        forget.tap()
        app.alerts.buttons["解除绑定"].tap()
        XCTAssertTrue(forget.waitForNonExistence(timeout: 5))
        XCTAssertFalse(prompt.exists)
        XCTAssertTrue(app.buttons["headphoneRescan"].isEnabled)
    }
    func testRememberedL6DoesNotScanOrClaimAudioOutput() {
        let app = launch(["-ui-testing-light", "-lastL6AudioName", "L6"])
        app.tabBars.buttons["助眠工具"].tap()
        app.revealElement(app.buttons["openTonightCard"])
        app.buttons["openTonightCard"].tap()
        let entry = app.buttons["headphoneConnectionEntry"]
        app.revealElement(entry)
        entry.tap()
        let history = app.staticTexts["rememberedL6Audio"]
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        XCTAssertTrue(history.label.contains("L6 · 曾连接"))
        XCTAssertFalse(app.staticTexts["systemConnectedL6"].exists)
        XCTAssertFalse(app.staticTexts["headphoneScanStatus"].exists)
        let scan = app.buttons["headphoneRescan"]
        XCTAssertTrue(scan.isEnabled)
        scan.tap()
        XCTAssertTrue(app.staticTexts["headphoneScanStatus"].waitForExistence(timeout: 5))
        XCTAssertTrue(history.exists)
    }

    func testPhoneMonitoringAndGoodnightHeadphonesReturnToTheirOwnPage() {
        let app = launch(["-ui-testing-light"])
        app.tabBars.buttons["用户中心"].tap()
        XCTAssertTrue(app.buttons["groveAccount"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["centerDeviceBattery"].exists)
        XCTAssertLessThan(app.buttons["groveAccount"].frame.minY, app.buttons["groveMonitoring"].frame.minY)
        shot(app, "account-first")
        app.revealElement(app.buttons["groveMonitoring"])
        app.buttons["groveMonitoring"].tap()
        let phone = app.buttons["monitorModePhone"], device = app.buttons["monitorModeDevice"]
        XCTAssertTrue(phone.waitForExistence(timeout: 5))
        XCTAssertLessThan(phone.frame.minY, device.frame.minY)
        let headset = app.buttons["headphoneConnectionEntry"]
        XCTAssertTrue(headset.waitForExistence(timeout: 5))
        XCTAssertEqual(device.frame.minY - phone.frame.maxY, headset.frame.minY - device.frame.maxY, accuracy: 1)
        XCTAssertTrue(device.label.contains("手环"))
        XCTAssertFalse(device.label.contains("戒指"))
        shot(app, "monitoring-cards")
        device.tap()
        let deviceBar = app.navigationBars["设备监测"]
        XCTAssertTrue(deviceBar.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["closeGroveModule"].exists)
        deviceBar.buttons.firstMatch.tap()
        XCTAssertTrue(phone.waitForExistence(timeout: 5))
        phone.tap()
        let phoneBar = app.navigationBars["手机监测"]
        XCTAssertTrue(phoneBar.waitForExistence(timeout: 5))
        phoneBar.buttons.firstMatch.tap()
        XCTAssertTrue(phone.waitForExistence(timeout: 5))
        app.navigationBars["监测与设备"].buttons.firstMatch.tap()
        app.tabBars.buttons["助眠工具"].tap()
        app.revealElement(app.buttons["openTonightCard"])
        app.buttons["openTonightCard"].tap()
        let headphones = app.buttons["headphoneConnectionEntry"]
        app.revealElement(headphones)
        headphones.tap()
        let audioBar = app.navigationBars["连接蓝牙耳机"]
        XCTAssertTrue(audioBar.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["headphoneRescan"].exists)
        audioBar.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["今晚晚安卡"].waitForExistence(timeout: 5))
    }
    private func shot(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "v0617-" + name
        image.lifetime = .keepAlways
        add(image)
    }
}
