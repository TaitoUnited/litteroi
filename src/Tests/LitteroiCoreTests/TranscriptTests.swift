import SpeakerKit
import Testing
import WhisperKit
@testable import LitteroiCore

@Test func mergesConsecutivePiecesFromTheSameSpeaker() {
    let pieces = [
        Utterance(speaker: "Puhuja 1", start: 0, end: 2, text: " Hei kaikki."),
        Utterance(speaker: "Puhuja 1", start: 2, end: 4, text: "Aloitetaan."),
        Utterance(speaker: "Puhuja 2", start: 4, end: 5, text: "  "),
        Utterance(speaker: "Puhuja 2", start: 5, end: 6, text: "Joo."),
    ]
    #expect(SpeakerLabels.merged(pieces) == [
        Utterance(speaker: "Puhuja 1", start: 0, end: 4, text: "Hei kaikki. Aloitetaan."),
        Utterance(speaker: "Puhuja 2", start: 5, end: 6, text: "Joo."),
    ])
}

@Test func namesSpeakersFromOneAndFlagsOverlap() {
    #expect(SpeakerLabels.name(for: .speakerId(0), in: .fi) == "Puhuja 1")
    #expect(SpeakerLabels.name(for: .multiple([0, 1]), in: .fi) == "Päällekkäin")
    #expect(SpeakerLabels.name(for: .noMatch, in: .fi) == "Tuntematon")
}

@Test func labelsSpeakersInTheMeetingsLanguage() {
    #expect(SpeakerLabels.name(for: .speakerId(1), in: .en) == "Speaker 2")
    #expect(SpeakerLabels.name(for: .multiple([0, 1]), in: .en) == "Overlapping")
    #expect(SpeakerLabels.me(in: .fi, fullName: "Anna-Liisa Mäki") == "Anna-Liisa")
    #expect(SpeakerLabels.me(in: .en, fullName: "") == "Me")
    #expect(SpeakerLabels.me(in: .fi, fullName: "") == "Minä")
}

@Test func takesTheLanguageMostOfTheSpeechIsIn() {
    #expect(MeetingTranscriber.mainLanguage(of: [("fi", 30), ("en", 20), ("en", 15)]) == .en)
    #expect(MeetingTranscriber.mainLanguage(of: [("fi", 30), ("en", 20), ("sv", 25)]) == .fi)
    #expect(MeetingTranscriber.mainLanguage(of: [("et", 30), (nil, 5)]) == .fi)
    #expect(MeetingTranscriber.mainLanguage(of: []) == .fi)
}

@Test func cutsWindowsWhereTheSpeakerChanges() {
    let speech: [(speaker: Int, start: Float, end: Float)] = [
        (0, 0, 10), (0, 11, 20), (1, 22, 30), (0, 12, 12.5), (0, 29, 40), (1, 40.5, 41),
    ]
    #expect(MeetingTranscriber.turnStarts(of: speech) == [21, 29])
    #expect(MeetingTranscriber.turnStarts(of: []) == [])
}

@Test func sortsTheLinesByStartBeforeJoiningASpeakersNeighbouringLines() {
    let lines = [
        Utterance(speaker: "Puhuja 1", start: 184, end: 185, text: "Hyvä."),
        Utterance(speaker: "Puhuja 3", start: 217, end: 218, text: "Sitten rivi 19."),
        Utterance(speaker: "Tuntematon", start: 198, end: 199, text: "Joo,"),
        Utterance(speaker: "Puhuja 3", start: 201, end: 215, text: "kyse varmaan on."),
    ]
    #expect(MeetingTranscriber.inTimeOrder(lines) == [
        Utterance(speaker: "Puhuja 1", start: 184, end: 185, text: "Hyvä."),
        Utterance(speaker: "Tuntematon", start: 198, end: 199, text: "Joo,"),
        Utterance(speaker: "Puhuja 3", start: 201, end: 218, text: "kyse varmaan on. Sitten rivi 19."),
    ])
}

