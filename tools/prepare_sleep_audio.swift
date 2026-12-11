import Foundation
import AVFoundation
import CryptoKit

func integratedLoudness(_ buffer: AVAudioPCMBuffer) -> Double {
    let rate = buffer.format.sampleRate, count = Int(buffer.frameLength)
    var weightedEnergy = [Double](repeating: 0, count: count)
    let k = tan(Double.pi * 1681.974450955533 / rate)
    let vh = pow(10, 3.999843853973347 / 20), vb = pow(vh, 0.4996667741545416)
    let q = 0.7071752369554196, denominator = 1 + k/q + k*k
    let shelf = [(vh+vb*k/q+k*k)/denominator, 2*(k*k-vh)/denominator,
                 (vh-vb*k/q+k*k)/denominator, 2*(k*k-1)/denominator, (1-k/q+k*k)/denominator]
    let r = tan(Double.pi * 38.13547087602444 / rate), rq = 0.5003270373238773
    let rd = 1 + r/rq + r*r
    let highpass = [1.0, -2, 1, 2*(r*r-1)/rd, (1-r/rq+r*r)/rd]
    for channel in 0..<Int(buffer.format.channelCount) {
        var state = [[Double]](repeating: [0,0,0,0], count: 2)
        for frame in 0..<count {
            var value = Double(buffer.floatChannelData![channel][frame])
            for (stage, c) in [shelf, highpass].enumerated() {
                let s = state[stage]
                let filtered = c[0]*value + c[1]*s[0] + c[2]*s[1] - c[3]*s[2] - c[4]*s[3]
                state[stage] = [value,s[0],filtered,s[2]]; value = filtered
            }
            weightedEnergy[frame] += value*value
        }
    }
    let block = Int(rate*0.4), hop = Int(rate*0.1)
    var prefix = [Double](repeating: 0, count: count+1)
    for frame in 0..<count { prefix[frame+1] = prefix[frame] + weightedEnergy[frame] }
    let energies = stride(from: 0, through: max(0,count-block), by: hop).map { start in
        (prefix[min(start+block,count)]-prefix[start]) / Double(min(block,count-start))
    }
    let absolute = energies.filter { -0.691 + 10*log10(max($0,1e-15)) > -70 }
    guard !absolute.isEmpty else { return -120 }
    let relative = absolute.reduce(0,+) / Double(absolute.count) * 0.1
    let gated = absolute.filter { $0 >= relative }
    return -0.691 + 10*log10(gated.reduce(0,+)/Double(gated.count))
}

func retimed(_ input: AVAudioPCMBuffer, rate: Float) throws -> AVAudioPCMBuffer {
    let engine = AVAudioEngine(), node = AVAudioPlayerNode(), stretch = AVAudioUnitTimePitch()
    stretch.rate = rate
    engine.attach(node); engine.attach(stretch)
    engine.connect(node, to: stretch, format: input.format)
    engine.connect(stretch, to: engine.mainMixerNode, format: input.format)
    try engine.enableManualRenderingMode(.offline, format: input.format, maximumFrameCount: 4096)
    let frames = AVAudioFrameCount(Double(input.frameLength) / Double(rate))
    let output = AVAudioPCMBuffer(pcmFormat: input.format, frameCapacity: frames)!
    let scratch = AVAudioPCMBuffer(pcmFormat: input.format, frameCapacity: 4096)!
    try engine.start(); node.scheduleBuffer(input); node.play()
    defer { node.stop(); engine.stop() }
    var written: AVAudioFrameCount = 0, stalls = 0
    while written < frames {
        let status = try engine.renderOffline(min(4096, frames-written), to: scratch)
        if status == .success && scratch.frameLength > 0 {
            for channel in 0..<Int(input.format.channelCount) {
                output.floatChannelData![channel].advanced(by: Int(written))
                    .update(from: scratch.floatChannelData![channel], count: Int(scratch.frameLength))
            }
            written += scratch.frameLength; stalls = 0
        } else {
            stalls += 1
            if stalls > 20 { throw CocoaError(.fileReadCorruptFile) }
        }
    }
    output.frameLength = written
    return output
}

