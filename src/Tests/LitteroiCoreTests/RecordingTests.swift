import AVFoundation
import Foundation
import Testing
import WhisperKit
@testable import LitteroiCore
@testable import LitteroiMeetings

private func temporaryFolder() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "litteroi-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func sine(_ format: AVAudioFormat, seconds: Double, amplitude: Float = 0.5) -> AVAudioPCMBuffer {
    let frames = AVAudioFrameCount(format.sampleRate * seconds)
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
    buffer.frameLength = frames
    for channel in 0..<Int(format.channelCount) {
        for frame in 0..<Int(frames) {
            buffer.floatChannelData![channel][frame] = amplitude * sin(2 * .pi * 440 * Float(frame) / Float(format.sampleRate))
        }
    }
    return buffer
}

@Test func namesMeetingFoldersByStartTimeAndNeverReusesOne() throws {
    let root = try temporaryFolder()
    let start = ISO8601DateFormatter().date(from: "2026-10-30T09:05:00Z")!
    let first = try MeetingFolder.create(in: root, startingAt: start)
    let second = try MeetingFolder.create(in: root, startingAt: start)
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd-HHmm"
    #expect(first.title == formatter.string(from: start))
    #expect(second.title == first.title + "-2")
}

@Test func listsRecordingsWithoutTranscriptAsPending() throws {
    let root = try temporaryFolder()
    let done = try MeetingFolder.create(in: root, startingAt: Date(timeIntervalSince1970: 0))
    let waiting = try MeetingFolder.create(in: root, startingAt: Date(timeIntervalSince1970: 3600))
    _ = try MeetingFolder.create(in: root, startingAt: Date(timeIntervalSince1970: 7200))
    for folder in [done, waiting] {
        FileManager.default.createFile(atPath: folder.mic.path, contents: Data())
    }
    FileManager.default.createFile(atPath: done.transcript.path, contents: Data())
    #expect(MeetingFolder.pending(in: root) == [waiting])
    #expect(MeetingFolder.all(in: root) == [done, waiting])
    #expect(done.stage == .transcribed)
    #expect(MeetingFolder.unfinished(in: root) == [done, waiting])
    FileManager.default.createFile(atPath: done.minutes.path, contents: Data())
    #expect(done.stage == .finished)
    #expect(MeetingFolder.unfinished(in: root) == [waiting])
}

@Test func deletesTheAudioOfMeetingsFinishedTwoWeeksAgo() throws {
    let root = try temporaryFolder()
    let old = try MeetingFolder.create(in: root, startingAt: Date(timeIntervalSince1970: 0))
    let recent = try MeetingFolder.create(in: root, startingAt: Date(timeIntervalSince1970: 3600))
    let unfinished = try MeetingFolder.create(in: root, startingAt: Date(timeIntervalSince1970: 7200))
    for folder in [old, recent, unfinished] {
        FileManager.default.createFile(atPath: folder.mic.path, contents: Data())
        FileManager.default.createFile(atPath: folder.call.path, contents: Data())
        FileManager.default.createFile(atPath: folder.screen(1).path, contents: Data())
        FileManager.default.createFile(atPath: folder.screen(2).path, contents: Data())
        FileManager.default.createFile(atPath: folder.transcript.path, contents: Data())
    }
    #expect(old.screens == [old.screen(1), old.screen(2)])
    let now = Date.now
    let written: [(MeetingFolder, TimeInterval)] = [(old, 15), (recent, 13)]
    for (folder, daysAgo) in written {
        FileManager.default.createFile(atPath: folder.minutes.path, contents: Data())
        try FileManager.default.setAttributes(
            [.modificationDate: now - daysAgo * 24 * 60 * 60],
            ofItemAtPath: folder.minutes.path
        )
    }
    #expect(MeetingFolder.deleteOldAudio(in: root, now: now) == [old])
    #expect(!FileManager.default.fileExists(atPath: old.mic.path))
    #expect(!FileManager.default.fileExists(atPath: old.call.path))
    #expect(old.screens.isEmpty)
    #expect(FileManager.default.fileExists(atPath: old.transcript.path))
    #expect(old.stage == .finished)
    #expect(FileManager.default.fileExists(atPath: recent.mic.path))
    #expect(recent.screens.count == 2)
    #expect(FileManager.default.fileExists(atPath: unfinished.mic.path))
    #expect(MeetingFolder.deleteOldAudio(in: root, now: now).isEmpty)
}

@Test func writesSixteenKilohertzMonoThatWhisperCanRead() throws {
    let folder = try temporaryFolder()
    let url = folder.appending(path: "mic.caf")
    let writer = try TrackWriter(url: url)
    let stereo = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
    for _ in 0..<20 {
        try writer.append(sine(stereo, seconds: 0.1))
    }
    let unclosed = folder.appending(path: "unclosed.caf")
    try FileManager.default.copyItem(at: url, to: unclosed)
    writer.close()

    let audio = try AudioProcessor.loadAudioAsFloatArray(fromPath: url.path)
    #expect(abs(audio.count - 32_000) < 400)
    #expect(writer.level > 0.5)
    let partial = try AudioProcessor.loadAudioAsFloatArray(fromPath: unclosed.path)
    #expect(partial.count > 16_000)
}

