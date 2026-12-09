import AVFoundation
import Foundation
import Testing
import WhisperKit
@testable import LitteroiCore

private let second = 16_000

@Test func takesAShortCallTrackAsOneThatStartedLate() {
    // 3.12.2026 15:00: the call track was 3.2 s shorter than the mic.
    #expect(CallTrackShift(mic: 2_275_800 * second / 1000, call: 2_272_600 * second / 1000)?.seconds == 3.2)
    #expect(CallTrackShift(mic: 1_721_500 * second / 1000, call: 1_690_600 * second / 1000)?.seconds == 30.9)
    #expect(CallTrackShift(mic: 417 * second, call: 416 * second + second / 2) == nil)
    #expect(CallTrackShift(mic: 600 * second, call: 600 * second) == nil)
    #expect(CallTrackShift(mic: 600 * second, call: 610 * second) == nil)
    // A call track at half the length was recorded at the wrong rate.
    #expect(CallTrackShift(mic: 3814 * second, call: 1907 * second) == nil)
}

@Test func movesTheCallsLinesLaterAndLeavesTheUsersOwn() {
    let transcript = Transcript(utterances: [
        Utterance(speaker: "Minä", start: 8.3, end: 9.8, text: "Moikka moi!", words: [Word(start: 8.3, end: 9.8, text: "Moikka")]),
        Utterance(speaker: "Puhuja 1", start: 8.5, end: 10, text: "Moro!", words: [Word(start: 8.5, end: 10, text: "Moro!")]),
        Utterance(speaker: "Minä", start: 11, end: 12, text: "Mitenkä voit?"),
    ])
    let late = CallTrackShift(samples: 3 * second)
    let fromCall = CallTrackShift.fromCall(transcript, callHasSound: true, own: ["Minä"])
    #expect(fromCall == [false, true, false])

    let shifted = late.shifted(transcript, fromCall: fromCall)
    #expect(shifted.utterances.map(\.text) == ["Moikka moi!", "Mitenkä voit?", "Moro!"])
    #expect(shifted.utterances[2].start == 11.5)
    #expect(shifted.utterances[2].words == [Word(start: 11.5, end: 13, text: "Moro!")])
    #expect(shifted.utterances[0] == transcript.utterances[0])
    #expect(late.moves(transcript, fromCall: fromCall) == ["00:00:08": "00:00:11"])

    var room = transcript
    room.room = "Huonepalaveri: ..."
    #expect(CallTrackShift.fromCall(room, callHasSound: true, own: ["Minä"]) == [false, false, false])
    var onCall = transcript
    onCall.roomOnCall = "Huone puhelussa: ..."
    #expect(CallTrackShift.fromCall(onCall, callHasSound: true, own: ["Minä"]) == [true, true, true])
    #expect(CallTrackShift.fromCall(transcript, callHasSound: false, own: ["Minä"]) == [false, false, false])
}

@Test func findsTheUsersWordsLeastOverTheCallsWhenTheCallMovesByItsShortfall() {
    // Said at 3 to 6 s, 6.5 to 9 s and 9.5 to 12 s, with the call track 3 s early.
    let transcript = Transcript(utterances: [
        Utterance(speaker: "Puhuja 1", start: 0, end: 3, text: "Kysymys."),
        Utterance(speaker: "Minä", start: 6.5, end: 9, text: "Vastaus."),
        Utterance(speaker: "Puhuja 1", start: 6.5, end: 9, text: "Jatko."),
    ])
    let fromCall = CallTrackShift.fromCall(transcript, callHasSound: true, own: ["Minä"])
    #expect(CallTrackShift.overlap(transcript, fromCall: fromCall, shift: 0) > 2)
    #expect(CallTrackShift.overlap(transcript, fromCall: fromCall, shift: 3) == 0)
}

@Test func findsTheCallTrackAheadOfTheMicByItsShortfallWhereTheMicHeardTheSpeakers() {
    var state: UInt64 = 7
    func next() -> Float {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Float(state >> 40) / Float(1 << 24)
    }
    var voice: [Float] = []
    while voice.count < 120 * second {
        let loudness = next() < 0.3 ? 0 : 0.05 + 0.25 * next()
        for _ in 0..<1_600 + Int(next() * 4_800) {
            voice.append(loudness * (next() * 2 - 1))
        }
    }
    voice = Array(voice.prefix(120 * second))
    let mic = [Float](repeating: 0, count: second / 5) + voice.dropLast(second / 5).map { 0.3 * $0 }
    let call = Array(voice.dropFirst(3 * second))
    let ahead = CallTrackShift.aheadOfMic(mic: mic, call: call, upTo: 3)
    #expect(ahead.count >= 3)
    #expect(ahead.allSatisfy { abs($0 - 3.2) < 0.05 })
}

