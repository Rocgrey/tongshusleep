import Foundation

/// Small additive synthesizer. Notes wrap around the loop, including their release tails.
/// All scores, envelopes and spectra are original; no external audio assets are used.
enum GroveSoundRenderer {
    private enum Voice: Sendable {
        case piano, felt, harp, kalimba, musicBox, marimba, guitar, dulcimer
        case flute, strings, organ, glass, choir, vibes, celesta, pad, bowl, lowFlute

        var partials: [(Double, Double)] {
            switch self {
            case .piano: return [(1, 1), (2, 0.34), (3, 0.15), (4, 0.06)]
            case .felt: return [(1, 1), (2, 0.12), (3, 0.035)]
            case .harp: return [(1, 1), (2, 0.48), (3, 0.2), (4, 0.12)]
            case .kalimba: return [(1, 1), (2.76, 0.3), (5.4, 0.09)]
            case .musicBox: return [(1, 1), (2, 0.22), (4, 0.3), (6, 0.04)]
            case .marimba: return [(1, 1), (4, 0.2), (10, 0.025)]
            case .guitar: return [(1, 1), (2, 0.55), (3, 0.23), (4, 0.08)]
            case .dulcimer: return [(1, 0.8), (2, 0.5), (3.01, 0.3), (5.02, 0.08)]
            case .flute: return [(1, 1), (2, 0.08), (3, 0.025)]
            case .strings: return [(1, 0.65), (2, 0.4), (3, 0.24), (4, 0.16), (5, 0.07)]
            case .organ: return [(0.5, 0.4), (1, 0.8), (2, 0.45), (3, 0.12)]
            case .glass: return [(1, 1), (2.32, 0.32), (4.25, 0.1)]
            case .choir: return [(1, 0.5), (2, 0.35), (3, 0.55), (5, 0.18)]
            case .vibes: return [(1, 1), (4, 0.22), (7, 0.04)]
            case .celesta: return [(1, 1), (3, 0.25), (5, 0.16), (7, 0.03)]
            case .pad: return [(1, 0.8), (2, 0.22), (3, 0.17), (4, 0.07)]
            case .bowl: return [(1, 1), (2.71, 0.38), (4.92, 0.16), (7.13, 0.05)]
            case .lowFlute: return [(1, 1), (2, 0.04), (3, 0.14)]
            }
        }

        var attack: Double {
            switch self {
            case .strings, .choir, .pad: return 0.9
            case .flute, .lowFlute, .organ: return 0.3
            case .bowl: return 0.05
            default: return 0.012
            }
        }

        var decay: Double {
            switch self {
            case .strings, .choir, .pad, .organ, .flute, .lowFlute: return 0.25
            case .bowl, .glass, .vibes: return 2
            case .marimba, .kalimba: return 5
            default: return 3.4
            }
        }
    }

    private struct Score: Sendable {
        let voice: Voice
        let notes: [Int]
        let beats: [Double]
        let bass: [Int]
        let length: Double
    }

