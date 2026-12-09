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
    func testMetricChartColorsAreContrastedAndDistinctAcrossThemes() {
        for palette in CanopyPalette.allCases {
            for night in [true, false] {
                for texture in CanopyTexture.allCases {
                    let tokens = CanopyTokens(palette: palette, night: night, texture: texture)
                    let colors = (0..<8).map { tokens.chart($0) }
                    for color in colors {
                        for background in tokens.legibleSurfaces {
                            XCTAssertGreaterThanOrEqual(color.contrast(background), 4.5)
                        }
                    }
                    XCTAssertGreaterThanOrEqual(Set(colors.map { "\($0.r),\($0.g),\($0.b)" }).count, 7)
                }
            }
        }
    }
    @MainActor func testOpeningAudioRapidRestartDoesNotLetOldTaskStopNewPlayback() async throws {
        let audio = CanopyOpeningAudio()
        defer { audio.stop() }
        audio.play(story: .yawn)
        try await Task.sleep(for: .seconds(0.8))
        XCTAssertTrue(audio.playing)
        audio.play(story: .yawn)
        try await Task.sleep(for: .seconds(0.8))
        XCTAssertTrue(audio.playing)
        audio.stop()
        XCTAssertFalse(audio.playing)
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
    func testOpeningAudioIsFinitePlayableAndQuiet() throws {
        let normal = CanopyOpeningTone.waveData(yawn: false), yawn = CanopyOpeningTone.waveData(yawn: true)
        XCTAssertNotEqual(normal,yawn)
        XCTAssertEqual(normal.count,44+16000*10*2)
        XCTAssertEqual(String(data: normal.prefix(4),encoding: .ascii),"RIFF")
        let samples = normal.dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
        XCTAssertLessThan(samples.map { abs(Int($0)) }.max()!,5000)
        XCTAssertGreaterThan(samples.map { abs(Int($0)) }.max()!,100)
        XCTAssertEqual(samples.first,0)
        let active = 2 * 16000..<4 * 16000
        let yawnPeak = yawn.dropFirst(44).withUnsafeBytes { bytes in
            bytes.bindMemory(to: Int16.self)[active].map { abs(Int($0)) }.max() ?? 0
        }
        let musicPeak = normal.dropFirst(44).withUnsafeBytes { bytes in
            bytes.bindMemory(to: Int16.self)[active].map { abs(Int($0)) }.max() ?? 0
        }
        XCTAssertGreaterThan(yawnPeak, musicPeak)
    }
    func testOnlyYawnStoryHasVoiceAndThreeFormantTimbresAreDistinct() {
        let music = CanopyOpeningTone.waveData(yawn: false)
        for story in [CanopyStory.breathing, .cradle, .water] {
            for voice in CanopyYawnVoice.allCases {
                XCTAssertEqual(CanopyOpeningTone.waveData(story: story, voice: voice), music)
            }
        }
        let voices = CanopyYawnVoice.allCases.map { CanopyOpeningTone.waveData(story: .yawn, voice: $0) }
        XCTAssertEqual(Set(voices).count, 3)
        for data in voices {
            XCTAssertEqual(data.prefix(44), music.prefix(44))
            XCTAssertEqual(data.prefix(44 + 16000 * 2), music.prefix(44 + 16000 * 2))
            let pcm = data.dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
            XCTAssertLessThan(pcm.map { abs(Int($0)) }.max()!, 10000)
            XCTAssertEqual(pcm.last, 0)
        }
    }
}