@Test func keepsTheSoundOfAMicDeliveredInDiscreteChannels() throws {
    let url = try temporaryFolder().appending(path: "mic.caf")
    let writer = try TrackWriter(url: url)
    let layout = try #require(AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | 3))
    let discrete = AVAudioFormat(standardFormatWithSampleRate: 48_000, channelLayout: layout)
    for _ in 0..<20 {
        try writer.append(sine(discrete, seconds: 0.1))
    }
    #expect(writer.level > 0.5)
    writer.close()
    let audio = try AudioProcessor.loadAudioAsFloatArray(fromPath: url.path)
    #expect(abs(audio.count - 32_000) < 400)
    #expect(audio.contains { abs($0) > 0.4 })
}

@Test func readsATapAtTheRateItsDeviceRunsAt() throws {
    let url = try temporaryFolder().appending(path: "call.caf")
    let writer = try TrackWriter(url: url)
    let tap = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
    let format = try #require(TrackWriter.ioFormat(tap: tap.streamDescription.pointee, deviceSampleRate: 24_000))
    let delivered = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 2)!
    for _ in 0..<100 {
        let cycle = sine(delivered, seconds: 0.01)
        try withExtendedLifetime(cycle) {
            try writer.append(cycle.audioBufferList, format: format)
        }
    }
    writer.close()
    let audio = try AudioProcessor.loadAudioAsFloatArray(fromPath: url.path)
    #expect(abs(audio.count - 16_000) < 400)
}

@Test func placesAnIOCycleAtItsTimeAfterSilence() throws {
    let url = try temporaryFolder().appending(path: "call.caf")
    let writer = try TrackWriter(url: url)
    let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
    let cycle = sine(format, seconds: 0.5)
    try withExtendedLifetime(cycle) {
        try writer.append(cycle.audioBufferList, format: format, at: 1.5)
    }
    writer.close()
    let audio = try AudioProcessor.loadAudioAsFloatArray(fromPath: url.path)
    #expect(abs(audio.count - 32_000) < 400)
    #expect(audio[..<23_000].allSatisfy { $0 == 0 })
    #expect(audio[25_000...].contains { abs($0) > 0.4 })
}

@Test func readsAnIOCyclesMemoryOnlyUntilItsAppendReturns() throws {
    let url = try temporaryFolder().appending(path: "call.caf")
    let writer = try TrackWriter(url: url)
    let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 2, interleaved: true)!
    let cycles = (0..<2).map { _ in
        let cycle = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512)!
        cycle.frameLength = 512
        return cycle
    }
    for index in 0..<100 {
        let cycle = cycles[index % 2]
        let memory = cycle.audioBufferList.pointee.mBuffers.mData!.assumingMemoryBound(to: Float.self)
        let samples = UnsafeMutableBufferPointer(start: memory, count: 1024)
        samples.update(repeating: 0)
        try writer.append(cycle.audioBufferList, format: format)
        samples.update(repeating: 1)
    }
    writer.close()
    let audio = try AudioProcessor.loadAudioAsFloatArray(fromPath: url.path)
    #expect(audio.count > 16_000)
    #expect(audio.allSatisfy { abs($0) < 0.001 })
}

@Test func skipsABufferListLaidOutForAnotherFormat() throws {
    let writer = try TrackWriter(url: try temporaryFolder().appending(path: "call.caf"))
    let mono = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
    let stereo = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
    let interleaved = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 2, interleaved: true)!
    var noChannels = AudioStreamBasicDescription()
    noChannels.mSampleRate = 48_000
    let empty = AVAudioFormat(streamDescription: &noChannels)!
    let buffer = sine(mono, seconds: 0.1)
    try writer.append(buffer.audioBufferList, format: stereo)
    try writer.append(buffer.audioBufferList, format: interleaved)
    try writer.append(buffer.audioBufferList, format: empty)
    #expect(writer.level == 0)
    try writer.append(buffer.audioBufferList, format: mono)
    #expect(writer.level > 0.5)
    writer.close()
}

@Test func treatsACallTrackAsSilentUnlessItHoldsTenSecondsOfSound() {
    let second = 16_000
    let silence = [Float](repeating: 0, count: 60 * second)
    var ding = silence
    for index in 0..<(2 * second) {
        ding[index] = 0.3 * sin(Float(index) / 10)
    }
    var speech = silence
    for index in 0..<(20 * second) {
        speech[index] = 0.3 * sin(Float(index) / 10)
    }
    #expect(!MeetingTranscriber.hasSound(silence))
    #expect(!MeetingTranscriber.hasSound(ding))
    #expect(MeetingTranscriber.hasSound(speech))
}

