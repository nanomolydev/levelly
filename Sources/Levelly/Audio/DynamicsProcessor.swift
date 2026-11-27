import Foundation

/// Per-app "evening out" processor: brings quiet passages up towards a
/// comfortable target loudness, and clamps sudden loud peaks (jump scares,
/// explosions) back down, instead of letting them blast through at full
/// volume. Two independent stages sharing one envelope follower:
///
///  1. A slow AGC (automatic gain control) that nudges the average level
///     towards `targetDB` over a few hundred ms — this is what normalizes
///     quiet dialogue.
///  2. A fast limiter that clamps anything poking above `ceilingDB`
///     quickly, so transient spikes don't blow out your ears, with a
///     slower release so it doesn't pump audibly.
///
/// This runs on the realtime audio IO thread: no allocations, no locks.
final class DynamicsProcessor {
    /// Target average loudness, in dBFS, that quiet material gets lifted towards.
    var targetDB: Float = -20
    /// Hard ceiling, in dBFS, that peaks get pulled back under.
    var ceilingDB: Float = -6
    /// How strongly quiet passages get lifted (0 = off, 1 = fully to target).
    var agcStrength: Float = 0.8

    private var sampleRate: Double = 48000
    private var envelopeDB: Float = -60
    private var gainDB: Float = 0

    // Coefficients, recomputed if sample rate changes.
    private var agcAttackCoeff: Float = 0
    private var agcReleaseCoeff: Float = 0
    private var limiterAttackCoeff: Float = 0
    private var limiterReleaseCoeff: Float = 0

    init(sampleRate: Double = 48000) {
        configure(sampleRate: sampleRate)
    }

    func configure(sampleRate: Double) {
        self.sampleRate = sampleRate
        agcAttackCoeff = Self.coefficient(forMilliseconds: 50, sampleRate: sampleRate)
        agcReleaseCoeff = Self.coefficient(forMilliseconds: 400, sampleRate: sampleRate)
        limiterAttackCoeff = Self.coefficient(forMilliseconds: 3, sampleRate: sampleRate)
        limiterReleaseCoeff = Self.coefficient(forMilliseconds: 120, sampleRate: sampleRate)
    }

    private static func coefficient(forMilliseconds ms: Float, sampleRate: Double) -> Float {
        guard ms > 0 else { return 0 }
        return exp(-1.0 / (ms / 1000 * Float(sampleRate)))
    }

    /// Processes an interleaved buffer in place. `channelCount` is typically 2.
    func process(_ buffer: UnsafeMutablePointer<Float>, frameCount: Int, channelCount: Int) {
        guard frameCount > 0, channelCount > 0 else { return }

        for frame in 0..<frameCount {
            // Peak of this frame across channels for the envelope follower.
            var peak: Float = 0
            let base = frame * channelCount
            for ch in 0..<channelCount {
                peak = max(peak, abs(buffer[base + ch]))
            }
            let levelDB = peak > 0.00001 ? 20 * log10(peak) : -100

            // Envelope follower: fast-ish attack, slower release, shared by both stages.
            let followerCoeff = levelDB > envelopeDB ? limiterAttackCoeff : agcReleaseCoeff
            envelopeDB = followerCoeff * envelopeDB + (1 - followerCoeff) * levelDB

            // --- AGC: lift quiet passages toward targetDB. ---
            let agcErrorDB = targetDB - envelopeDB
            // Only lift (positive error); never push already-loud material up further here
            // (the limiter below handles pulling loud peaks down).
            let agcGainDB = max(0, agcErrorDB) * agcStrength

            // --- Limiter: pull anything above ceiling back down. ---
            let overshootDB = (envelopeDB + agcGainDB) - ceilingDB
            let limiterGainDB = overshootDB > 0 ? -overshootDB : 0

            let targetTotalGainDB = agcGainDB + limiterGainDB
            let smoothingCoeff = targetTotalGainDB < gainDB ? limiterAttackCoeff : agcAttackCoeff
            gainDB = smoothingCoeff * gainDB + (1 - smoothingCoeff) * targetTotalGainDB

            let linearGain = pow(10, gainDB / 20)
            for ch in 0..<channelCount {
                let idx = base + ch
                buffer[idx] = max(-1, min(1, buffer[idx] * linearGain))
            }
        }
    }

    func reset() {
        envelopeDB = -60
        gainDB = 0
    }
}
