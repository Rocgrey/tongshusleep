import XCTest
import SwiftUI
@testable import sleeptongshu

final class IntegratedSleepTests: XCTestCase {
    private func entry(_ day: Int,components: [Int],algorithm: String = PSQI.version) -> PSQIEntry {
        .init(date: Date(timeIntervalSince1970: Double(day)*86400),algorithm: algorithm,answers: [:],result: .init(components: components,efficiency: 85,hours: 7,concerns: []))
    }
    func testRealReportUsesFirstCompatibleAssessmentAndNoInventedBaseline() {
        let first = entry(1,components: [1,2,1,0,0,0,1]), current = entry(3,components: [0,1,1,0,0,0,0])
        let single = PSQIReportData(entry: current,history: [current])
        XCTAssertNil(single.baseline); XCTAssertEqual(single.timeline.map(\.id),[current.id])
        let data = PSQIReportData(entry: current,history: [entry(4,components: [3,3,3,3,3,3,3]),entry(0,components: [],algorithm: "other"),current,entry(2,components: [1,1,1,0,0,0,0]),first])
        XCTAssertEqual(data.baseline?.id,first.id)
        XCTAssertEqual(data.timeline.count,3)
        XCTAssertEqual(PSQIReportData.radarValues(first),[1.0/3,2.0/3,1.0/3,0,0,0,1.0/3])
        XCTAssertNil(PSQIReportData.radarValues(entry(1,components: [1])))
        XCTAssertNil(PSQIReportData.radarValues(entry(1,components: [4,0,0,0,0,0,0])))
        XCTAssertNil(PSQIReportData(entry: current,history: [entry(0,components: [])]).baseline)
    }
    func testMusicSuggestionsCoverAllTracksWithoutDuplicatesOrChangingLibrary() {
        let ids = SleepSoundNeed.allCases.flatMap(\.soundIDs)
        XCTAssertEqual(ids.count,24); XCTAssertEqual(Set(ids),Set(0..<24))
        XCTAssertEqual(Set(SleepSoundNeed.allCases.map { $0.cover.id }).count,4)
        XCTAssertEqual(GroveNoise.library.count,24)
        for need in SleepSoundNeed.allCases { XCTAssertEqual(need.soundIDs.count,6) }
    }
    func testFourteenPalettesAreDistinctWithSevenAdditionalWarmColors() {
        XCTAssertEqual(CanopyPalette.allCases.count,14)
        let warm = CanopyPalette.allCases.filter(\.isWarm)
        XCTAssertEqual(warm.count,7)
        XCTAssertEqual(Set(warm.map(\.title)).count,7)
        XCTAssertEqual(Set(warm.map { $0.pigments[0].r.description + $0.pigments[0].g.description + $0.pigments[0].b.description }).count,7)
    }
    @MainActor func testAllMusicCoversRenderNonblankAndHaveDifferentPixels() throws {
        var fingerprints = Set<Data>()
        for sound in GroveNoise.library {
            let renderer = ImageRenderer(content: NoiseArtwork(sound: sound).frame(width: 180,height: 132))
            let data = try XCTUnwrap(renderer.uiImage?.pngData())
            XCTAssertGreaterThan(data.count,2000)
            fingerprints.insert(data)
        }
        XCTAssertEqual(fingerprints.count,24)
    }
}