    // Each piece has its own register, motif, rhythm, harmony and instrument spectrum.
    private static let scores: [Score] = [
        Score(voice: .piano, notes: [64,67,72,71,67,64,62,67,65,64], beats: [0,1,2.5,4,5,6.5,8,10,12,14], bass: [48,45,53,55], length: 2.2),
        Score(voice: .felt, notes: [67,65,63,70,68,67,65,62], beats: [0,2,3.5,6,8,10.5,12,14.5], bass: [39,44,46,39], length: 3),
        Score(voice: .harp, notes: [62,66,69,74,78,74,69,66,64,69,76,69,66,62], beats: [0,0.75,1.5,2.5,4,5,6,7,8,9,10,12,13,14.5], bass: [38,47,43,45], length: 2),
        Score(voice: .kalimba, notes: [67,74,71,79,74,69,76,71,74,67,69,62], beats: [0,1.5,2,3.5,5,6,7.5,9,10,12,13.5,15], bass: [43,40,48,50], length: 1.7),
        Score(voice: .musicBox, notes: [81,85,88,85,83,80,76,81], beats: [0,2,4,5.5,8,10,12,14], bass: [45,42,50,52], length: 3),
        Score(voice: .marimba, notes: [65,69,72,69,67,64,60,64,67,65,62,60], beats: [0,1,2,3,5,6,7,8,10,12,13,14.5], bass: [41,46,48,41], length: 1.5),
        Score(voice: .guitar, notes: [52,59,64,67,59,64,54,62,66,59,63,66], beats: [0,0.75,2,3,4.75,6,8,9.5,11,12,13.5,15], bass: [40,36,38,47], length: 2.5),
        Score(voice: .dulcimer, notes: [69,74,77,76,69,72,65,69,74,72], beats: [0,0.5,2.5,4,5.5,7,8.5,10,12,14], bass: [38,46,41,45], length: 2.7),
        Score(voice: .flute, notes: [79,76,74,71,74,69], beats: [0,3,5,8,11,14], bass: [43,48,40,50], length: 3.5),
        Score(voice: .strings, notes: [62,65,69,67,65,60], beats: [0,3,6,8,11,14], bass: [46,43,39,41], length: 5),
        Score(voice: .organ, notes: [57,60,65,64,60,58,57], beats: [0,2.5,5,7,9,12,14], bass: [29,34,36,29], length: 3.8),
        Score(voice: .glass, notes: [88,83,80,78,85,80,76], beats: [0,1.75,4.5,7,9.5,12,14.75], bass: [40,49,45,47], length: 4),
        Score(voice: .choir, notes: [64,69,72,71,67], beats: [0,3.5,7,10,13], bass: [45,41,48,43], length: 5.5),
        Score(voice: .vibes, notes: [73,68,65,70,77,75,68,65,61], beats: [0,1.5,3,5,6.5,8,10.5,12.5,14.5], bass: [37,46,42,44], length: 3.2),
        Score(voice: .celesta, notes: [83,66,78,71,86,75,78,66,83,71], beats: [0,1,3,4.5,6,8,9.5,11,12.5,14], bass: [47,44,40,42], length: 2.4),
        Score(voice: .pad, notes: [55,62,63,58,60], beats: [0,3,6.5,10,13], bass: [36,44,41,43], length: 6),
        Score(voice: .bowl, notes: [50,62,57,50], beats: [0,4.5,9,13], bass: [38,38,45,38], length: 7),
        Score(voice: .lowFlute, notes: [51,58,60,55,58,63,55], beats: [0,2.5,5,7.5,10,12,14.5], bass: [39,44,48,46], length: 3.7)
    ]

    // The injectable probe makes mid-render cancellation deterministic in audio tests.
    // Production uses the detached player's Task cancellation flag every 4096 frames.
    static func render(id: Int, rate: Int, seconds: Int,
                       isCancelled: () -> Bool = { Task.isCancelled }) -> [Float] {
        // Validate before multiplying or allocating, including malformed calls from outside the UI.
        guard !isCancelled(), (0..<24).contains(id), rate > 0, rate <= 192000, seconds > 0, seconds <= 120,
              rate <= 5_760_000 / seconds else { return [] }
        var pcm = [Float](repeating: 0, count: rate * seconds)
        if id < scores.count {
            guard music(scores[id], id: id, rate: rate, pcm: &pcm, isCancelled: isCancelled) else { return [] }
        } else {
            guard texture(id: id, rate: rate, pcm: &pcm, isCancelled: isCancelled) else { return [] }
        }
        guard finish(&pcm, rate: rate, isCancelled: isCancelled), !isCancelled() else { return [] }
        return pcm
    }

    private static func music(_ score: Score, id: Int, rate: Int, pcm: inout [Float],
                              isCancelled: () -> Bool) -> Bool {
        let beat = Double(pcm.count) / Double(rate) / 16
        for (index, midi) in score.notes.enumerated() {
            let velocity = index % 3 == 0 ? 0.85 : 0.67
            guard note(midi: midi, voice: score.voice, start: score.beats[index] * beat,
                       duration: score.length * beat, gain: velocity, rate: rate, pcm: &pcm,
                       isCancelled: isCancelled) else { return false }
            // A quiet delayed answer is part of the arrangement, with its release also wrapped.
            if [2, 7, 11, 14].contains(id) {
                guard note(midi: midi, voice: score.voice, start: (score.beats[index] + 0.65) * beat,
                           duration: score.length * beat, gain: 0.16, rate: rate, pcm: &pcm,
                           isCancelled: isCancelled) else { return false }
            }
        }
        for (index, root) in score.bass.enumerated() {
            let backing: Voice = id == 10 ? .organ : id == 16 ? .bowl : .pad
            guard note(midi: root, voice: backing, start: Double(index * 4) * beat,
                       duration: 5 * beat, gain: 0.28, rate: rate, pcm: &pcm,
                       isCancelled: isCancelled) else { return false }
            if [1, 8, 9, 12, 15].contains(id) {
                guard note(midi: root + 7, voice: .strings, start: (Double(index * 4) + 0.4) * beat,
                           duration: 4.5 * beat, gain: 0.12, rate: rate, pcm: &pcm,
                           isCancelled: isCancelled) else { return false }
            }
        }
        return true
    }

