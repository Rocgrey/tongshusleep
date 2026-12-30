import XCTest

final class MembershipUITests: XCTestCase {
    func testNonmemberCannotStartPaidChapterAndCanSwitchToCompleteFreeLesson() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-account", "-ui-testing-account-service", "-compact-preview",
            "-ui-testing-membership", "-ui-testing-nonmember"]
        app.launch()
        XCTAssertTrue(app.segmentedControls["accountMode"].waitForExistence(timeout: 10))
        app.segmentedControls["accountLoginMethod"].buttons["邮箱"].tap()
        let email = app.textFields["accountEmail"]
        email.tap(); email.typeText("sleeper@example.com\n")
        let password = app.secureTextFields["accountPassword"]
        app.revealElement(password); password.tap(); password.typeText("test-pass-only\n")
        let submit = app.buttons["accountSubmit"]
        app.revealElement(submit); submit.tap()
        XCTAssertTrue(app.tabBars.buttons["睡眠学堂"].waitForExistence(timeout: 10))
        app.tabBars.buttons["睡眠学堂"].tap()
        app.expandClassroomSeries("insomnia-course")
        let paid = app.buttons["classroomLesson-course-l2"]
        app.revealElement(paid); paid.tap()
        XCTAssertTrue(app.buttons["courseMembershipEntry"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["classroomVideoPlayer"].exists)
        app.buttons["courseMembershipEntry"].tap()
        let back = app.buttons["courseMembershipBack"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        capture("course-membership-back", app)
        back.tap()
        XCTAssertTrue(app.buttons["courseMembershipEntry"].waitForExistence(timeout: 10))
        let free = app.buttons["playLesson-course-l1"]
        app.revealElement(free); free.tap()
        XCTAssertTrue(app.otherElements["classroomVideoPlayer"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["courseMembershipEntry"].exists)
        app.terminate()
    }
    func testMembershipPlansAndWebsiteEntitlementInLightAndDark() {
        continueAfterFailure = false
        for mode in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing", "-ui-testing-account", "-ui-testing-account-service", "-compact-preview",
                "-ui-testing-membership", "-ui-testing-reset-theme", "-ui-testing-" + mode]
            app.launch()
            XCTAssertTrue(app.segmentedControls["accountMode"].waitForExistence(timeout: 10))
            app.segmentedControls["accountLoginMethod"].buttons["邮箱"].tap()
            let email = app.textFields["accountEmail"]
            email.tap(); email.typeText("sleeper@example.com\n")
            let password = app.secureTextFields["accountPassword"]
            app.revealElement(password); password.tap(); password.typeText("test-pass-only\n")
            let submit = app.buttons["accountSubmit"]
            app.revealElement(submit); submit.tap()
            XCTAssertTrue(app.tabBars.buttons["用户中心"].waitForExistence(timeout: 10))
            app.tabBars.buttons["用户中心"].tap()
            let entry = app.buttons["membershipEntry"]
            app.revealElement(entry); entry.tap()
            XCTAssertTrue(app.staticTexts["membershipTitle"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["membershipTitle"].label, "永久会员")
            XCTAssertTrue(app.staticTexts["membershipMessage"].label.contains("界面测试"))
            capture("membership-" + mode, app)
            app.swipeUp()
            XCTAssertTrue(app.staticTexts["¥899"].exists)
            XCTAssertTrue(app.buttons["恢复购买"].exists)
            XCTAssertFalse(app.buttons["恢复购买"].isEnabled)
            capture("membership-plans-" + mode, app)
            app.terminate()
        }
    }
    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "synthetic-" + name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
