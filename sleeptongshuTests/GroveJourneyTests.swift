import XCTest
@testable import sleeptongshu

final class GroveJourneyTests: XCTestCase {
    func testPracticeUsesReportedConcernWithStablePriority() {
        func result(_ concerns: [PSQIConcern]) -> PSQIResult {
            PSQIResult(components: [0, 0, 0, 0, 0, 0, 0], efficiency: 90, hours: 7, concerns: concerns)
        }
        XCTAssertEqual(GrovePractice.recommended(for: result([.onset])), .breathing)
        XCTAssertEqual(GrovePractice.recommended(for: result([.waking])), .noise)
        XCTAssertEqual(GrovePractice.recommended(for: result([.short])), .goodnight)
        XCTAssertEqual(GrovePractice.recommended(for: result([])), .goodnight)
        XCTAssertEqual(GrovePractice.recommended(for: result([.waking, .onset, .short])), .breathing)
        XCTAssertEqual(GrovePractice.recommended(for: result([.onset, .waking])), .breathing)
    }

    @MainActor func testEveryRecommendationHasAcceptedRouteAndPreservesNotificationRoutes() {
        for practice in GrovePractice.allCases {
            XCTAssertTrue(AppRoutes.valid(practice.rawValue))
            XCTAssertEqual(SleepTab.destination(for: practice.rawValue), .relax)
        }
        XCTAssertTrue(AppRoutes.valid("assessment"))
        XCTAssertTrue(AppRoutes.valid("relax"))
        XCTAssertEqual(SleepTab.destination(for: "relax"), .relax)
        XCTAssertTrue(AppRoutes.valid("classroom"))
        XCTAssertEqual(SleepTab.destination(for: "classroom"), .classroom)
        XCTAssertEqual(SleepTab.destination(for: "assessment"), .assessment)
        XCTAssertEqual(SleepTab.destination(for: "sleep-summary"), .sleep)
        XCTAssertEqual(SleepTab.destination(for: "content/real-course"), .classroom)
        XCTAssertFalse(AppRoutes.valid("assessment/../../other"))
    }
}