@Test func namesTheTrackFarFromTheRecordingsWallClockLength() {
    let second = 16_000
    #expect(MeetingTranscriber.lengthWarning(mic: 512 * second, call: 509 * second, span: 513) == nil)
    #expect(MeetingTranscriber.lengthWarning(mic: 30 * second, call: 22 * second, span: nil) == nil)
    // A Mac that slept stops both tracks alike, which is no fault of either.
    #expect(MeetingTranscriber.lengthWarning(mic: 3000 * second, call: 3000 * second, span: 3600) == nil)

    // 18.11.2026: the mic stopped after 21 s while the call ran on to the end.
    #expect(MeetingTranscriber.lengthWarning(mic: 21 * second, call: 3814 * second, span: 3815) ==
        "Mikrofonin raita on 21 s, vaikka nauhoitus kesti 3815 s. Mikrofoni lakkasi luultavasti nauhoittamasta kesken, "
        + "joten litteraatista puuttuu sen jälkeen mikrofoniin puhuttu. Puhelun raita on kunnossa, 3814 s.")

    let fast = MeetingTranscriber.lengthWarning(mic: 3814 * second, call: 1907 * second, span: 3815)
    #expect(fast?.hasPrefix("Puhelun raita on 1907 s, vaikka nauhoitus kesti 3815 s. Puhelu on luultavasti nauhoitettu väärällä näytetaajuudella") == true)
    #expect(fast?.hasSuffix("Mikrofonin raita on kunnossa, 3814 s.") == true)
    #expect(MeetingTranscriber.lengthWarning(mic: 512 * second, call: 1024 * second, span: 515)?.contains("soi liian hitaasti") == true)

    let both = MeetingTranscriber.lengthWarning(mic: 21 * second, call: 1907 * second, span: 3815)
    #expect(both?.contains("Mikrofoni lakkasi luultavasti nauhoittamasta kesken") == true)
    #expect(both?.contains("Puhelun raita on 1907 s, vaikka nauhoitus kesti 3815 s.") == true)
    #expect(both?.contains("kunnossa") == false)

    #expect(MeetingTranscriber.lengthWarning(mic: 512 * second, call: 256 * second, span: nil)?
        .hasPrefix("Puhelun raita on 256 s ja mikrofonin 512 s, vaikka molempien pitäisi kestää koko nauhoituksen ajan.") == true)
}

@Test func measuresAMeetingByItsLongerTrackAndItsWallClock() throws {
    let meeting = try MeetingFolder.create(in: try temporaryFolder())
    #expect(meeting.duration == nil && meeting.span == nil)
    try Data(count: 21 * 32_000).write(to: meeting.mic)
    try Data(count: 3814 * 32_000).write(to: meeting.call)
    #expect(meeting.duration == 3814)

    let start = Date(timeIntervalSinceNow: -7200)
    for (track, end) in [(meeting.mic, start + 3815), (meeting.call, start + 3814)] {
        try FileManager.default.setAttributes([.creationDate: start, .modificationDate: end], ofItemAtPath: track.path)
    }
    #expect(meeting.span == 3815)
    try FileManager.default.setAttributes([.modificationDate: start - 60], ofItemAtPath: meeting.mic.path)
    try FileManager.default.setAttributes([.modificationDate: start - 60], ofItemAtPath: meeting.call.path)
    #expect(meeting.span == nil)
}

@Test func fillsAGapInATrackWithSilenceSoLaterSoundKeepsItsTime() throws {
    let url = try temporaryFolder().appending(path: "mic.caf")
    let writer = try TrackWriter(url: url)
    let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
    try writer.append(sine(format, seconds: 1), at: 0.1)
    try writer.append(sine(format, seconds: 1), at: 1.3)
    #expect(abs(writer.seconds - 2) < 0.05)
    try writer.append(sine(format, seconds: 1), at: 4)
    #expect(writer.level > 0.5)
    try writer.padSilence(until: 7)
    #expect(writer.level == 0)
    try writer.padSilence(until: 7.3)
    writer.close()

    let audio = try AudioProcessor.loadAudioAsFloatArray(fromPath: url.path)
    #expect(abs(audio.count - 7 * 16_000) < 400)
    func loud(_ from: Double, _ to: Double) -> Bool {
        audio[Int(from * 16_000)..<Int(to * 16_000)].contains { abs($0) > 0.3 }
    }
    #expect(loud(0.1, 1.9))
    #expect(!loud(2.1, 3.9))
    #expect(loud(4.1, 4.9))
    #expect(!loud(5.1, 7))
}

