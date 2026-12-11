import Foundation
import Dispatch
import XCTest
import AVFoundation
import CryptoKit
#if canImport(UIKit)
import UIKit
#endif
#if canImport(sleeptongshu)
@testable import sleeptongshu
#endif

final class GroveAudioTests: XCTestCase {
    func testCatalogCompatibilityAndHonestDescriptions() {
        let library = GroveNoise.library
        XCTAssertEqual(library.map(\.id), Array(0..<24))
        XCTAssertEqual(Set(library.map(\.title)).count, 24)
        XCTAssertEqual(Set(library.map(\.descriptor)).count, 24)
        XCTAssertEqual(Set(library.map(\.family)), Set(0...2))
        XCTAssertEqual(Set(library.map(\.category)), Set(GroveNoise.Category.allCases))
        for sound in library {
            XCTAssertFalse(sound.symbol.isEmpty)
#if canImport(UIKit)
            XCTAssertNotNil(UIImage(systemName: sound.symbol), sound.symbol)
#endif
            if sound.id < 22 {
                XCTAssertNotNil(sound.recording)
                XCTAssertFalse(sound.descriptor.contains("合成"))
                XCTAssertTrue(sound.synthesisDescription.contains(sound.recording!.artist))
            } else {
                XCTAssertTrue(sound.synthesisDescription.contains("原创合成噪声"))
            }
        }
    }

