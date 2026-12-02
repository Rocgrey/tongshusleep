import XCTest
import SwiftUI
@testable import sleeptongshu

final class CanopyTests: XCTestCase {
    func testAllPalettesModesAndTexturesKeepReadableTextAndActions() {
        for palette in CanopyPalette.allCases {
            for night in [true,false] {
                for texture in CanopyTexture.allCases {
                    let tokens = CanopyTokens(palette: palette,night: night,texture: texture)
                    let label = "\(palette.id)/\(night)/\(texture.id)"
                    // Include both extremes of each material's actual residual background.
                    for background in tokens.legibleSurfaces {
                        XCTAssertGreaterThanOrEqual(tokens.ink.contrast(background),4.5,label)
                        XCTAssertGreaterThanOrEqual(tokens.muted.contrast(background),4.5,label)
                        XCTAssertGreaterThanOrEqual(tokens.accent.contrast(background),4.5,label)
                    }
                    XCTAssertGreaterThanOrEqual(tokens.onAccent.contrast(tokens.accent),4.5,label)
                    for i in 0..<5 {
                        let tint = tokens.tint(i)
                        let text = CanopyRGB(0xFDF9EE).readable(on: [tint,tint.mix(tokens.background,0.06),tint.mix(tokens.surface,0.06)],minimum: 7)
                        for bg in [tokens.background,tokens.surface] {
                            XCTAssertGreaterThanOrEqual(text.contrast(tint.mix(bg,0.04)),4.5,label)
                        }
                    }
                }
            }
        }
    }
    func testLuminanceUsesLinearSRGBRatherThanAverageRGB() {
        XCTAssertEqual(CanopyRGB(0).luminance,0)
        XCTAssertEqual(CanopyRGB(0xFFFFFF).luminance,1,accuracy: 0.0001)
        XCTAssertEqual(CanopyRGB(0x00FF00).luminance,0.7152,accuracy: 0.0001)
        XCTAssertEqual(CanopyRGB(0xFFFFFF).contrast(CanopyRGB(0)),21,accuracy: 0.0001)
    }
    func testFiniteMotionKeyframesAndDelayedYawn() {
        XCTAssertEqual(Set(CanopyStory.allCases.map(\.duration)).count,4)
        XCTAssertEqual(CanopyMotion.cradleAngle(1),0)
        XCTAssertGreaterThan(abs(CanopyMotion.cradleAngle(0.16)),abs(CanopyMotion.cradleAngle(0.76)))
        XCTAssertEqual(CanopyMotion.waterY(0),-620)
        XCTAssertEqual(CanopyMotion.waterY(0.20),0)
        XCTAssertEqual(CanopyMotion.waterY(1),0)
        XCTAssertGreaterThan(CanopyMotion.yawn(0.4),CanopyMotion.yawn(0.4,delay: 1.2/6.6))
        for step in 0...1000 {
            let p = Double(step)/1000
            XCTAssertTrue(CanopyMotion.cradleAngle(p).isFinite)
            XCTAssertTrue((-620...0).contains(CanopyMotion.waterY(p)))
            XCTAssertTrue((0...1).contains(CanopyMotion.yawn(p)))
        }
    }
    func testDemoAssessmentDoesNotInventScoresAndRewardsAreIdempotent() {
        var state = CanopyDemoState()
        XCTAssertNil(state.experienceScore); XCTAssertNil(state.category)
        state.answers = [3,0,1,0]
        XCTAssertEqual(state.experienceScore,4); XCTAssertEqual(state.category,"A · 入睡困难")
        state.answers = [3,2,1,0]
        XCTAssertEqual(state.category,"M · 混合困扰")
        XCTAssertFalse(state.redeem()); XCTAssertTrue(state.checkIn()); XCTAssertFalse(state.checkIn())
        XCTAssertEqual(state.stars,10)
        for day in 2...5 { state.day = day; XCTAssertTrue(state.checkIn()) }
        XCTAssertTrue(state.redeem()); XCTAssertEqual(state.stars,0); XCTAssertEqual(state.redemptions,1)
        XCTAssertFalse(state.redeem())
        XCTAssertEqual(state.checkedDays.count,5)
        // This state has no HealthKit, PSQI persistence or network dependencies.
    }
    func testOpeningAudioIsFinitePlayableAndQuiet() throws {
        let normal = CanopyOpeningTone.waveData(yawn: false), yawn = CanopyOpeningTone.waveData(yawn: true)
        XCTAssertNotEqual(normal,yawn)
        XCTAssertEqual(normal.count,44+16000*10*2)
        XCTAssertEqual(String(data: normal.prefix(4),encoding: .ascii),"RIFF")
        let samples = normal.dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
        XCTAssertLessThan(samples.map { abs(Int($0)) }.max()!,5000)
        XCTAssertGreaterThan(samples.map { abs(Int($0)) }.max()!,100)
        XCTAssertEqual(samples.first,0)
    }
}