@Test func rendersAPageWhoseTimestampsPlayTheMeeting() {
    let page = MeetingPage(
        title: "2026-11-04-0845",
        questions: "# Kysymykset\n\n15. **Puhuja 1: Clara?**\n   - [00:04:05] **Puhuja 4:** Kiitos Klara.\n16. Kuka <muu>?\n",
        transcript: "# 2026-11-04-0845\n\n[00:00:06] **Minä:** Huomenta.\n\n[00:00:06] **Puhuja 4:** Huomenta [?].\n",
        audio: "palaveri.m4a"
    ).html
    #expect(page.contains(##"<p class="line s0" id="t-00-00-06"><a class="t" href="#t-00-00-06" data-t="6">00:00:06</a> <b>Minä:</b> Huomenta.</p>"##))
    #expect(page.contains(##"id="t-00-00-06-2""##))
    #expect(page.contains(##"<ol start="15"><li>"##))
    #expect(page.contains(##"<a class="t clip" href="#t-00-04-05" data-t="245" data-end="253">00:04:05</a> <b>Puhuja 4:</b> Kiitos Klara."##))
    #expect(page.contains("Kuka &lt;muu&gt;?"))
    #expect(page.contains(##"<form id="answers" data-folder="~/Litteroi/2026-11-04-0845" data-name="">"##))
    #expect(page.contains(##"<textarea class="answer" data-q="15""##))
    #expect(page.contains(##"<textarea class="answer" data-q="16" data-key="\##(MeetingPage.answerKey("16. Kuka <muu>?"))""##))
    #expect(MeetingPage.answerKey("16. Kuka <muu>?") == MeetingPage.answerKey("1. Kuka <muu>?"))
    #expect(MeetingPage.answerKey("16. Kuka <muu>?") != MeetingPage.answerKey("16. Kuka muu?"))
    #expect(page.contains(##"<ol start="16"><li>"##))
    #expect(page.contains(##"id="make-prompt""##))
    #expect(page.contains("<header>") && page.contains(##"<span id="progress"></span> <button type="button" class="make-prompt">Kopioi vastaukset</button> <span class="prompt-status"></span>"##))
    #expect(page.contains(##"for (const button of document.querySelectorAll(".make-prompt"))"##))
    #expect(page.contains(##"if (button.id === "make-prompt") shown();"##))
    #expect(page.contains(##"<div class="keys" id="keys" hidden><span class="type"><kbd>Enter</kbd> seuraava kysymys, tyhjä kenttä on kyllä, viimeisestä kopioi vastaukset</span><span class="type"><kbd>Shift+Enter</kbd> edellinen kysymys</span><span class="type"><kbd>Ctrl+P</kbd> toista tai pysäytä</span><span class="type"><kbd>Ctrl+L</kbd> kysytty kohta</span></div>"##))
    #expect(!page.contains("Ctrl+N") && !page.contains(##"n: nextClip"##) && !page.contains("<kbd>Esc</kbd>") && !page.contains("browse"))
    #expect(!page.contains(##"case "j":"##) && page.contains(##"event.key === "Enter" && field.matches("textarea.answer")"##))
    #expect(page.contains("function nextClip()") && page.contains("function askedClip()"))
    #expect(!page.contains(##"field.value = "kyllä";"##) && page.contains("accept(field, true);"))
    #expect(page.contains(##"(accepted(field) ? "kyllä" : "ei vastausta, jää auki")"##))
    #expect(page.contains("if (event.shiftKey) {") && page.contains("select(index - 1, true);"))
    #expect(page.contains("audio?.pause();"))
    #expect(page.contains(##"if (index === questions.length - 1) { document.getElementById("make-prompt").click(); return; }"##))
    #expect(page.contains(##"if (event.target.closest("a.t")) answer(true);"##))
    #expect(!page.contains("glossary") && !page.contains("Sanastoon") && !page.contains("Muuta"))
    #expect(page.contains("if (!location.hash) answer(true);"))
    #expect(page.contains(##"<audio id="audio" controls preload="metadata" src="palaveri.m4a">"##))
    #expect(!page.contains("muistio\""))
    #expect(!page.contains("<video"))

    let silent = MeetingPage(title: "2026-11-04-0845", questions: "1. Kuka?\n", transcript: "").html
    #expect(silent.contains("viimeisestä kopioi vastaukset"))
    #expect(!silent.contains("Ctrl+P"))
}

@Test func startsAQuotedLineWhereItsQuotedPartIsSaid() {
    let heard = ["Mitäs?", "Onko", "jotain", "akuuttia?", "Jännittävää!", "Ja", "Mitja,", "jääksää", "vähän", "sekuntiksi", "tähän", "vielä,"]
    let line = TimedLine(start: 600, end: 640, words: heard.enumerated().map {
        TimedLine.Word(start: 600 + Double($0.offset) * 3, end: 602.5 + Double($0.offset) * 3, text: $0.element)
    })
    let page = MeetingPage(
        title: "2026-11-10-0841",
        questions: "1. **Puhuja 1**: Emma? Other line: 00:10:00.\n    - [00:10:00] **Puhuja 1:** ... Ja Mitja, jääksä vähän sekunniksi tähän [epäselvä] vielä,\n    - [00:09:00] **Akira:** Joo.\n",
        transcript: "",
        lines: [TimedLine(start: 600.4, end: 601), line]
    ).html
    #expect(page.contains(##"Other line: <a class="t" href="#t-00-10-00" data-t="600">00:10:00</a>."##))
    #expect(page.contains(##"<a class="t clip asked" href="#t-00-10-00" data-t="615" data-end="635.5">00:10:00</a> <b>Puhuja 1:</b>"##))
    #expect(page.contains(##"<a class="t clip" href="#t-00-09-00" data-t="540" data-end="548">00:09:00</a> <b>Akira:</b> Joo."##))
    #expect(line.clip(of: "Aivan muuta puhetta tässä")?.clip == nil)
    #expect(line.clip(of: "Mitäs? Onko jotain akuuttia? ... vähän sekunniksi ...")?.clip == Clip(start: 600, end: 635.5))
}

@Test func playsAQuoteToTheEndOfItsSentenceAndAnEdgeMarksWords() {
    let heard = ["Joo.", "koska", "tässä", "VPN", "-pälin", "purkissa,", "että", "sitä", "on", "haettu."]
    let line = TimedLine(start: 0, end: 10, words: heard.enumerated().map {
        TimedLine.Word(start: Double($0.offset), end: Double($0.offset) + 0.8, text: $0.element)
    })
    #expect(line.clip(of: "...koska tässä VPN-[epäselvä]")?.clip == Clip(start: 1, end: 5.8))
    #expect(line.clip(of: "...[epäselvä] että sitä on haettu.")?.clip == Clip(start: 1, end: 9.8))
    #expect(line.clip(of: "koska tässä [?]")?.clip == Clip(start: 1, end: 5.8))
    #expect(line.clip(of: "Joo.")?.clip == Clip(start: 0, end: 0.8))
    #expect(line.clip(of: "Joo. [epäselvä]")?.clip == Clip(start: 0, end: 5.8))

    let said = ["saada", "pikkusen", "käytettävämmän", "kirjasinettomia,", "mitä", "siihen", "voisi", "vähän", "muokata.", "Joo,"]
    let clara = TimedLine(start: 0, end: 10, words: said.enumerated().map {
        TimedLine.Word(start: Double($0.offset) * 0.5, end: Double($0.offset) * 0.5 + 0.4, text: $0.element)
    })
    #expect(clara.clip(of: "...pikkusen käytettävämmän [epäselvä]")?.clip == Clip(start: 0.5, end: 4.4))
    #expect(clara.clip(of: "...pikkusen käytettävämmän kirjasinettomia, mitä")?.clip == Clip(start: 0.5, end: 4.4))
    #expect(clara.clip(of: "...siihen voisi vähän muokata [?].")?.clip == Clip(start: 2.5, end: 4.4))

    let ville = TimedLine(start: 0, end: 10, words: ["Eli", "siinä", "ei", "ole", "kellonajankarajoituksia.", "Nyt", "päivän", "määrän", "rajoitusta,", "mutta"].enumerated().map {
        TimedLine.Word(start: Double($0.offset), end: Double($0.offset) + 0.8, text: $0.element)
    })
    #expect(ville.clip(of: "Eli siinä ei ole kellonaikarajoituksia, on päivämäärärajoitus [?]")?.clip == Clip(start: 0, end: 8.8))
    #expect(ville.clip(of: "Eli siinä ei ole kellonaikarajoituksia, on päivämäärärajoitus [?],")?.clip == Clip(start: 0, end: 8.8))
    #expect(clara.clip(of: "...pikkusen käytettävämmän [epäselvä], mitä siihen,")?.clip == Clip(start: 0.5, end: 2.9))
}