    private static func note(midi: Int, voice: Voice, start: Double, duration: Double,
                             gain: Double, rate: Int, pcm: inout [Float],
                             isCancelled: () -> Bool) -> Bool {
        guard !isCancelled() else { return false }
        let frequency = 440 * pow(2, Double(midi - 69) / 12)
        let frames = max(2, Int(duration * Double(rate)))
        let offset = Int(start * Double(rate)) % pcm.count
        let attack = min(voice.attack, duration * 0.18)
        let release = min(duration * 0.3, 0.8)
        let tremolo = voice == .vibes ? 0.12 : voice == .choir ? 0.035 : 0
        // Share the envelope across partials; slow voices otherwise repeat this work 5x.
        var envelope = [Float](repeating: 0, count: frames)
        for frame in 0..<frames {
            if frame & 4095 == 0, isCancelled() { return false }
            let time = Double(frame) / Double(rate)
            let rise = min(1, time / attack)
            let fall = min(1, max(0, (duration - time) / release))
            // Cubic edges have zero slope, including wrapped note tails.
            let edge = rise * rise * (3 - 2 * rise) * fall * fall * (3 - 2 * fall)
            let modulation = tremolo == 0 ? 1 : 1 - tremolo + tremolo * cos(2 * .pi * 4 * time)
            envelope[frame] = Float(gain * edge * modulation)
        }
        // Keep exclusive array access outside the sample loop, including Debug builds.
        return pcm.withUnsafeMutableBufferPointer { buffer in
            envelope.withUnsafeBufferPointer { shape -> Bool in
                let output = buffer.baseAddress!, contour = shape.baseAddress!
                for (ratio, amplitude) in voice.partials where frequency * ratio < Double(rate) * 0.44 {
                    // Oscillator recurrence avoids millions of trigonometric calls per render.
                    let step = 2 * Double.pi * frequency * ratio / Double(rate)
                    let sineStep = sin(step), cosineStep = cos(step)
                    var sine = 0.0, cosine = 1.0
                    let damping = exp(-voice.decay * (1 + ratio * 0.06) / Double(frames))
                    var decay = 1.0
                    var position = offset
                    for frame in 0..<frames {
                        if frame & 4095 == 0, isCancelled() { return false }
                        output[position] += Float(sine * amplitude * decay) * contour[frame]
                        position += 1
                        if position == buffer.count { position = 0 }
                        let next = sine * cosineStep + cosine * sineStep
                        cosine = cosine * cosineStep - sine * sineStep
                        sine = next
                        decay *= damping
                    }
                }
                return true
            }
        }
    }