@Test func movesTheCorrectedLinesOfTheCallAndTheTimesTheMinutesCite() {
    let corrected = """
        # 2026-12-03-1500

        [00:00:08] **Akira:** Moikka moi!

        [00:00:08] **Emma Pösö:** Moro! Miten menee?

        [00:00:11] **Akira:** Mitenkä voit?

        [00:01:19] **Emma Pösö:** Mutta... No, mä luulen.

        [00:02:00] **Emma Pösö:** Rivi, jonka Claude jakoi kahtia.

        """
    let late = CallTrackShift(samples: 3 * second + second / 5)
    let moved = late.moved(corrected: corrected, moves: ["00:00:08": "00:00:11", "00:01:19": "00:01:22"]) { $0 != "Akira" }
    #expect(moved.text == """
        # 2026-12-03-1500

        [00:00:08] **Akira:** Moikka moi!

        [00:00:11] **Emma Pösö:** Moro! Miten menee?

        [00:00:11] **Akira:** Mitenkä voit?

        [00:01:22] **Emma Pösö:** Mutta... No, mä luulen.

        [00:02:03] **Emma Pösö:** Rivi, jonka Claude jakoi kahtia.

        """)
    #expect(moved.times == ["00:01:19": "00:01:22", "00:02:00": "00:02:03"])
    #expect(moved.split == ["00:00:08"])
    #expect(CallTrackShift.retimed("Emma kysyi (00:00:08, 00:01:19).", by: moved.times) == "Emma kysyi (00:00:08, 00:01:22).")
}

@Test func padsTheCallTrackWithSilenceAndKeepsItsDates() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "litteroi-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appending(path: "call.caf")
    let writer = try TrackWriter(url: url)
    let buffer = AVAudioPCMBuffer(pcmFormat: TrackWriter.format, frameCapacity: AVAudioFrameCount(second))!
    for index in 0..<second {
        buffer.floatChannelData![0][index] = 0.5 * sin(Float(index) / 10)
    }
    buffer.frameLength = AVAudioFrameCount(second)
    try writer.append(buffer)
    writer.close()
    let created = Date(timeIntervalSince1970: 1_796_302_800)
    let modified = created.addingTimeInterval(2276)
    try FileManager.default.setAttributes([.creationDate: created, .modificationDate: modified], ofItemAtPath: url.path)
    let before = try AudioProcessor.loadAudioAsFloatArray(fromPath: url.path)

    try CallTrackShift(samples: second / 2).apply(to: url)

    let after = try AudioProcessor.loadAudioAsFloatArray(fromPath: url.path)
    #expect(after.count == before.count + second / 2)
    #expect(after.prefix(second / 2).allSatisfy { $0 == 0 })
    #expect(Array(after.suffix(before.count)) == before)
    let dates = try url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
    #expect(dates.creationDate == created)
    #expect(dates.contentModificationDate == modified)
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["call.caf"])
}

@Test func cutsALongCallTracksExcessFromARunOfZerosWithSoundAfterIt() {
    let sound = [Float](repeating: 0.1, count: second)
    let zeros = { (seconds: Int) in [Float](repeating: 0, count: seconds * second) }
    // 7.12.2026 15:35: 17.8 s of zeros 11 s in, where the gap had lasted 1.4 s.
    let call = sound + zeros(3) + sound + zeros(1) + sound + zeros(5)
    #expect(CallTrackShift.cuts(mic: call.count - 2 * second, call: call) == [CallTrackShift(samples: -2 * second, from: 4 * second)])
    #expect(CallTrackShift.cuts(mic: call.count - second / 2, call: call).isEmpty)
    #expect(CallTrackShift.cuts(mic: call.count - 4 * second, call: call).isEmpty)
    #expect(CallTrackShift.cuts(mic: call.count, call: call).isEmpty)
}

@Test func movesOnlyTheCallsLinesAfterTheCutEarlier() {
    // The call's "Kyllä." answered the user at 5 s, but came 10 s late after a gap at 3 s.
    let transcript = Transcript(utterances: [
        Utterance(speaker: "Puhuja 1", start: 1, end: 2, text: "Moi!"),
        Utterance(speaker: "Minä", start: 3, end: 5, text: "Onko selvä?"),
        Utterance(speaker: "Minä", start: 15, end: 16, text: "Hyvä."),
        Utterance(speaker: "Puhuja 1", start: 15.2, end: 15.8, text: "Kyllä."),
    ])
    let cut = CallTrackShift(samples: -10 * second, from: 13 * second)
    let fromCall = CallTrackShift.fromCall(transcript, callHasSound: true, own: ["Minä"])
    #expect(CallTrackShift.overlap(transcript, fromCall: fromCall, shift: 0) > 0.5)
    #expect(CallTrackShift.overlap(transcript, fromCall: fromCall, shift: cut.seconds, from: cut.fromSeconds) == 0)

    let shifted = cut.shifted(transcript, fromCall: fromCall)
    #expect(shifted.utterances.map(\.text) == ["Moi!", "Onko selvä?", "Kyllä.", "Hyvä."])
    #expect(shifted.utterances[2].start == 5.2)
    #expect(cut.moves(transcript, fromCall: fromCall) == ["00:00:15": "00:00:05"])

    let moved = cut.moved(corrected: """
        [00:00:01] **Puhuja 1:** Moi!

        [00:00:03] **Akira:** Onko selvä?

        [00:00:15] **Akira:** Hyvä.

        [00:00:15] **Puhuja 1:** Kyllä.

        [00:00:20] **Puhuja 1:** Rivi, jota ei ole litteroinnissa.

        """, moves: cut.moves(transcript, fromCall: fromCall)) { $0 != "Akira" }
    #expect(moved.text == """
        [00:00:01] **Puhuja 1:** Moi!

        [00:00:03] **Akira:** Onko selvä?

        [00:00:05] **Puhuja 1:** Kyllä.

        [00:00:10] **Puhuja 1:** Rivi, jota ei ole litteroinnissa.

        [00:00:15] **Akira:** Hyvä.

        """)
}

@Test func takesSilenceOutOfTheCallTrackBeforeTheCutAndKeepsItsDates() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "litteroi-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appending(path: "call.caf")
    let writer = try TrackWriter(url: url)
    let buffer = AVAudioPCMBuffer(pcmFormat: TrackWriter.format, frameCapacity: AVAudioFrameCount(second))!
    buffer.frameLength = AVAudioFrameCount(second)
    for index in 0..<second {
        buffer.floatChannelData![0][index] = 0.5 * sin(Float(index) / 10)
    }
    try writer.append(buffer)
    try writer.padSilence(until: 4)
    try writer.append(buffer)
    writer.close()
    let created = Date(timeIntervalSince1970: 1_796_302_800)
    try FileManager.default.setAttributes([.creationDate: created, .modificationDate: created], ofItemAtPath: url.path)
    let before = try AudioProcessor.loadAudioAsFloatArray(fromPath: url.path)

    try CallTrackShift(samples: -2 * second, from: 4 * second).apply(to: url)

    let after = try AudioProcessor.loadAudioAsFloatArray(fromPath: url.path)
    #expect(after.count == before.count - 2 * second)
    #expect(Array(after.prefix(2 * second)) == Array(before.prefix(2 * second)))
    #expect(Array(after.suffix(second)) == Array(before.suffix(second)))
    #expect(after[(second + 1)..<(2 * second)].allSatisfy { $0 == 0 })
    let dates = try url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
    #expect(dates.creationDate == created)
    #expect(dates.contentModificationDate == created)
}

@Test func playsTheTrackTheTranscriptCameFromWhenBothHoldTheRoom() {
    let silence = [Float](repeating: 0, count: second)
    #expect(MeetingMedia.playback(Transcript(utterances: [], roomOnCall: "Huone puhelussa: ..."), mic: silence, call: silence) == .call)
    #expect(MeetingMedia.playback(Transcript(utterances: [], room: "Huonepalaveri: ..."), mic: silence, call: silence) == .mic)
    #expect(MeetingMedia.playback(Transcript(utterances: []), mic: silence, call: silence) == .both)
    #expect(MeetingMedia.playback(nil, mic: silence, call: silence) == .both)
}