@Test func givesEveryClipAnEndAndALoneWordRoomAround() {
    let late = TimedLine(start: 93.7, end: 111.5, words: [
        .init(start: 93.7, end: 93.9, text: "Oh,"), .init(start: 93.9, end: 94.2, text: "wow."),
        .init(start: 94.2, end: 94.4, text: "Mennään"), .init(start: 94.4, end: 94.9, text: "sinne."),
        .init(start: 110.1, end: 111.5, text: "Huomenta."),
    ])
    #expect(late.clip(of: "Oh, wow. Mennään sinne. Huomenta.")?.clip == Clip(start: 93.7, end: 94.9))
    let afterPause = TimedLine(start: 1330.9, end: 1355.5, words: [
        .init(start: 1330.9, end: 1331.5, text: "Tässä"), .init(start: 1331.5, end: 1331.8, text: "olisi"),
        .init(start: 1331.8, end: 1332, text: "jotain."), .init(start: 1350.2, end: 1350.8, text: "Tuossa"),
        .init(start: 1350.8, end: 1351.3, text: "sitten"), .init(start: 1351.3, end: 1351.5, text: "oli"),
        .init(start: 1351.5, end: 1351.7, text: "näitä"), .init(start: 1351.7, end: 1352.3, text: "muita"),
        .init(start: 1352.3, end: 1353, text: "huomioita"), .init(start: 1353, end: 1353.3, text: "vielä."),
        .init(start: 1354.7, end: 1354.9, text: "Mitä"), .init(start: 1354.9, end: 1355.1, text: "nyt"),
        .init(start: 1355.1, end: 1355.2, text: "on"), .init(start: 1355.2, end: 1355.5, text: "esiin?"),
        .init(start: 1362, end: 1362.5, text: "Joo."),
    ])
    let asked = "Tässä olisi jotain. Tuossa sitten oli näitä muita huomioita vielä. Mitä niistä nousee esiin [?]?"
    #expect(afterPause.clip(of: asked)?.clip == Clip(start: 1350.2, end: 1355.5))
    #expect(afterPause.clip(of: "Tässä olisi jotain [?]. Tuossa sitten oli näitä muita huomioita vielä.")?.clip == Clip(start: 1330.9, end: 1332))
    #expect(afterPause.clip(of: "Tässä olisi jotain. Tuossa sitten oli näitä muita huomioita vielä.")?.clip == Clip(start: 1330.9, end: 1332))
    let heardOtherwise = [
        TimedLine(start: 76.5, end: 79.5, words: [.init(start: 76.5, end: 79.5, text: "Siis mä venasin katsomassa sitä viestintää.")]),
        TimedLine(start: 77.5, end: 80, words: [.init(start: 77.5, end: 80, text: "Herran katsomassa.")]),
    ]
    #expect(TimedLine.clip(of: "Hoidatteko te, Taito?", at: 77, in: heardOtherwise) == Clip(start: 75.25, end: 81.25))
    #expect(TimedLine.clip(of: "Joo.", at: 300, in: []) == Clip(start: 300, end: 308))
    let joo = [TimedLine(start: 198.5, end: 199.5, words: [.init(start: 198.5, end: 199.5, text: "Joo,")])]
    #expect(TimedLine.clip(of: "Joo.", at: 198, in: joo) == Clip(start: 196, end: 202))
    let jan = TimedLine(start: 0, end: 10, words: ["Vanhassa", "managerissa", "on", "minuuttiin", "vaille", "puolta,", "jota", "jos", "sinulla", "on", "se", "kellonaika", "-vyöhykeongelma,", "niin"].enumerated().map {
        TimedLine.Word(start: Double($0.offset) * 0.5, end: Double($0.offset) * 0.5 + 0.4, text: $0.element)
    })
    #expect(jan.clip(of: "...Vanhassa Managerissa on minuuttia vaille puoli [?], ja kun siinä oli se aikavyöhykeongelma,")?.clip == Clip(start: 0, end: 6.4))
}

