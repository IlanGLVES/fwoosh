// Fabrique les bruitages : swift Support/sounds.swift <dossier>
import Foundation
let out = CommandLine.arguments[1], rate = 44_100.0

/// Note boisée, façon marimba.
func note(_ f: Double, at start: Double, decay: Double = 0.16, gain: Double = 1) -> (Double) -> Double {
    { t in
        let x = t - start
        guard x >= 0 else { return 0 }
        let attack = min(1, x / 0.004)
        return gain * attack * (sin(2 * .pi * f * x) * exp(-x / decay) + 0.22 * sin(2 * .pi * f * 4 * x) * exp(-x / (decay * 0.3)))
    }
}
/// Glissé d'une fréquence à une autre.
func sweep(_ a: Double, _ b: Double, length: Double, gain: Double = 1) -> (Double) -> Double {
    { t in
        guard t < length else { return 0 }
        let k = log(b / a) / length
        let phase = 2 * .pi * a * (exp(k * t) - 1) / k
        return gain * sin(.pi * t / length) * (sin(phase) + 0.15 * sin(2 * phase))
    }
}
let sounds: [(String, Double, [(Double) -> Double])] = [
    // Analyse finie : deux notes qui montent.
    ("analyse", 0.8, [note(659.3, at: 0), note(987.8, at: 0.1, decay: 0.2)]),
    // Corbeille : ça glisse vers le bas, puis « toc ».
    ("corbeille", 0.55, [sweep(950, 190, length: 0.2, gain: 0.8), note(196, at: 0.18, decay: 0.07)]),
    // Annuler : le même trajet à l'envers.
    ("annuler", 0.6, [sweep(220, 800, length: 0.17, gain: 0.7), note(784, at: 0.15, decay: 0.12, gain: 0.8)]),
    // Échec : deux notes basses et douces.
    ("echec", 0.6, [note(246.9, at: 0, decay: 0.1), note(196, at: 0.13, decay: 0.14)]),
]
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (name, length, layers) in sounds {
    let count = Int(length * rate)
    var wave = (0..<count).map { i -> Double in
        let t = Double(i) / rate
        return layers.reduce(0) { $0 + $1(t) } * min(1, (length - t) / 0.05)
    }
    let peak = wave.map(abs).max() ?? 1
    wave = wave.map { $0 / peak * 0.6 }
    var data = Data()
    func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    data.append(Data("RIFF".utf8)); put(UInt32(36 + count * 2)); data.append(Data("WAVEfmt ".utf8))
    put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate) * 2); put(UInt16(2)); put(UInt16(16))
    data.append(Data("data".utf8)); put(UInt32(count * 2))
    for v in wave { put(Int16(v * 32_767)) }
    try data.write(to: URL(fileURLWithPath: "\(out)/\(name).wav"))
}