@Test func dropsWordsWhisperTimedPastAWindowsEnd() {
    func segment(_ start: Float, _ words: [String]) -> TranscriptionSegment {
        let timings = words.enumerated().map { index, word in
            WordTiming(word: " " + word, tokens: [], start: start + Float(index), end: start + Float(index) + 0.9, probability: 1)
        }
        return TranscriptionSegment(start: start, end: timings.last!.end, text: timings.map(\.word).joined(), words: timings)
    }
    func window(_ segments: [TranscriptionSegment]) -> [TranscriptionResult] {
        [TranscriptionResult(text: "", segments: segments, language: "fi", timings: TranscriptionTimings())]
    }
    func chunk(from start: Int, seconds: Int) -> AudioChunk {
        AudioChunk(seekOffsetIndex: start * 16_000, audioSamples: Array(repeating: 0, count: seconds * 16_000))
    }
    // As on 10.12.2026: the first window is 10 s long, and Whisper timed "Thank you." 39 s into it.
    // The last window is 14 s long, and its "Kiitos." starts at its end.
    let results = MeetingTranscriber.inMeetingTime(
        [window([segment(1, ["Eka", "lause."]), segment(39, ["Thank", "you."])]),
         window([segment(2, ["Toinen", "lause."]), segment(19.5, ["Loppu."])]),
         window([segment(1, ["Kolmas", "lause."]), segment(12, ["Joo", "vaan.", "Kiitos."])])],
        of: [chunk(from: 0, seconds: 10), chunk(from: 10, seconds: 20), chunk(from: 30, seconds: 14)]
    )
    let speech: [(speaker: Int, start: Float, end: Float)] = [(0, 0, 4), (1, 11, 44)]
    let diarization = DiarizationResult(speakerCount: 2, totalFrames: 4400, frameRate: 100, segments: speech.map {
        SpeakerSegment(speaker: .speakerId($0.speaker), startTime: $0.start, endTime: $0.end, frameRate: 100)
    })
    let lines = MeetingTranscriber.inTimeOrder(MeetingTranscriber.labelled(results, by: diarization, in: .fi))
    #expect(lines.map(\.speaker) == ["Puhuja 1", "Puhuja 2"])
    #expect(lines.map(\.text) == ["Eka lause.", "Toinen lause. Loppu. Kolmas lause. Joo vaan."])
    #expect(lines[1].words?[2] == Word(start: 29.5, end: 30, text: "Loppu."))
    for line in lines {
        let words = line.words ?? []
        #expect(words.map(\.start) == words.map(\.start).sorted())
        #expect(line.start == words.map(\.start).min())
        #expect(line.end == words.map(\.end).max())
    }
    #expect(MeetingTranscriber.inTimeOrder(SpeakerLabels.ownPieces(from: results, in: .fi)).map(\.text)
        == ["Eka lause. Toinen lause. Loppu. Kolmas lause. Joo vaan."])
}

@Test func keepsAWindowInTheOtherLanguageOnlyWhenWhisperCouldTell() {
    #expect(!MeetingTranscriber.needsAnotherPass("en", seconds: 20, in: .fi))
    #expect(!MeetingTranscriber.needsAnotherPass("fi", seconds: 2, in: .fi))
    #expect(MeetingTranscriber.needsAnotherPass("en", seconds: 3, in: .fi))
    #expect(MeetingTranscriber.needsAnotherPass("et", seconds: 20, in: .fi))
    #expect(MeetingTranscriber.needsAnotherPass(nil, seconds: 20, in: .en))
}

