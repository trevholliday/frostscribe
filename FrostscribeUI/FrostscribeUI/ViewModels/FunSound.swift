import AppKit
import FrostscribeCore

/// Opt-in gag. Synthesized here so the app doesn't ship someone else's recording.
@MainActor
enum FunSound {
    private static var current: NSSound?

    static func playIfEnabled() {
        guard ((try? ConfigManager().load())?.funMode) == true else { return }
        guard let sound = NSSound(data: vomitWAV()) else { return }
        current?.stop()
        current = sound
        sound.play()
    }
}

// MARK: - Synthesis

private let vomitSampleRate = 22_050

private func vomitWAV() -> Data {
    let count = Int(1.7 * Double(vomitSampleRate))
    var rng = SplitMix64(state: 0xF7057C1B)
    var brown = 0.0
    var groanPhase = 0.0
    var gurglePhase = 0.0
    var samples = [Int16]()
    samples.reserveCapacity(count)

    for i in 0..<count {
        let t = Double(i) / Double(vomitSampleRate)
        let noise = rng.nextSigned()
        brown = brown * 0.965 + noise * 0.035

        let heave = gaussian(t, center: 0.18, width: 0.055) * 0.55
            + gaussian(t, center: 0.40, width: 0.06) * 0.8
            + gaussian(t, center: 0.64, width: 0.065) * 0.95
        let release = releaseEnvelope(t)
        let env = heave + release

        let groanHz = t < 0.75 ? 150.0 : 150 - 100 * min((t - 0.75) / 0.7, 1)
        groanPhase += groanHz / Double(vomitSampleRate)
        let groan = sin(2 * .pi * groanPhase) * (0.22 + 0.35 * release)

        let gurgleHz = t < 0.75 ? 9.0 : 14 - 8 * min((t - 0.75) / 0.8, 1)
        gurglePhase += gurgleHz / Double(vomitSampleRate)
        let wet = 0.45 + 0.55 * sin(2 * .pi * gurglePhase)

        let splat = splatBurst(t, noise: noise)
        var sample = ((brown * 1.6 + noise * 0.12) * wet + groan) * env + splat
        let edge = min(min(t / 0.01, (1.7 - t) / 0.02), 1)
        sample = max(-1, min(1, sample * edge * 0.9))
        samples.append(Int16(sample * 32_000))
    }
    return wavData(samples, sampleRate: vomitSampleRate)
}

private func gaussian(_ t: Double, center: Double, width: Double) -> Double {
    let x = (t - center) / width
    return exp(-x * x)
}

private func releaseEnvelope(_ t: Double) -> Double {
    guard t > 0.78, t < 1.62 else { return 0 }
    let u = (t - 0.78) / 0.84
    let attack = min(u / 0.06, 1)
    let decay = exp(-3.4 * max(u - 0.06, 0))
    return attack * decay
}

private func splatBurst(_ t: Double, noise: Double) -> Double {
    let hits: [(Double, Double)] = [(0.86, 0.018), (1.02, 0.028), (1.18, 0.04)]
    var sum = 0.0
    for (at, spread) in hits {
        let d = t - at
        guard d >= 0, d < spread * 4 else { continue }
        sum += noise * exp(-d / spread) * 0.7
    }
    return sum
}

private func wavData(_ samples: [Int16], sampleRate: Int) -> Data {
    let dataBytes = samples.count * 2
    var data = Data()
    data.append(contentsOf: "RIFF".utf8)
    data.appendLE(UInt32(36 + dataBytes))
    data.append(contentsOf: "WAVE".utf8)
    data.append(contentsOf: "fmt ".utf8)
    data.appendLE(UInt32(16))
    data.appendLE(UInt16(1))
    data.appendLE(UInt16(1))
    data.appendLE(UInt32(sampleRate))
    data.appendLE(UInt32(sampleRate * 2))
    data.appendLE(UInt16(2))
    data.appendLE(UInt16(16))
    data.append(contentsOf: "data".utf8)
    data.appendLE(UInt32(dataBytes))
    for sample in samples {
        data.appendLE(sample)
    }
    return data
}

private struct SplitMix64 {
    var state: UInt64

    mutating func nextSigned() -> Double {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z = z ^ (z >> 31)
        let unit = Double(z >> 11) / Double(1 << 53)
        return unit * 2 - 1
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }
}