    func testLicensedRecordingsAreBundledDistinctAttributedAndAudible() throws {
        let catalog = SleepAudioRecording.catalog
        XCTAssertEqual(catalog.count, 22)
        XCTAssertEqual(Set(catalog.map(\.id)), Set(0..<22))
        XCTAssertEqual(Set(catalog.map(\.sha256)).count, 22)
        for recording in catalog {
            let url = try XCTUnwrap(recording.resourceURL, recording.title)
            XCTAssertEqual(SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined(), recording.sha256)
            XCTAssertFalse(recording.artist.isEmpty)
            XCTAssertFalse(recording.originalTitle.isEmpty)
            XCTAssertEqual(recording.license, "CC0 1.0")
            XCTAssertEqual(recording.licenseURL.host, "creativecommons.org")
            XCTAssertEqual(recording.sourceURL.scheme, "https")
            XCTAssertFalse(recording.changes.isEmpty)
            let player = try AVAudioPlayer(contentsOf: url)
            XCTAssertTrue(player.prepareToPlay(), recording.title)
            XCTAssertEqual(player.duration, recording.duration, accuracy: 0.1)
            let file = try AVAudioFile(forReading: url)
            let format = file.processingFormat
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192))
            var square = 0.0, differenceSquare = 0.0, peak: Float = 0, count = 0
            var allFinite = true
            var first: Float?, last: Float?
            var previous: Float?
            while file.framePosition < file.length {
                try file.read(into: buffer)
                guard buffer.frameLength > 0 else { break }
                for channel in 0..<Int(format.channelCount) {
                    for index in 0..<Int(buffer.frameLength) {
                        let value = buffer.floatChannelData![channel][index]
                        allFinite = allFinite && value.isFinite
                        square += Double(value * value); peak = max(peak, abs(value)); count += 1
                    }
                }
                for index in 0..<Int(buffer.frameLength) {
                    let value = buffer.floatChannelData![0][index]
                    if let previous { differenceSquare += Double((value-previous)*(value-previous)) }
                    previous = value
                }
                if first == nil { first = buffer.floatChannelData![0][0] }
                last = buffer.floatChannelData![0][Int(buffer.frameLength) - 1]
            }
            let rms = sqrt(square / Double(count))
            XCTAssertTrue(allFinite, recording.title)
            XCTAssertGreaterThan(rms, 0.005, recording.title)
            XCTAssertLessThan(rms, 0.09, recording.title)
            XCTAssertLessThan(peak, 0.65, recording.title)
            let join = abs(try XCTUnwrap(first) - XCTUnwrap(last))
            let typicalDifference = sqrt(differenceSquare / Double(count / Int(format.channelCount)))
            // Compare the join to decoded local sample changes: a high-frequency
            // recording naturally has a larger adjacent-sample delta than a slow piano.
            XCTAssertLessThan(Double(join), max(0.02, typicalDifference * 6), "Discontinuous loop: " + recording.title)
            XCTAssertLessThan(join, 0.1, "Excessive loop transient: " + recording.title)
        }
    }

    @MainActor func testRecordingPlaybackPauseResumeSwitchAndStopKeepTimerOwnership() async {
        let audio = WhiteNoisePlayer.shared
        audio.stop()
        defer { audio.stop() }
        await audio.start(minutes: 15, sound: GroveNoise.library[0])
        XCTAssertTrue(audio.playing)
        XCTAssertNil(audio.message)
        let deadline = audio.deadline
        audio.pause()
        XCTAssertFalse(audio.playing)
        XCTAssertEqual(audio.deadline, deadline)
        XCTAssertTrue(audio.resume())
        XCTAssertEqual(audio.deadline, deadline)
        await audio.start(minutes: 5, sound: GroveNoise.library[18])
        XCTAssertTrue(audio.playing)
        XCTAssertEqual(audio.sound.id, 18)
        XCTAssertEqual(audio.deadline!.timeIntervalSinceNow, 300, accuracy: 2)
        audio.stop()
        XCTAssertFalse(audio.playing)
        XCTAssertNil(audio.deadline)
        XCTAssertFalse(audio.resume())
    }

    func testDeterministicRenderingAndInvalidDimensions() {
        for sound in GroveNoise.library {
            XCTAssertEqual(sound.samples(rate: 1000, seconds: 2), sound.samples(rate: 1000, seconds: 2), sound.title)
        }
        let sound = GroveNoise.library[0]
        for (rate, seconds) in [(0, 2), (-1, 2), (22050, 0), (22050, -1), (Int.max, 2), (2, Int.max), (192000, 120)] {
            XCTAssertTrue(sound.samples(rate: rate, seconds: seconds).isEmpty)
        }
        XCTAssertTrue(GroveSoundRenderer.render(id: -1, rate: 1000, seconds: 2).isEmpty)
        XCTAssertTrue(GroveSoundRenderer.render(id: 24, rate: 1000, seconds: 2).isEmpty)
    }

    func testProductionLoopsHaveSafeAudiblePCMAndContinuousJoins() {
        for sound in GroveNoise.library {
            let started = Date()
            let pcm = sound.samples()
            let renderSeconds = Date().timeIntervalSince(started)
            XCTAssertEqual(pcm.count, 22050 * 32)
            XCTAssertTrue(pcm.allSatisfy(\.isFinite), sound.title)
            let level = rms(pcm[...])
            let peak = Double(pcm.map { abs($0) }.max() ?? 0)
            XCTAssertGreaterThan(level, 0.10, sound.title)
            XCTAssertLessThanOrEqual(level, 0.151, sound.title)
            XCTAssertLessThanOrEqual(peak, 0.700001, sound.title)
            XCTAssertEqual(pcm.first, pcm.last, sound.title)
            XCTAssertEqual(pcm[1] - pcm[0], pcm[pcm.count - 1] - pcm[pcm.count - 2], accuracy: 0.000001, sound.title)
            let mean = pcm.reduce(0.0) { $0 + Double($1) } / Double(pcm.count)
            XCTAssertLessThan(abs(mean), 0.000001, sound.title)
            // Both sides of the join retain sound; no periodic fade-to-silence shortcut.
            XCTAssertGreaterThan(rms(pcm.prefix(2205)), level * 0.025, sound.title)
            XCTAssertGreaterThan(rms(pcm.suffix(2205)), level * 0.025, sound.title)
            print(String(format: "Grove %02d rms=%.4f peak=%.4f render=%.3fs", sound.id, level, peak, renderSeconds))
        }
    }

    func testDistinctAudibleSpectralAndRhythmicFingerprints() {
        let signals = GroveNoise.library.map { $0.samples(rate: 11025, seconds: 8) }
        let hashes = signals.map { pcm in
            pcm.reduce(UInt64(14695981039346656037)) { hash, value in
                (hash ^ UInt64(UInt16(bitPattern: Int16(value * 32767)))) &* 1099511628211
            }
        }
        XCTAssertEqual(Set(hashes).count, 24)
        // Broad spectral bands + 16 RMS time windows ignore phase/random-seed differences.
        // Identical arrangements with only a new noise seed should fail this comparison.
        let features = signals.map { fingerprint($0, rate: 11025) }
        var closest = Double.infinity
        var closestPair = ""
        for first in 0..<24 {
            for second in (first + 1)..<24 {
                let distance = sqrt(zip(features[first], features[second]).reduce(0.0) { $0 + pow($1.0 - $1.1, 2) })
                if distance < closest { closest = distance; closestPair = "\(first)/\(second)" }
                XCTAssertGreaterThan(distance, 0.08, "Perceptually similar presets: \(first), \(second)")
                let difference = sqrt(zip(signals[first], signals[second]).reduce(0.0) { $0 + pow(Double($1.0 - $1.1), 2) } / Double(signals[first].count))
                XCTAssertGreaterThan(difference, 0.10, "Nearly identical PCM: \(first), \(second)")
            }
        }
        print(String(format: "Closest spectral/rhythmic distance %.4f, pair %@", closest, closestPair))
    }

    func testShortLoopsAndAlternateSampleRates() {
        for rate in [1000, 8000, 44100, 48000] {
            for sound in GroveNoise.library {
                let pcm = sound.samples(rate: rate, seconds: 2)
                XCTAssertEqual(pcm.count, rate * 2)
                XCTAssertTrue(pcm.allSatisfy { $0.isFinite && abs($0) <= 0.800001 }, sound.title)
                XCTAssertGreaterThan(rms(pcm[...]), 0.10, sound.title)
                XCTAssertLessThanOrEqual(rms(pcm[...]), 0.171, sound.title)
                XCTAssertEqual(pcm.first, pcm.last, sound.title)
            }
        }
        for rate in [1, 2, 3] {
            let pcm = GroveNoise.library[23].samples(rate: rate, seconds: 1)
            XCTAssertEqual(pcm.count, rate)
            XCTAssertTrue(pcm.allSatisfy { $0.isFinite && abs($0) <= 0.800001 })
        }
    }

    func testCancellationDiscardsPartialNotesTexturesAndNormalization() {
        // Cancel in envelope generation, oscillator rendering, noise generation, and
        // both filter passes. Counters avoid timing races or sleeping in this test.
        for (id, checkpoint) in [(0, 4), (0, 250), (19, 4), (19, 1450), (19, 2850)] {
            var checks = 0
            let pcm = GroveSoundRenderer.render(id: id, rate: 48000, seconds: 120) {
                checks += 1
                return checks >= checkpoint
            }
            XCTAssertTrue(pcm.isEmpty, "Partial PCM escaped cancellation for \(id)")
            XCTAssertEqual(checks, checkpoint, "Work continued after cancellation")
        }
        for id in [0, 18, 23] {
            var totalChecks = 0
            _ = GroveSoundRenderer.render(id: id, rate: 1000, seconds: 2) { totalChecks += 1; return false }
            var checks = 0
            let pcm = GroveSoundRenderer.render(id: id, rate: 1000, seconds: 2) {
                checks += 1
                return checks == totalChecks - 1
            }
            XCTAssertTrue(pcm.isEmpty, "Normalization returned cancelled PCM")
            XCTAssertEqual(checks, totalChecks - 1)
        }
    }

    func testCancelledTaskReturnsNoPCM() {
        let completed = expectation(description: "Cancelled background render exits")
        let gate = DispatchSemaphore(value: 0)
        let render = Task.detached {
            gate.wait()
            XCTAssertTrue(GroveNoise.library[0].samples().isEmpty)
            completed.fulfill()
        }
        render.cancel()
        gate.signal()
        wait(for: [completed], timeout: 5)
    }

    private func rms(_ pcm: ArraySlice<Float>) -> Double {
        sqrt(pcm.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(pcm.count))
    }

    private func fingerprint(_ pcm: [Float], rate: Int) -> [Double] {
        let energy = pow(rms(pcm[...]), 2)
        var bands: [Double] = []
        var previousEnergy = 0.0
        for cutoff in [90.0, 180, 350, 700, 1400, 2800, 5000] {
            let alpha = 1 - exp(-2 * .pi * cutoff / Double(rate))
            var low = 0.0, total = 0.0
            for sample in pcm {
                low += alpha * (Double(sample) - low)
                total += low * low
            }
            let filteredEnergy = total / Double(pcm.count)
            bands.append(sqrt(max(0, filteredEnergy - previousEnergy) / energy))
            previousEnergy = filteredEnergy
        }
        bands.append(sqrt(max(0, energy - previousEnergy) / energy))
        let window = pcm.count / 16
        for index in 0..<16 {
            bands.append(rms(pcm[(index * window)..<((index + 1) * window)]) / sqrt(energy) / 4)
        }
        return bands
    }
}
