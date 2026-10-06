// Synthesises WTFU's alarm tones as 24 s mono .caf files (AlarmKit plays bundled sounds by file name).
// Usage: swift scripts/render-tones.swift <output-directory>
import AVFoundation

let rate = 44_100.0
let seconds = 24.0
let frames = Int(rate * seconds)
let out = URL(fileURLWithPath: CommandLine.arguments[1])

/// Envelope for a note that starts at `t0` and lasts `length`, with short fades to avoid clicks.
func gate(_ t: Double, _ t0: Double, _ length: Double, fade: Double = 0.005) -> Double {
    let x = t - t0
    guard x >= 0, x < length else { return 0 }
    return min(1, x / fade, (length - x) / fade)
}

let tones: [String: (Double) -> Double] = [
    // Classic digital alarm: four quick 2 kHz beeps, once a second.
    "Beeper": { t in
        let inCycle = t.truncatingRemainder(dividingBy: 1)
        let env = (0..<4).reduce(0.0) { $0 + gate(inCycle, Double($1) * 0.14, 0.08) }
        return env * sin(2 * .pi * 2000 * t)
    },
    // Harsh two-note buzz.
    "Klaxon": { t in
        let cycle = t.truncatingRemainder(dividingBy: 0.6)
        let f = cycle < 0.3 ? 440.0 : 554.0
        let square = sin(2 * .pi * f * t) > 0 ? 1.0 : -1.0
        return 0.55 * square * gate(cycle.truncatingRemainder(dividingBy: 0.3), 0, 0.26)
    },
    // Rising and falling siren.
    "Siren": { t in
        let period = 1.6
        // Integrate frequency for a click-free sweep.
        let base = 650.0, span = 650.0
        let cycles = floor(t / period)
        let p = t.truncatingRemainder(dividingBy: period)
        let half = period / 2
        let integral = p < half
            ? base * p + span * p * p / (2 * half)
            : base * p + span * (half / 2 + (p - half) - (p - half) * (p - half) / (2 * half))
        let perPeriod = base * period + span * half
        return 0.8 * sin(2 * .pi * (cycles * perPeriod + integral))
    },
    // Bright bell arpeggio, C6 E6 G6 C7, every 2 s.
    "Chimes": { t in
        let notes = [1046.5, 1318.5, 1568.0, 2093.0]
        let cycle = t.truncatingRemainder(dividingBy: 2)
        return notes.enumerated().reduce(0.0) { sum, item in
            let start = Double(item.offset) * 0.22
            guard cycle >= start else { return sum }
            let x = cycle - start
            let partials = sin(2 * .pi * item.element * x) + 0.4 * sin(2 * .pi * item.element * 2.76 * x)
            return sum + 0.35 * exp(-3.2 * x) * partials * min(1, x / 0.003)
        }
    },
    // Beeps that speed up and get louder over the 24 s.
    "Rise": { t in
        let progress = t / seconds
        let interval = 0.9 - 0.65 * progress
        let cycle = t.truncatingRemainder(dividingBy: interval)
        return (0.35 + 0.6 * progress) * gate(cycle, 0, interval * 0.45) * sin(2 * .pi * (880 + 440 * progress) * t)
    },
]

let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)!
for (name, wave) in tones {
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))!
    buffer.frameLength = AVAudioFrameCount(frames)
    let samples = buffer.floatChannelData![0]
    var peak = 0.0
    for i in 0..<frames {
        let value = wave(Double(i) / rate)
        samples[i] = Float(value)
        peak = max(peak, abs(value))
    }
    let gain = peak > 0 ? 0.85 / peak : 1
    for i in 0..<frames { samples[i] *= Float(gain) }
    let url = out.appendingPathComponent("\(name).caf")
    try? FileManager.default.removeItem(at: url)
    let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
                                   AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
    let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    try file.write(from: buffer)
    print("wrote \(url.lastPathComponent)")
}
