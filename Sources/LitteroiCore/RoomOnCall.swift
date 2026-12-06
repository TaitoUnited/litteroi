import Accelerate
import Foundation

/// A room that is on the call through another device, such as a speakerphone on a colleague's
/// computer, while the user's Mac is in the same call, as on 3.12.2026. The call track then holds
/// the room after the network delay, and the far end, so the mic adds only the room a second time
/// and the far end as the room's speaker played it. A call app never returns a voice to the Mac it
/// came from, so at a desk the tracks share only what the Mac's speakers played, the mic after the
/// call.
struct RoomOnCall {
    /// Levels are compared in frames of 20 ms, which tells the call after the mic from the mic
    /// after the call, and in blocks of 30 s, since the network delay moves: on 3.12.2026 from
    /// 0.34 s to 0.5 s.
    static let frame = 320
    static let block = 1_500
    /// A level is its dB over a floor of -60 dB, less its mean over this many frames either side,
    /// which leaves the rise and fall of syllables.
    static let around = 50
    /// The room comes back 0.1 s to 2 s after the mic heard it, in frames. A block whose levels
    /// match best up to 2.5 s the other way holds an echo: the recorders start up to 2 s apart.
    static let soonest = 5
    static let latest = 100
    static let echo = 125
    /// A block returns the room when its levels correlate this well with the call after the mic.
    /// Of the 13 blocks of 3.12.2026, 7 did by 0.40 to 0.84; of the 299 blocks of the four other
    /// calls whose audio was on the Mac on 6.12.2026, none by more than 0.28.
    static let alike: Float = 0.4
    /// Levels that move by less than this many dB, as on a silent track, correlate with nothing.
    static let flat: Float = 1
    /// The room is on the call when one block in this many returns it, and two at least.
    static let share = 5
    /// The mic's speech is its 100 ms within this many dB of its loudest, the 99th percentile.
    static let near: Float = 15
    /// The mic can go when the call holds sound for this share of its speech. On 3.12.2026 it did
    /// for 88 %, and for 15 % to 18 % in the three other calls where the user spoke, which they
    /// do while the call is quiet.
    static let covered: Float = 0.7

    var blocks = 0
    /// The blocks in which the call repeats the mic, and by how many seconds it follows.
    var returning = 0
    var lag: Float = 0
    /// The share of the mic's speech for which the call holds sound that long after it.
    var coverage: Float = 0

    var found: Bool {
        returning >= 2 && returning * Self.share >= blocks && coverage >= Self.covered
    }

    init(mic: [Float], call: [Float]) {
        let micLevels = Self.envelope(mic)
        let callLevels = Self.envelope(call)
        var lags: [Int] = []
        for start in stride(from: 0, to: min(micLevels.count, callLevels.count) - Self.block + 1, by: Self.block) {
            blocks += 1
            let best = (-Self.echo...Self.latest)
                .map { (lag: $0, correlation: Self.correlation(micLevels, callLevels, from: start, lag: $0)) }
                .max { $0.correlation < $1.correlation }!
            if best.correlation >= Self.alike, best.lag >= Self.soonest {
                lags.append(best.lag)
            }
        }
        guard !lags.isEmpty else { return }
        returning = lags.count
        let median = lags.sorted()[lags.count / 2]
        lag = Float(median * Self.frame) / 16_000
        coverage = Self.coverage(mic: mic, call: call, lag: (median * Self.frame + RoomMeeting.frame / 2) / RoomMeeting.frame)
    }

    /// What the transcript says of the meeting under its title.
    var note: String {
        "Huone puhelussa: mikrofoniin puhuttu kuuluu noin "
            + String(format: "%.1f", lag).replacingOccurrences(of: ".", with: ",")
            + " s myöhemmin uudestaan puhelun raidalla. Näin on \(returning * 100 / max(blocks, 1)) %:ssa nauhoituksen puolen "
            + "minuutin jaksoista, ja mikrofonin puheesta \(Int((coverage * 100).rounded())) %:n kohdalla puhelun raidalla on "
            + "ääntä. Huone oli siis mukana puhelussa toisen laitteen, esimerkiksi kaiutinpuhelimen, kautta. Litteraatti on "
            + "siksi tehty puhelun raidalta, ja mikrofonin raita on jätetty pois. Käyttäjän oma ääni on puhelun puhujien "
            + "joukossa, eikä sitä ole nimetty."
    }

    static func envelope(_ audio: [Float]) -> [Float] {
        let levels = audio.withUnsafeBufferPointer { samples in
            stride(from: 0, to: samples.count - frame + 1, by: frame).map {
                20 * log10(vDSP.rootMeanSquare(UnsafeBufferPointer(rebasing: samples[$0..<$0 + frame])) + 0.001)
            }
        }
        var sums = [Double](repeating: 0, count: levels.count + 1)
        for index in levels.indices {
            sums[index + 1] = sums[index] + Double(levels[index])
        }
        return levels.indices.map { index in
            let first = max(0, index - around)
            let last = min(levels.count, index + around + 1)
            return levels[index] - Float((sums[last] - sums[first]) / Double(last - first))
        }
    }

    /// The correlation of the mic's levels over the block that starts at `start` with the call's
    /// `lag` frames later.
    static func correlation(_ mic: [Float], _ call: [Float], from start: Int, lag: Int) -> Float {
        let first = max(start, -lag)
        let last = min(start + block, min(mic.count, call.count - lag))
        guard last - first > block / 2 else { return 0 }
        return mic.withUnsafeBufferPointer { mic in
            call.withUnsafeBufferPointer { call in
                let heard = UnsafeBufferPointer(rebasing: mic[first..<last])
                let played = UnsafeBufferPointer(rebasing: call[first + lag..<last + lag])
                let least = flat * flat * Float(last - first)
                return vDSP.dot(heard, played)
                    / (max(vDSP.sumOfSquares(heard), least) * max(vDSP.sumOfSquares(played), least)).squareRoot()
            }
        }
    }

    /// `lag` is in the 100 ms of `RoomMeeting.levels`.
    static func coverage(mic: [Float], call: [Float], lag: Int) -> Float {
        let micLevels = RoomMeeting.levels(mic)
        let callLoud = RoomMeeting.levels(call).map { $0 > RoomMeeting.loud }
        guard !micLevels.isEmpty else { return 0 }
        let speech = micLevels.sorted()[micLevels.count * 99 / 100] / pow(10, near / 20)
        var spoken = 0
        var held = 0
        for index in micLevels.indices where micLevels[index] >= speech {
            spoken += 1
            if (index + lag - 1...index + lag + 1).contains(where: { callLoud.indices.contains($0) && callLoud[$0] }) {
                held += 1
            }
        }
        return Float(held) / Float(spoken)
    }
}