@Test func keepsToThePauseSideOfAskedWordsWhisperHeardOtherwise() {
    let jan = TimedLine(start: 261.59, end: 274.82, words: [
        .init(start: 261.59, end: 262.03, text: "Niin"), .init(start: 262.03, end: 262.07, text: "just."),
        .init(start: 262.53, end: 262.97, text: "Okei."), .init(start: 268.24, end: 268.96, text: "Sitten"),
        .init(start: 268.96, end: 269.1, text: "tuo"), .init(start: 269.1, end: 269.46, text: "kampanja"),
        .init(start: 269.46, end: 269.64, text: "on"), .init(start: 269.64, end: 269.76, text: "ollut"),
        .init(start: 269.76, end: 269.94, text: "tässä"), .init(start: 269.94, end: 270.4, text: "päättymissä."),
        .init(start: 270.98, end: 271.7, text: "Nämähän"), .init(start: 271.7, end: 272.8, text: "olitte"),
        .init(start: 272.8, end: 273.44, text: "tehneetkin"), .init(start: 273.44, end: 273.56, text: "jo"),
        .init(start: 273.56, end: 274.4, text: "taidolla"), .init(start: 274.4, end: 274.82, text: "sinne."),
    ])
    let asked = "Niin just. Okei. Sitten tuo kampanjan alkamis- ja päättymisajat [?]. Nämähän olitte tehneetkin jo Taidolla sinne."
    #expect(jan.clip(of: asked)?.clip == Clip(start: 268.24, end: 274.82))
    #expect(jan.clip(of: "Niin just. Okei. Sitten tuo kampanjan alkamis- ja päättymisajat [?].")?.clip == Clip(start: 268.24, end: 270.4))
}

@Test func countsTheAnsweredQuestionsInTheHeader() {
    let page = MeetingPage(title: "2026-12-03-0946", questions: "1. Kuka?\n2. Mitä?\n", transcript: "").html
    #expect(page.contains(#"<span id="progress"></span>"#))
    #expect(page.contains("Vastattu ${done} / ${asked.length}"))
    #expect(!MeetingPage(title: "2026-12-03-0946", transcript: "").html.contains(#"id="progress""#))
}

private func waitingMeeting(_ title: String, in root: URL, questions: String?, name: String? = nil) throws -> MeetingFolder {
    let meeting = MeetingFolder(url: root.appending(path: title))
    try FileManager.default.createDirectory(at: meeting.url, withIntermediateDirectories: true)
    try "# \(title)\n\n[00:00:06] **Puhuja 1:** Huomenta.\n".write(to: meeting.transcript, atomically: true, encoding: .utf8)
    try questions?.write(to: meeting.questions, atomically: true, encoding: .utf8)
    try name?.write(to: meeting.nameFile, atomically: true, encoding: .utf8)
    return meeting
}

@Test func gathersTheQuestionsOfEveryWaitingMeetingOnOnePage() throws {
    let root = try temporaryFolder()
    let weekly = try waitingMeeting("2026-12-03-0958", in: root, questions: "1. **Puhuja 1**: Jan?\n   - [00:00:06] **Puhuja 1:** Huomenta.\n2. Mitä?\n", name: "Viikkopalaveri")
    let checkIn = try waitingMeeting("2026-12-03-0946", in: root, questions: "1. Kuka?\n", name: "Sisäinen: meks status")
    _ = try waitingMeeting("2026-12-02-1500", in: root, questions: nil)
    for url in [weekly.listening, weekly.page, weekly.screen(1, from: 20), weekly.browserCopy(of: weekly.screen(1, from: 20))] {
        FileManager.default.createFile(atPath: url.path, contents: Data())
    }
    let page = AnswerPage(root: root).html
    let checkInFolder = try MeetingPage(meeting: checkIn).folder, weeklyFolder = try MeetingPage(meeting: weekly).folder

    let first = try #require(page.range(of: ##"<form class="answers" data-folder="\##(checkInFolder)" data-name="Sisäinen: meks status">"##))
    let second = try #require(page.range(of: ##"<form class="answers" data-folder="\##(weeklyFolder)" data-name="Viikkopalaveri">"##))
    #expect(first.lowerBound < second.lowerBound)
    #expect(!page.contains("2026-12-02-1500"))
    #expect(page.contains(##"<h2><span class="when">3.12.2026 klo 9.46</span> Sisäinen: meks status <span class="count"></span></h2>"##))
    #expect(page.contains(##"<a href="#m-2026-12-03-0958">3.12. klo 9.58</a>"##))
    #expect(page.contains(##"<textarea class="answer" data-q="1" data-key="\##(MeetingPage.answerKey("1. **Puhuja 1**: Jan?"))""##))
    #expect(page.contains(##"<a class="t clip asked" href="2026-12-03-0958/palaveri.html#t-00-00-06" data-t="6" data-end="14">00:00:06</a>"##))
    #expect(!page.contains(##"href="#t-"##))
    #expect(page.contains(##"<div class="player" data-part="1" hidden><span>3.12. klo 9.58</span><audio controls preload="metadata" src="2026-12-03-0958/palaveri.m4a"></audio></div>"##))
    #expect(page.components(separatedBy: "<audio").count == 2)
    #expect(page.contains(##"<div class="screens" data-part="1" hidden><video class="screen" muted preload="metadata" data-start="20" src="2026-12-03-0958/screen-1-20.mp4"></video></div>"##))
    #expect(page.contains(##"<iframe hidden src="2026-12-03-0958/palaveri.html#vastattavat"></iframe>"##))
    #expect(!page.contains("2026-12-03-0946/palaveri.html"))
    #expect(page.components(separatedBy: #"id="make-prompt""#).count == 2)
    #expect(page.contains(##"<span id="progress"></span> <button type="button" class="make-prompt">Kopioi vastaukset</button> <span class="prompt-status"></span>"##) && page.contains("<kbd>Ctrl+L</kbd>"))
    #expect(page.components(separatedBy: #"class="make-prompt""#).count == 3)
    #expect(page.contains(MeetingPage.script))
}

