import XCTest

final class CanopyUITests: XCTestCase {
    func testExistingDestinationsRemainAvailableWithBlockTabs() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing","-ui-testing-reset-theme","-ui-testing-dark"]
        app.launch()
        XCTAssertEqual(app.tabBars.buttons.count,5)
        app.tabBars.buttons["测睡眠"].tap()
        XCTAssertTrue(app.buttons["startPSQI"].waitForExistence(timeout: 5))
        app.openGroveSection("健康")
        XCTAssertTrue(app.buttons["readHealthOverview"].waitForExistence(timeout: 5))
        app.openGroveSection("监测与设备")
        XCTAssertTrue(app.segmentedControls["monitorMode"].waitForExistence(timeout: 5))
        app.openGroveSection("科普")
        XCTAssertTrue(app.segmentedControls["classroomSections"].waitForExistence(timeout: 5))
        app.openGroveSection("助眠")
        let breathing = app.buttons["groveBreathing"]; reveal(app,breathing); breathing.tap()
        XCTAssertTrue(app.navigationBars["4-7-8 呼吸"].waitForExistence(timeout: 5))
        capture(app,"canopy-formal-breathing")
    }
    func testReducedMotionAndLargeTypeOnboarding() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing","-ui-testing-opening","-ui-testing-reset-theme","-ui-testing-reduce-motion","-canopyOnboardedV061","NO","-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        let next = app.buttons["canopyOnboardNext"]
        XCTAssertTrue(next.waitForExistence(timeout: 5)); reveal(app,next); next.tap()
        reveal(app,next); next.tap()
        let choice = app.buttons["睡眠正困扰着我"]; reveal(app,choice)
        capture(app,"canopy-reduced-motion-large-onboard")
        choice.tap(); XCTAssertTrue(app.buttons["startPSQI"].waitForExistence(timeout: 5))
    }
    func testFourStoriesSkipAndAutomaticCompletion() {
        continueAfterFailure = false
        let app = XCUIApplication()
        for story in ["breathing","cradle","yawn","water"] {
            app.launchArguments = ["-ui-testing","-ui-testing-opening","-canopyOnboardedV061","YES","-canopyStory",story,"-ui-testing-reset-theme","-ui-testing-dark"]
            app.launch()
            XCTAssertTrue(app.buttons["canopyEnter"].waitForExistence(timeout: 5))
            capture(app,"canopy-story-"+story)
            if story == "breathing" {
                let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["skipOpening"])
                XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 8),.completed)
                XCTAssertFalse(app.buttons["skipOpening"].exists)
            } else {
                app.buttons["skipOpening"].tap()
                XCTAssertTrue(app.buttons["canopyExperience"].waitForExistence(timeout: 5))
            }
            app.terminate()
        }
    }
    func testPrototypeQuestionsReportPlanRedeemAndTools() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing","-ui-testing-reset-theme","-ui-testing-dark"]
        app.launch()
        app.buttons["canopyExperience"].tap()
        XCTAssertTrue(app.staticTexts["交互演示 · 非真实健康记录"].waitForExistence(timeout: 5))
        capture(app,"canopy-demo-home")
        scene(app,"睡眠自测")
        for question in 0..<4 {
            let answer = app.buttons["canopyAnswer-2"]
            reveal(app,answer); answer.tap()
            let next = app.buttons["canopyNextQuestion"]
            reveal(app,next); next.tap()
            if question == 3 { XCTAssertTrue(app.staticTexts["M · 混合困扰"].waitForExistence(timeout: 5)) }
        }
        capture(app,"canopy-demo-result")
        scene(app,"复测报告"); capture(app,"canopy-demo-report")
        scene(app,"21 天计划")
        let check = app.buttons["完成今日练习"]
        reveal(app,check); check.tap()
        XCTAssertTrue(app.staticTexts["练习已记下 · 连击 +1 · 星光 +10"].waitForExistence(timeout: 3))
        capture(app,"canopy-demo-plan")
        for _ in 2...5 {
            let tomorrow = app.buttons["体验下一天"]; reveal(app,tomorrow); tomorrow.tap()
            reveal(app,check); check.tap()
        }
        scene(app,"我的星光")
        app.buttons["电极片兑换 · 50 演示星光"].tap()
        app.buttons["使用 50 演示星光"].tap()
        XCTAssertTrue(app.staticTexts["已兑换演示权益，星光 −50"].waitForExistence(timeout: 3))
        scene(app,"助眠工具")
        XCTAssertTrue(app.buttons["4-7-8 呼吸"].exists || app.buttons.matching(NSPredicate(format: "label CONTAINS '4-7-8 呼吸'")).firstMatch.exists)
        capture(app,"canopy-demo-tools")
        scene(app,"开机引导"); app.buttons["重看三步引导"].tap()
        XCTAssertTrue(app.buttons["skipOpening"].waitForExistence(timeout: 5)); app.buttons["skipOpening"].tap()
    }
    func testLivePalettesTextureAndDayNightOnCompactScreen() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing","-ui-testing-reset-theme"]
        app.launch(); app.openGroveSection("用户中心")
        let settings = app.buttons["enhancedSettings"]; reveal(app,settings); settings.tap(); app.buttons["外观"].tap()
        for palette in ["mist","pine","blush","sage","violet","blue","olive"] {
            let button = app.buttons["canopyPalette-"+palette]; reveal(app,button); button.tap()
            XCTAssertEqual(button.value as? String,"已选择")
            if palette == "pine" || palette == "blush" { capture(app,"canopy-theme-"+palette) }
        }
        for label in ["标准","磨砂玻璃","毛玻璃","磨砂深色"] {
            let option = app.buttons[label]
            reveal(app,option); option.tap()
            capture(app,"canopy-texture-"+label)
        }
        let glass = app.buttons["磨砂玻璃"]; revealUp(app,glass); glass.tap()
        let mode = app.switches["canopyNight"]; revealUp(app,mode)
        mode.coordinate(withNormalizedOffset: CGVector(dx: 0.92,dy: 0.5)).tap()
        let day = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '0'"),object: mode)
        XCTAssertEqual(XCTWaiter.wait(for: [day],timeout: 3),.completed)
        capture(app,"canopy-day-settings")
        app.tabBars.buttons["睡眠"].tap()
        capture(app,"canopy-day-home")
    }
    private func scene(_ app: XCUIApplication,_ title: String) {
        app.buttons["canopyScenes"].tap(); app.buttons[title].tap()
        XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 5))
    }
    private func reveal(_ app: XCUIApplication,_ element: XCUIElement) {
        // Small drags avoid skipping a row on the compact 375-point screen.
        for _ in 0..<16 where !element.isHittable {
            let upward = !element.exists || element.frame.minY > app.frame.midY
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: upward ? 0.70 : 0.30))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: upward ? 0.49 : 0.51))
            start.press(forDuration: 0.05,thenDragTo: end)
        }
        XCTAssertTrue(element.isHittable)
    }
    private func revealUp(_ app: XCUIApplication,_ element: XCUIElement) {
        for _ in 0..<14 where !element.isHittable { app.swipeDown() }
        XCTAssertTrue(element.isHittable)
    }
    private func capture(_ app: XCUIApplication,_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
