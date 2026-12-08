import XCTest

extension XCUIApplication {
    func selectSleepSource(_ title: String) {
        let menu = buttons["sleepDashboardSource"]
        for _ in 0..<16 where !menu.exists { swipeDown() }
        revealSleepHomeElement(menu)
        menu.tap()
        let key = ["设备记录": "device", "系统健康": "health", "全部记录": "all"][title]!
        let option = buttons["sleepSource-" + key]
        XCTAssertTrue(option.waitForExistence(timeout: 3)); option.tap()
        XCTAssertEqual(menu.value as? String, title)
    }

    func revealSleepHomeElement(_ element: XCUIElement) {
        for _ in 0..<32 {
            let bottom = tabBars.firstMatch.exists ? tabBars.firstMatch.frame.minY - 12 : frame.maxY - 40
            if element.exists && element.isHittable && element.frame.midY > frame.minY + 70 && element.frame.midY < bottom { return }
            let forward = !element.exists || element.frame.midY >= bottom
            coordinate(withNormalizedOffset: .init(dx: 0.5, dy: forward ? 0.68 : 0.30))
                .press(forDuration: 0.05, thenDragTo: coordinate(withNormalizedOffset: .init(dx: 0.5, dy: forward ? 0.46 : 0.52)))
        }
        XCTAssertTrue(element.exists && element.isHittable, "Missing sleep home element: \(element)\n\(debugDescription)")
    }

    func revealElement(_ element: XCUIElement, attempts: Int = 28) {
        // Lazy stacks may evict an earlier row after returning from a pushed page.
        if !element.exists {
            for _ in 0..<10 where !element.exists { swipeDown() }
        }
        for _ in 0..<attempts {
            if element.exists && element.isHittable { return }
            let up = !element.exists || element.frame.minY > frame.midY
            coordinate(withNormalizedOffset: .init(dx: 0.5, dy: up ? 0.70 : 0.30)).press(forDuration: 0.05, thenDragTo: coordinate(withNormalizedOffset: .init(dx: 0.5, dy: up ? 0.48 : 0.52)))
        }
        XCTAssertTrue(element.exists && element.isHittable)
    }
    func expandClassroomSeries(_ id: String) {
        let series = buttons["classroomItem-" + id]
        for _ in 0..<20 where !series.isHittable { swipeDown() }
        revealElement(series)
        if series.value as? String == "已收起" { series.tap() }
    }
    /// Legacy feature tests enter the same screens through the new home shortcuts.
    func openGroveSection(_ title: String) {
        let close = buttons["closeGroveModule"]
        if close.exists { close.tap() }
        let module = ["健康": "health", "趋势": "trends", "监测与设备": "monitoring"][title]
        if title == "健康" {
            tabBars.buttons["用户中心"].tap()
            let health = buttons["groveHealth"]
            for _ in 0..<6 where !health.isHittable { swipeUp() }
            XCTAssertTrue(health.waitForExistence(timeout: 5)); health.tap()
        } else if let module {
            tabBars.buttons["睡眠"].tap()
            let shortcut = buttons["grove-" + module]
            revealElement(shortcut)
            XCTAssertTrue(shortcut.waitForExistence(timeout: 5))
            shortcut.tap()
        } else if title == "掌心安睡仪" {
            tabBars.buttons["助眠工具"].tap()
            let product = buttons["groveProducts"]
            for _ in 0..<8 where !product.isHittable { swipeUp() }
            XCTAssertTrue(product.waitForExistence(timeout: 5))
            product.tap()
        } else {
            tabBars.buttons[title == "睡眠课堂" ? "睡眠学堂" : title == "助眠" ? "助眠工具" : title].tap()
        }
    }
}