@Test func copiesEveryMeetingsAnswersAsTheirOwnPagesDoAndSharesThem() {
    let script = MeetingPage.script
    #expect(script.contains(#"const lines = ["litteroi, vastaukset palaveriin " + form.dataset.folder + name + ":"];"#))
    #expect(script.contains(#"prompt.value = blocks.join("\n\n");"#))
    #expect(script.contains(#"const key = form => "litteroi " + form.dataset.folder;"#))
    #expect(script.contains(##"const framed = window.parent !== window && location.hash === "#vastattavat";"##))
    #expect(script.contains(#"parent.postMessage({ litteroi: key(forms[0]), answers: saved(forms[0]) ?? {} }, "*");"#))
    #expect(script.contains(#"if (mine && (mine["@"] ?? 0) > (theirs["@"] ?? 0)) {"#))
    #expect(script.contains(#""@": Date.now() };"#))
    #expect(script.contains(##"if (link.getAttribute("href").startsWith("#")) history.replaceState"##))
}

@Test func rewritesTheOnePageAsMeetingsAreAnswered() throws {
    let root = try temporaryFolder()
    let meeting = try waitingMeeting("2026-12-03-1500", in: root, questions: "1. Kuka?\n", name: "Catch up")
    let url = try AnswerPage.write(in: root)
    #expect(url == root.appending(path: "vastattavat.html"))
    #expect(try String(contentsOf: url, encoding: .utf8).contains("Catch up"))
    try FileManager.default.removeItem(at: meeting.questions)
    try AnswerPage.write(in: root)
    let empty = try String(contentsOf: url, encoding: .utf8)
    #expect(empty.contains("<p>Ei vastattavia palavereita.</p>"))
    #expect(!empty.contains("Catch up") && !empty.contains("make-prompt") && !empty.contains(#"id="progress""#) && !empty.contains("<script>"))
}

@Test func ordersScreenVideosByTheSecondTheyStartAt() throws {
    let meeting = try MeetingFolder.create(in: try temporaryFolder())
    let older = meeting.url.appending(path: "screen-1.mov")
    for url in [meeting.screen(1, from: 130), meeting.screen(1, from: 20), older] {
        FileManager.default.createFile(atPath: url.path, contents: Data())
    }
    #expect(meeting.screens == [older, meeting.screen(1, from: 20), meeting.screen(1, from: 130)])
    #expect(MeetingFolder.start(of: meeting.browserCopy(of: meeting.screen(1, from: 130))) == 130)
    #expect(MeetingFolder.start(of: older) == 0)
    #expect(meeting.recordingMode == nil)
    try MeetingFolder.RecordingMode.audioAndVideo.rawValue.write(to: meeting.recordingModeFile, atomically: true, encoding: .utf8)
    #expect(meeting.recordingMode == .audioAndVideo)

    let page = MeetingPage(title: meeting.title, transcript: "", screens: ["screen-1-0.mp4", "screen-1-130.mp4"]).html
    #expect(page.contains(##"data-start="130" src="screen-1-130.mp4""##))
    #expect(page.contains(##"data-start="0" src="screen-1-0.mp4""##))
}

