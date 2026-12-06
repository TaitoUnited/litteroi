import Accelerate
import Foundation
import Testing
@testable import LitteroiCore

private let second = 16_000

private struct Random {
    var state: UInt64
    mutating func next() -> Float {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Float(state >> 40) / Float(1 << 24)
    }
}

/// Noise in syllable-long bursts of random loudness. `voice` sets when the bursts come and how
/// loud they are and `carrier` the noise in them: a voice that reaches the call through another
/// microphone and a codec keeps the first and not the second.
private func speechLike(seconds: Int, voice: UInt64, carrier: UInt64) -> [Float] {
    var bursts = Random(state: voice)
    var noise = Random(state: carrier)
    var audio: [Float] = []
    while audio.count < seconds * second {
        let loudness = bursts.next() < 0.3 ? 0 : 0.05 + 0.25 * bursts.next()
        for _ in 0..<1_600 + Int(bursts.next() * 4_800) {
            audio.append(loudness * (noise.next() * 2 - 1))
        }
    }
    return Array(audio.prefix(seconds * second))
}

/// `audio` at `gain`, silent outside the turns, given in seconds, and `delay` samples late.
private func heard(_ audio: [Float], in turns: [Range<Int>], gain: Float = 1, delay: Int = 0) -> [Float] {
    var spoken = [Float](repeating: 0, count: audio.count)
    for turn in turns {
        for index in turn.lowerBound * second..<turn.upperBound * second {
            spoken[index] = gain * audio[index]
        }
    }
    return Array(([Float](repeating: 0, count: delay) + spoken).prefix(audio.count))
}

@Test func findsTheRoomOnTheCallWhenTheCallRepeatsTheMicLater() {
    let roomTurns = [0..<60, 90..<120]
    let farEnd = heard(speechLike(seconds: 120, voice: 4, carrier: 5), in: [60..<90])
    // The room reaches the call 0.4 s late, and the mic hears the far end from the room's speaker.
    let mic = vDSP.add(
        heard(speechLike(seconds: 120, voice: 1, carrier: 2), in: roomTurns, gain: 0.2),
        heard(farEnd, in: [0..<120], gain: 0.05, delay: 1_600)
    )
    let call = vDSP.add(heard(speechLike(seconds: 120, voice: 1, carrier: 3), in: roomTurns, gain: 0.5, delay: 6_400), farEnd)

    let room = RoomOnCall(mic: mic, call: call)
    #expect(room.blocks == 4)
    #expect(room.returning == 3)
    #expect(abs(room.lag - 0.4) < 0.03)
    #expect(room.coverage > 0.9)
    #expect(room.found)
}

@Test func takesWhatTheMacsSpeakersPlayedAsEchoAndNotAsTheRoom() {
    let call = heard(speechLike(seconds: 120, voice: 4, carrier: 5), in: [0..<50, 70..<120])
    var mic = heard(speechLike(seconds: 120, voice: 6, carrier: 7), in: [45..<75], gain: 0.3)
    for index in mic.indices {
        if index >= 600 { mic[index] += 0.6 * call[index - 600] }
        if index >= 640 { mic[index] += 0.2 * call[index - 640] }
    }
    let room = RoomOnCall(mic: mic, call: call)
    #expect(room.blocks == 4)
    #expect(room.returning == 0)
    #expect(!room.found)
}

@Test func leavesTheMicInWhenTheCallHoldsNoneOfItsSpeech() {
    // Headphones, or a speakerphone that is the Mac's own microphone: the call holds the far end alone.
    let mic = heard(speechLike(seconds: 120, voice: 1, carrier: 2), in: [0..<40, 80..<100], gain: 0.3)
    let call = heard(speechLike(seconds: 120, voice: 4, carrier: 5), in: [40..<80, 100..<120])
    #expect(RoomOnCall(mic: mic, call: call).returning == 0)
    #expect(RoomOnCall(mic: mic, call: [Float](repeating: 0, count: mic.count)).returning == 0)

    let short = RoomOnCall(mic: Array(mic.prefix(20 * second)), call: Array(mic.prefix(20 * second)))
    #expect(short.blocks == 0)
    #expect(!short.found)
}

@Test func keepsTheMicWhenTheUsersOwnVoiceIsNotOnTheCall() {
    // A colleague at the next desk is in the same call: the mic hears them faintly before the call
    // plays them, and the user's own voice, the loudest on the mic, is on the mic alone.
    let colleagueTurns = [0..<30, 60..<90]
    let mic = vDSP.add(
        heard(speechLike(seconds: 120, voice: 6, carrier: 7), in: [30..<60, 90..<120], gain: 0.3),
        heard(speechLike(seconds: 120, voice: 1, carrier: 2), in: colleagueTurns, gain: 0.04)
    )
    let call = heard(speechLike(seconds: 120, voice: 1, carrier: 3), in: colleagueTurns, gain: 0.5, delay: 5_600)
    let room = RoomOnCall(mic: mic, call: call)
    #expect(room.returning == 2)
    #expect(room.coverage < 0.2)
    #expect(!room.found)
}

@Test func saysInTheTranscriptThatTheRoomWasOnTheCallAndTakesNoLineAsTheMics() throws {
    var room = RoomOnCall(mic: [], call: [])
    #expect(!room.found)
    room.blocks = 13
    room.returning = 7
    room.lag = 0.34
    room.coverage = 0.88
    #expect(room.found)
    #expect(room.note.hasPrefix("Huone puhelussa: mikrofoniin puhuttu kuuluu noin 0,3 s myöhemmin uudestaan puhelun raidalla."))
    #expect(room.note.contains("Näin on 53 %:ssa nauhoituksen puolen minuutin jaksoista"))
    #expect(room.note.contains("mikrofonin puheesta 88 %:n kohdalla puhelun raidalla on ääntä"))
    #expect(room.note.contains("mikrofonin raita on jätetty pois"))
    room.coverage = 0.69
    #expect(!room.found)
    room.coverage = 0.88
    room.returning = 2
    #expect(!room.found)

    let lines = [
        Utterance(speaker: "Puhuja 1", start: 0, end: 2, text: "Kuuluuko sinne?"),
        Utterance(speaker: "Puhuja 2", start: 2, end: 4, text: "Kuuluu."),
    ]
    let transcript = Transcript(utterances: lines, roomOnCall: room.note)
    #expect(transcript.markdown(title: "2026-12-03-0946").hasPrefix(
        "# 2026-12-03-0946\n\nHuone puhelussa: mikrofoniin puhuttu kuuluu"
    ))
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: file) }
    try transcript.writeJSON(to: file)
    #expect(try Transcript.read(file) == transcript)
    try Data(#"{"utterances":[]}"#.utf8).write(to: file)
    #expect(try Transcript.read(file).roomOnCall == nil)

    #expect(MeetingMedia.micSpeech(of: transcript, call: nil).isEmpty)
    #expect(MeetingMedia.micSpeech(of: Transcript(utterances: lines), call: nil).count == 2)
}