    private static func texture(id: Int, rate: Int, pcm: inout [Float],
                                isCancelled: () -> Bool) -> Bool {
        var seed = UInt64(id + 1) &* 0x123456789
        for index in pcm.indices {
            if index & 4095 == 0, isCancelled() { return false }
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            pcm[index] = Float(Double(seed >> 40) / Double(1 << 24) * 2 - 1)
        }
        let source = pcm
        var low = 0.0, mid = 0.0, deep = 0.0
        var pink = [Double](repeating: 0, count: 7)
        let lowAlpha = 1 - exp(-2 * .pi * 180 / Double(rate))
        let midAlpha = 1 - exp(-2 * .pi * 1800 / Double(rate))
        let deepAlpha = 1 - exp(-2 * .pi * 45 / Double(rate))
        // Two passes settle filter state on this same periodic source, including short loops.
        for pass in 0..<2 {
            for index in pcm.indices {
                if index & 4095 == 0, isCancelled() { return false }
                let white = Double(source[index])
                low += lowAlpha * (white - low)
                mid += midAlpha * (white - mid)
                deep += deepAlpha * (white - deep)
                guard pass == 1 else { continue }
                let phase = 2 * Double.pi * Double(index) / Double(pcm.count)
                switch id {
                case 18:
                    let curtain = 0.85 + 0.15 * sin(phase * 7)
                    pcm[index] = Float((mid * 0.9 - low * 0.5 + white * 0.04) * curtain)
                case 19:
                    let swell = pow((1 - cos(phase * 3)) / 2, 2)
                    let wave = low * (0.45 + 1.4 * swell) + (white - mid) * 0.035 * swell
                    pcm[index] = Float(tanh(wave * 4) / 4)
                case 20: pcm[index] = Float((mid - low) * 0.15 + low * 0.6)
                case 21:
                    let wind = low * (0.5 + 0.3 * sin(phase * 2)) + deep * 0.8
                    pcm[index] = Float(tanh(wind * 4) / 4)
                case 22:
                    // Paul Kellet's pink filter: approximately -3dB/octave, followed by
                    // gentle treble reduction. Reset/settle on the periodic source above.
                    pink[0] = 0.99886 * pink[0] + white * 0.0555179
                    pink[1] = 0.99332 * pink[1] + white * 0.0750759
                    pink[2] = 0.96900 * pink[2] + white * 0.1538520
                    pink[3] = 0.86650 * pink[3] + white * 0.3104856
                    pink[4] = 0.55000 * pink[4] + white * 0.5329522
                    pink[5] = -0.7616 * pink[5] - white * 0.0168980
                    let colored = pink.reduce(0, +) + white * 0.5362
                    pink[6] = white * 0.115926
                    pcm[index] = Float(colored * 0.08 + mid * 0.12)
                default: pcm[index] = Float(deep * 2)
                }
            }
        }
        let duration = Double(pcm.count) / Double(rate)
        if id == 18 || id == 20 {
            let drops = id == 18 ? 19 : 43
            for index in 0..<drops {
                let position = (Double(index) + Double((index * 7) % 11) / 13) / Double(drops)
                guard note(midi: (id == 18 ? 76 : 64) + (index * 7) % 24, voice: .glass,
                           start: position * duration, duration: id == 18 ? 0.14 : 0.28,
                           gain: id == 18 ? 0.045 : 0.25, rate: rate, pcm: &pcm,
                           isCancelled: isCancelled) else { return false }
            }
        } else if id == 21 {
            guard note(midi: 62, voice: .flute, start: duration * 0.1, duration: duration * 0.6,
                       gain: 0.025, rate: rate, pcm: &pcm,
                       isCancelled: isCancelled) else { return false }
        }
        return true
    }

    private static func finish(_ pcm: inout [Float], rate: Int, isCancelled: () -> Bool) -> Bool {
        // A local cubic correction joins the values without fading the loop to silence.
        // Musical release tails remain audible across the join; noise has no boundary click.
        let join = min(max(2, rate / 100), pcm.count / 4)
        if join >= 2 {
            let last = pcm.count - 1
            let delta = Double(pcm[0] - pcm[last])
            for index in 0..<join {
                let x = Double(index) / Double(join - 1)
                let value = (-2 * x * x * x + 3 * x * x) * delta
                pcm[last - join + 1 + index] += Float(value)
            }
            pcm[last] = pcm[0]
            // Match the adjacent slopes locally; extending a noise slope over the whole
            // correction window would create an artificial transient and destroy headroom.
            pcm[last - 1] = pcm[0] - (pcm[1] - pcm[0])
        } else if pcm.count > 1 {
            pcm[pcm.count - 1] = pcm[0]
        }
        var sum = 0.0
        for index in pcm.indices {
            if index & 4095 == 0, isCancelled() { return false }
            sum += Double(pcm[index])
        }
        let mean = sum / Double(pcm.count)
        var energy = 0.0, peak = 0.0
        for index in pcm.indices {
            if index & 4095 == 0, isCancelled() { return false }
            let value = Double(pcm[index]) - mean
            pcm[index] = Float(value)
            energy += value * value
            peak = max(peak, abs(value))
        }
        guard peak > 0 else { return true }
        let rms = sqrt(energy / Double(pcm.count))
        let gain = min(0.15 / rms, 0.7 / peak)
        for index in pcm.indices {
            if index & 4095 == 0, isCancelled() { return false }
            pcm[index] *= Float(gain)
        }
        return true
    }
}