private func grey(_ level: Int32) -> CVPixelBuffer {
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, 640, 360, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                        [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
    CVPixelBufferLockBaseAddress(buffer!, [])
    for plane in 0..<2 {
        let bytes = CVPixelBufferGetBytesPerRowOfPlane(buffer!, plane) * CVPixelBufferGetHeightOfPlane(buffer!, plane)
        memset(CVPixelBufferGetBaseAddressOfPlane(buffer!, plane), plane == 0 ? level : 128, bytes)
    }
    CVPixelBufferUnlockBaseAddress(buffer!, [])
    return buffer!
}

/// Three seconds of a changing screen, then a still one until `seconds`, with the clock ticking
/// as the recorder's does.
private func record(_ writer: ScreenWriter, seconds: Int) throws {
    func time(_ seconds: Double) -> CMTime { CMTime(seconds: 1000 + seconds, preferredTimescale: 600) }
    for index in 0..<7 {
        writer.append(grey(Int32(40 + 20 * index)), at: time(Double(index) / 2))
        usleep(20_000)
    }
    for second in 4...seconds {
        writer.repeatLast(at: time(Double(second)))
        usleep(20_000)
    }
}

@Test func keepsAScreenVideoCutOffBeforeItIsFinished() async throws {
    let folder = try temporaryFolder()
    let url = folder.appending(path: "screen-1-0.mov")
    let writer = try ScreenWriter(url: url, width: 640, height: 360)
    try record(writer, seconds: 30)

    // What a crash leaves is the file as it is on disk now.
    let cut = folder.appending(path: "cut.mov")
    var kept = 0.0
    for _ in 0..<50 where kept < 15 {
        try await Task.sleep(for: .milliseconds(100))
        try? FileManager.default.removeItem(at: cut)
        try FileManager.default.copyItem(at: url, to: cut)
        kept = (try? await AVURLAsset(url: cut).load(.duration).seconds) ?? 0
    }
    #expect(kept >= 15)

    await writer.finish(at: CMTime(seconds: 1040, preferredTimescale: 600))
    let whole = try await AVURLAsset(url: url).load(.duration).seconds
    #expect(abs(whole - 40) < 1)
}

@Test func startsAScreenVideoAtTheSecondItIsNamedFor() async throws {
    let url = try temporaryFolder().appending(path: "screen-1-0.mov")
    let writer = try ScreenWriter(url: url, width: 640, height: 360, origin: CMTime(seconds: 997, preferredTimescale: 600))
    try record(writer, seconds: 10)
    await writer.finish(at: CMTime(seconds: 1010, preferredTimescale: 600))
    let asset = AVURLAsset(url: url)
    #expect(abs(try await asset.load(.duration).seconds - 13) < 0.5)
    let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
    reader.add(output)
    reader.startReading()
    // Samples come in decode order.
    let times = Set((0..<8).compactMap { _ in output.copyNextSampleBuffer()?.presentationTimeStamp.seconds }).sorted()
    #expect(times.count >= 2 && abs(times[0]) < 0.1 && abs(times[1] - 3) < 0.1)
}

@Test func carriesOnPastAScreenVideoThatDoesNotOpen() async throws {
    let meeting = try MeetingFolder.create(in: try temporaryFolder())
    let broken = meeting.screen(1, from: 0), whole = meeting.screen(1, from: 20)
    try Data(repeating: 7, count: 4096).write(to: broken)

    var unreadable: [URL] = []
    #expect(try await ScreenNames.read(meeting) { unreadable.append($0) } == nil)
    #expect(unreadable == [broken])

    let writer = try ScreenWriter(url: whole, width: 640, height: 360)
    try record(writer, seconds: 12)
    await writer.finish(at: CMTime(seconds: 1012, preferredTimescale: 600))
    unreadable = []
    #expect(try await ScreenNames.read(meeting) { unreadable.append($0) } == [])
    #expect(unreadable == [broken])

    unreadable = []
    try await MeetingMedia.export(meeting) { unreadable.append($0) }
    #expect(unreadable == [broken])
    #expect(!FileManager.default.fileExists(atPath: meeting.browserCopy(of: broken).path))
    #expect(FileManager.default.fileExists(atPath: meeting.browserCopy(of: whole).path))
    #expect(try MeetingPage(meeting: meetingWithTranscript(meeting)).screens == ["screen-1-20.mp4"])
}

private func meetingWithTranscript(_ meeting: MeetingFolder) throws -> MeetingFolder {
    try "".write(to: meeting.transcript, atomically: true, encoding: .utf8)
    return meeting
}

@Test func keepsOnlyNamesLongOnTheScreen() {
    #expect(ScreenNames.personName("Mitja Karhusaari (Guest)") == "Mitja Karhusaari")
    #expect(ScreenNames.personName("Anna-Liisa Mäki") == "Anna-Liisa Mäki")
    for line in ["Akira", "Enter Password", "Viral Vegans x Taito United", "SPRINT Review", "Tiistai 4.11."] {
        #expect(ScreenNames.personName(line) == nil)
    }
    let seen = [
        ScreenNames.Seen(name: "Mitja Karhusaari", first: 90, last: 1410, samples: 113),
        ScreenNames.Seen(name: "Mitia Karhusaari", first: 190, last: 1070, samples: 3),
        ScreenNames.Seen(name: "Clara Reichert", first: 60, last: 1410, samples: 118),
        ScreenNames.Seen(name: "Kickoff Notes", first: 450, last: 830, samples: 9),
        ScreenNames.Seen(name: "Ohi Menevä", first: 0, last: 60, samples: 7),
    ]
    #expect(ScreenNames.kept(seen, interval: 10) == [
        ScreenNames.Seen(name: "Clara Reichert", first: 60, last: 1410, samples: 118),
        ScreenNames.Seen(name: "Mitja Karhusaari", first: 90, last: 1410, samples: 116),
    ])
}

@Test func copiesAFinishedMeetingAsOneMarkdownFile() throws {
    let meeting = try MeetingFolder.create(in: try temporaryFolder())
    try "# Muistio \(meeting.title)\n\n## Puhujat\n\n- Puhuja 1: Clara.\n"
        .write(to: meeting.minutes, atomically: true, encoding: .utf8)
    try "# \(meeting.title)\n\n[00:00:06] **Clara:** Huomenta.\n\n[00:00:08] **Minä:** [ei puhetta]\n"
        .write(to: meeting.corrected, atomically: true, encoding: .utf8)
    let markdown = try meeting.markdown()
    #expect(markdown.hasPrefix("---\nmeeting: \(meeting.title)\nfolder: \(meeting.url.path)\n"))
    #expect(markdown.contains("\n# Muistio \(meeting.title)\n\n## Puhujat\n"))
    #expect(markdown.contains("\n## Litteraatti\n\n[00:00:06] **Clara:** Huomenta.\n\n[00:00:08] **Minä:** [ei puhetta]\n"))
    #expect(!markdown.contains("\n# \(meeting.title)\n"))
}

@Test func mixesBothTracksIntoOneFileForTheBrowser() async throws {
    let meeting = try MeetingFolder.create(in: try temporaryFolder())
    let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
    for url in [meeting.mic, meeting.call] {
        let writer = try TrackWriter(url: url)
        try writer.append(sine(format, seconds: 2))
        writer.close()
    }
    try await MeetingMedia.export(meeting)
    let duration = try await AVURLAsset(url: meeting.listening).load(.duration)
    #expect(abs(duration.seconds - 2) < 0.2)
    let written = try meeting.listening.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    try await MeetingMedia.export(meeting)
    #expect(try meeting.listening.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate == written)
}