@Test func labelsWordsWithTheirSpeaker() {
    let words = [
        SpeakerWordTiming(wordTiming: WordTiming(word: " mut", tokens: [], start: 1, end: 1.2, probability: 1), speaker: .speakerId(1)),
        SpeakerWordTiming(wordTiming: WordTiming(word: " ei", tokens: [], start: 1.2, end: 1.4, probability: 1), speaker: .speakerId(1)),
    ]
    let segment = SpeakerSegment(speaker: .speakerId(1), startTime: 1, endTime: 1.4, frameRate: 100, speakerWords: words)
    #expect(SpeakerLabels.utterances(from: [segment], in: .fi) == [
        Utterance(speaker: "Puhuja 2", start: 1, end: 1.4, text: "mut ei",
                  words: [Word(start: 1, end: 1.2, text: "mut"), Word(start: 1.2, end: 1.4, text: "ei")]),
    ])
}

@Test func cutsALongLineAtTheSentenceWhereTheOtherTrackSpeaks() {
    let words = [
        Word(start: 0, end: 1, text: "Tää"), Word(start: 1, end: 2, text: "on"), Word(start: 2, end: 3, text: "eka."),
        Word(start: 3, end: 4, text: "Sit"), Word(start: 4, end: 5, text: "toka."), Word(start: 6, end: 7, text: "Kolmas."),
    ]
    let long = Utterance(speaker: "Puhuja 1", start: 0, end: 7, text: "Tää on eka. Sit toka. Kolmas.", words: words)
    #expect(SpeakerLabels.split([long], at: [0, 1.5, 9]).map(\.text) == ["Tää on eka.", "Sit toka. Kolmas."])
    #expect(SpeakerLabels.split([long], at: [8]) == [long])
    let call = SpeakerLabels.split([long], at: [3.5])
    #expect(call.map(\.start) == [0, 6])
    let mine = [Utterance(speaker: "Akira", start: 3.5, end: 4, text: "Joo.")]
    #expect(SpeakerLabels.merged((mine + call).sorted { $0.start < $1.start }).map(\.text)
        == ["Tää on eka. Sit toka.", "Joo.", "Kolmas."])
}

@Test func joinsTheWordsOfMergedPieces() {
    let pieces = [
        Utterance(speaker: "Puhuja 1", start: 0, end: 2, text: "Hei", words: [Word(start: 0, end: 1, text: "Hei")]),
        Utterance(speaker: "Puhuja 1", start: 2, end: 4, text: "kaikki.", words: [Word(start: 2, end: 3, text: "kaikki.")]),
    ]
    #expect(SpeakerLabels.merged(pieces)[0].words == [Word(start: 0, end: 1, text: "Hei"), Word(start: 2, end: 3, text: "kaikki.")])
}

@Test func addsWordTimesToAnOlderTranscriptByTrack() {
    let old = Transcript(utterances: [
        Utterance(speaker: "Puhuja 1", start: 10, end: 60, text: "Mitäs? Jes."),
        Utterance(speaker: "Minä", start: 20, end: 50, text: "Kerrotaan se."),
        Utterance(speaker: "Puhuja 2", start: 61, end: 62, text: "Joo."),
    ])
    let timed = Transcript(utterances: [
        Utterance(speaker: "Puhuja 1", start: 10, end: 60, text: "Mitäs? Jes.",
                  words: [Word(start: 10, end: 11, text: "Mitäs?"), Word(start: 59, end: 60, text: "Jes.")]),
        Utterance(speaker: "Akira", start: 20, end: 50, text: "Kerrotaan se.",
                  words: [Word(start: 20, end: 21, text: "Kerrotaan"), Word(start: 49, end: 50, text: "se.")]),
    ])
    let added = old.addingWords(from: timed, own: ["Akira", "Minä"])
    #expect(added.utterances.map(\.text) == old.utterances.map(\.text))
    #expect(added.utterances[0].words?.map(\.text) == ["Mitäs?", "Jes."])
    #expect(added.utterances[1].words?.map(\.text) == ["Kerrotaan", "se."])
    #expect(added.utterances[2].words == nil)
}

@Test func formatsTimestampsAsHoursMinutesSeconds() {
    #expect(Transcript.timestamp(3725.9) == "01:02:05")
}