func joining(_ first: AVAudioPCMBuffer, _ second: AVAudioPCMBuffer) -> AVAudioPCMBuffer {
    precondition(first.format == second.format)
    let overlap = min(AVAudioFrameCount(first.format.sampleRate*0.25), min(first.frameLength,second.frameLength)/4)
    let count = first.frameLength + second.frameLength - overlap
    let output = AVAudioPCMBuffer(pcmFormat: first.format, frameCapacity: count)!
    output.frameLength = count
    for channel in 0..<Int(first.format.channelCount) {
        let destination = output.floatChannelData![channel]
        destination.update(from: first.floatChannelData![channel], count: Int(first.frameLength))
        let start = Int(first.frameLength-overlap)
        for frame in 0..<Int(second.frameLength) {
            let value = second.floatChannelData![channel][frame]
            if frame < Int(overlap) {
                let phase = Double(frame)/Double(overlap-1)*Double.pi/2
                destination[start+frame] = destination[start+frame]*Float(cos(phase)) + value*Float(sin(phase))
            } else { destination[start+frame] = value }
        }
    }
    return output
}

// Offline mastering only. Original downloads remain in ignored work/, never loaded by the app.
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let working = root.appendingPathComponent("work/sleep-audio-cc0")
let output = root.appendingPathComponent("sleeptongshu/SleepAudio")
let input = working.appendingPathComponent("reviewed-sources.json")
var rows = try JSONSerialization.jsonObject(with: Data(contentsOf: input)) as! [[String: Any]]
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for index in rows.indices {
    let source = working.appendingPathComponent(rows[index]["sourceFile"] as! String)
    if !FileManager.default.fileExists(atPath: source.path) {
        if CommandLine.arguments.contains("--analyze-ready") || CommandLine.arguments.contains("--master-ready") { continue }
        fatalError("Missing source: \(source.lastPathComponent)")
    }
    let file = try AVAudioFile(forReading: source)
    let format = file.processingFormat
    let count = min(file.length, AVAudioFramePosition(format.sampleRate * 180))
    guard count > AVAudioFramePosition(format.sampleRate * 2),
          var buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)) else {
        fatalError("Recording is too short: \(source.lastPathComponent)")
    }
    try file.read(into: buffer, frameCount: AVAudioFrameCount(count))
    if let extras = rows[index]["additionalSources"] as? [[String:String]] {
        for extra in extras {
            let url = working.appendingPathComponent(extra["sourceFile"]!)
            let file = try AVAudioFile(forReading: url)
            let next = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
            try file.read(into: next)
            buffer = joining(buffer,next)
        }
    }
    if !CommandLine.arguments.contains("--analyze-ready") {
        // Clearly metered 90/100 BPM sources are slowed to 75 BPM without changing pitch.
        let rates: [Int: Float] = [3: 75.0/90, 5: 75.0/100, 6: 75.0/90, 9: 75.0/92]
        if let rate = rates[rows[index]["id"] as! Int] {
            buffer = try retimed(buffer, rate: rate)
            rows[index]["tempoProcessing"] = "原曲节拍估计后，保持音高减速至约75 BPM。"
        }
    }
    let frames = Int(buffer.frameLength), channels = Int(format.channelCount)
    if CommandLine.arguments.contains("--analyze-ready") {
        let hop = max(1, Int(format.sampleRate / 100))
        let envelope = stride(from: 0, to: frames-hop, by: hop).map { offset -> Double in
            var energy = 0.0
            for frame in offset..<(offset+hop) {
                for channel in 0..<channels { let s = Double(buffer.floatChannelData![channel][frame]); energy += s*s }
            }
            return sqrt(energy / Double(hop * channels))
        }
        try JSONSerialization.data(withJSONObject: envelope).write(to: working.appendingPathComponent("envelope-\(rows[index]["id"]!).json"))
        print("Analyzed", rows[index]["id"]!, Double(frames)/format.sampleRate)
        continue
    }
    let fade = min(Int(format.sampleRate * 2.5), frames / 5)
    let length = frames - fade
    let mastered = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length))!
    mastered.frameLength = AVAudioFrameCount(length)
    var sum = 0.0, peak = 0.0
    for channel in 0..<channels {
        let src = buffer.floatChannelData![channel], dest = mastered.floatChannelData![channel]
        // Two gentle low-pass stages reduce brittle treble without renaming textures.
        let cutoff = rows[index]["id"] as? Int == 15 ? 2800.0 : rows[index]["kind"] as? String == "nature" ? 4500.0 : 8000.0
        let alpha = 1 - exp(-2 * Double.pi * min(cutoff, format.sampleRate * 0.4) / format.sampleRate)
        var low = Double(src[0]), smooth = low
        for frame in 0..<frames {
            low += alpha * (Double(src[frame]) - low)
            smooth += alpha * (low - smooth)
            src[frame] = Float(smooth)
        }
        let mean = (0..<frames).reduce(0.0) { $0 + Double(src[$1]) } / Double(frames)
        for frame in 0..<length {
            var sample = Double(src[frame + fade]) - mean
            if frame >= length - fade {
                let offset = frame - (length - fade)
                let phase = Double(offset) / Double(fade - 1) * Double.pi / 2
                sample = sample * cos(phase) + (Double(src[offset]) - mean) * sin(phase)
            }
            guard sample.isFinite else { fatalError("Nonfinite audio") }
            dest[frame] = Float(sample)
            sum += sample * sample; peak = max(peak, abs(sample))
        }
    }
    let rms = sqrt(sum / Double(length * channels))
    guard rms > 0.00001 else { fatalError("Silent source") }
    // Gentle compression of isolated crackles/drops before matching loudness.
    let threshold = rms * (rows[index]["kind"] as? String == "nature" ? 3.5 : 5.0)
    peak = 0
    for channel in 0..<channels {
        for frame in 0..<length {
            let value = Double(mastered.floatChannelData![channel][frame])
            let magnitude = abs(value)
            let softened = magnitude > threshold ? threshold + threshold*0.5*tanh((magnitude-threshold)/(threshold*0.5)) : magnitude
            let sample = copysign(softened,value)
            mastered.floatChannelData![channel][frame] = Float(sample)
            peak = max(peak,abs(sample))
        }
    }
    let beforeLoudness = integratedLoudness(mastered)
    let gain = min(pow(10, (-25-beforeLoudness)/20), 0.45/peak)
    for channel in 0..<channels {
        for frame in 0..<length { mastered.floatChannelData![channel][frame] *= Float(gain) }
    }
    let destination = output.appendingPathComponent(rows[index]["file"] as! String)
    try? FileManager.default.removeItem(at: destination)
    do {
        let encoded = try AVAudioFile(forWriting: destination, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: channels, AVEncoderBitRateKey: 96000
        ])
        try encoded.write(from: mastered)
    }
    let duration = Double(length) / format.sampleRate
    rows[index]["duration"] = duration
    rows[index]["integratedLUFS"] = beforeLoudness + 20*log10(gain)
    rows[index]["changes"] = "原作节选；柔化高频、BS.1770门限响度平衡（目标-25 LUFS，峰值优先）、去直流偏置、循环交叉淡化、AAC转码。"
    rows[index]["sourceSHA256"] = SHA256.hash(data: try Data(contentsOf: source)).map { String(format: "%02x", $0) }.joined()
    rows[index]["sha256"] = SHA256.hash(data: try Data(contentsOf: destination)).map { String(format: "%02x", $0) }.joined()
    print("Mastered", rows[index]["id"]!, String(format: "%.1fs RMS %.4f peak %.3f", duration, rms * gain, peak * gain))
}
if !CommandLine.arguments.contains("--analyze-ready") {
    rows = rows.filter { $0["duration"] != nil }
    let data = try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    try data.write(to: root.appendingPathComponent("sleeptongshu/SleepAudioCatalog.json"), options: .atomic)
}
