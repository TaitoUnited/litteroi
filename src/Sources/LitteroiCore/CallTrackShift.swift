import AVFoundation
import Foundation
import WhisperKit

/// Where a call track's time went wrong and by how much. A call track recorded before 7.12.2026
/// wrote the tap's cycles one after another from the first that came. It lost what the call played
/// before its device settled and ran short of the mic by that much, so its words came early beside
/// the mic's. Both tracks stop together, so the loss lies at the call track's start: in each five
/// minutes of the 3.12.2026 15:00 call, 3.2 s short, the user's words overlapped the call's least
/// with the call 2.5 s to 4 s later. The recorder of 7.12.2026 put each cycle at its host time, and
/// in that day's 15:35 call it wrote 17.8 s of silence where the devices changed 11 s in and the
/// mic lost 1.4 s, so the cycles after the change must have come stamped 16.4 s ahead of the clock:
/// the track ran long of the mic by as much, and the call's words after the gap came late.
public struct CallTrackShift: Equatable, Sendable {
    /// The sample of the call track from which on its sound moves.
    public let from: Int
    /// Silence added before `from` when positive, taken out before it when negative.
    public let samples: Int

    public var seconds: Float { Float(samples) / 16_000 }
    var fromSeconds: Float { Float(from) / 16_000 }

    /// A late start. Nil for a call track under 1 s short, which a recorder of 7.12.2026 or later
    /// may leave from gaps under half a second, and for one short by more than `lengthWarning` lets
    /// pass, which was recorded at the wrong rate.
    public init?(mic: Int, call: Int, sampleRate: Int = 16_000) {
        let short = mic - call
        guard short >= sampleRate, short <= max(10 * sampleRate, mic / 10) else { return nil }
        self.init(samples: short)
    }

    init(samples: Int, from: Int = 0) {
        self.samples = samples
        self.from = from
    }

    /// For a call track 1 s or more longer than the mic, by no more than a late start may be short,
    /// a cut of the excess from the end of each run of exact zeros as long, with sound after it: the
    /// recorder fills a gap with exact zeros, which a call seldom plays that long.
    public static func cuts(mic: Int, call: [Float], sampleRate: Int = 16_000) -> [CallTrackShift] {
        let excess = call.count - mic
        guard excess >= sampleRate, excess <= max(10 * sampleRate, mic / 10) else { return [] }
        var cuts: [CallTrackShift] = []
        var zeros = 0
        for (index, sample) in call.enumerated() {
            guard sample != 0 else {
                zeros += 1
                continue
            }
            if zeros >= excess { cuts.append(CallTrackShift(samples: -excess, from: index)) }
            zeros = 0
        }
        return cuts
    }

    /// Puts the call track of a transcribed meeting on the mic's clock and moves its lines by as
    /// much in the transcript, `korjattu.md`, and the times `muistio.md` and `kysymykset.md` cite,
    /// unless the move would put the user's words more over the call's, which a loss elsewhere in
    /// the call would. `report` gets each finding as the command prints it.
    public static func retime(_ meeting: MeetingFolder, report: (String) -> Void) throws {
        guard [.transcribed, .finished].contains(meeting.stage), FileManager.default.fileExists(atPath: meeting.call.path) else {
            throw refused("Kansiossa ei ole litteroitua palaveria, jolla on puhelun raita: \(meeting.url.path)")
        }
        let mic = Int(try AVAudioFile(forReading: meeting.mic).length)
        let call = Int(try AVAudioFile(forReading: meeting.call).length)
        if call - mic >= 16_000 {
            report("Puhelun raita on \(decimal(Float(call - mic) / 16_000)) s mikrofonin raitaa pidempi, joten siihen on "
                + "kirjoitettu liikaa hiljaisuutta.")
            try cut(meeting, mic: mic, report: report)
            return
        }
        guard let late = CallTrackShift(mic: mic, call: call) else {
            report("Puhelun raita on ajoissa: \(decimal(Float(mic - call) / 16_000)) s mikrofonin raitaa lyhyempi.")
            return
        }
        report("Puhelun raita on \(decimal(late.seconds)) s mikrofonin raitaa lyhyempi, joten se alkoi myöhässä.")
        let transcript = try Transcript.read(meeting.transcriptJSON)
        let callAudio = try AudioProcessor.loadAudioAsFloatArray(fromPath: meeting.call.path)
        let callHasSound = MeetingTranscriber.hasSound(callAudio)
        let fromCall = fromCall(transcript, callHasSound: callHasSound)
        if callHasSound {
            let micAudio = try AudioProcessor.loadAudioAsFloatArray(fromPath: meeting.mic.path)
            let ahead = aheadOfMic(mic: micAudio, call: callAudio, upTo: late.seconds).sorted()
            if let median = ahead.isEmpty ? nil : ahead[ahead.count / 2] {
                report("Raitojen äänet vastaavat toisiaan \(ahead.count) puolen minuutin jaksossa, ja niissä puhelun raita on "
                    + "mikrofonia edellä \(decimal(ahead.first!))-\(decimal(ahead.last!)) s, mediaanilla \(decimal(median)) s.")
                guard (late.seconds - 2...late.seconds + 1.5).contains(median) else {
                    throw refused("Raitojen äänet eivät vastaa toisiaan \(decimal(late.seconds)) s:n siirrolla, joten puhelun raita on "
                        + "luultavasti hukannut ääntä muualla kuin alussa. Palaveri jäi ennalleen.")
                }
            }
        }
        if fromCall.contains(true), fromCall.contains(false) {
            let before = overlap(transcript, fromCall: fromCall, shift: 0)
            let after = overlap(transcript, fromCall: fromCall, shift: late.seconds)
            let best = stride(from: Float(-1), through: late.seconds + 3, by: 0.1)
                .map { (shift: $0, overlap: overlap(transcript, fromCall: fromCall, shift: $0)) }
                .min { $0.overlap < $1.overlap }!
            report("Käyttäjän ja puhelun sanat menevät päällekkäin \(decimal(before)) s siirtämättä, \(decimal(after)) s "
                + "siirrettynä \(decimal(late.seconds)) s ja vähiten, \(decimal(best.overlap)) s, siirrettynä \(decimal(best.shift)) s.")
            guard after <= before else {
                throw refused("Siirto lisäisi päällekkäisyyttä, joten puhelun raita on luultavasti hukannut ääntä muualla kuin alussa. Palaveri jäi ennalleen.")
            }
        }
        try late.write(meeting, transcript: transcript, fromCall: fromCall, report: report)
        report("Puhelun raidan alkuun lisättiin \(decimal(late.seconds)) s hiljaisuutta, ja \(fromCall.filter { $0 }.count) "
            + "puhelun puheenvuoroa siirtyi yhtä paljon myöhemmäksi. Ääni sekoitetaan uudelleen, kun palaverin sivu kirjoitetaan.")
    }

    /// Takes the excess of a call track longer than the mic out of the run of zeros whose cut puts
    /// the user's words least over the call's, unless no cut puts them less over than before.
    private static func cut(_ meeting: MeetingFolder, mic: Int, report: (String) -> Void) throws {
        let transcript = try Transcript.read(meeting.transcriptJSON)
        let callAudio = try AudioProcessor.loadAudioAsFloatArray(fromPath: meeting.call.path)
        let fromCall = fromCall(transcript, callHasSound: MeetingTranscriber.hasSound(callAudio))
        let cuts = cuts(mic: mic, call: callAudio)
        guard fromCall.contains(true), fromCall.contains(false), !cuts.isEmpty else {
            throw refused("Puhelun raidassa ei ole ylimääräisen hiljaisuuden mittaista hiljaista kohtaa, jonka jälkeen kuuluu puhelun "
                + "ja käyttäjän puhetta, tai raita on yli kymmenyksen liian pitkä. Palaveri jäi ennalleen.")
        }
        let before = overlap(transcript, fromCall: fromCall, shift: 0)
        let best = cuts.map { (cut: $0, overlap: overlap(transcript, fromCall: fromCall, shift: $0.seconds, from: $0.fromSeconds)) }
            .min { $0.overlap < $1.overlap }!
        report("Käyttäjän ja puhelun sanat menevät päällekkäin \(decimal(before)) s siirtämättä ja \(decimal(best.overlap)) s, kun "
            + "hiljaisuutta poistetaan \(decimal(-best.cut.seconds)) s ennen raidan kohtaa \(Transcript.timestamp(best.cut.fromSeconds)).")
        guard best.overlap < before else {
            throw refused("Poisto ei vähentäisi päällekkäisyyttä, joten ylimääräinen ääni on luultavasti muualla. Palaveri jäi ennalleen.")
        }
        try best.cut.write(meeting, transcript: transcript, fromCall: fromCall, report: report)
        let moved = zip(transcript.utterances, fromCall).filter { $1 && $0.start >= best.cut.fromSeconds }.count
        report("Puhelun raidasta poistettiin \(decimal(-best.cut.seconds)) s hiljaisuutta, ja \(moved) puhelun puheenvuoroa sen jälkeen "
            + "siirtyi yhtä paljon aiemmaksi. Ääni sekoitetaan uudelleen, kun palaverin sivu kirjoitetaan.")
    }

    private static func refused(_ reason: String) -> CocoaError {
        CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: reason])
    }

    /// Moves the call track and its lines in the transcript, `korjattu.md` and the times
    /// `muistio.md` and `kysymykset.md` cite, and deletes the page's mix, which `page` makes again.
    private func write(_ meeting: MeetingFolder, transcript: Transcript, fromCall: [Bool], report: (String) -> Void) throws {
        try apply(to: meeting.call)
        let shifted = shifted(transcript, fromCall: fromCall)
        try shifted.writeJSON(to: meeting.transcriptJSON)
        let title = (try? String(contentsOf: meeting.transcript, encoding: .utf8))?.split(separator: "\n").first
            .map { String($0.dropFirst(2)) } ?? meeting.url.lastPathComponent
        try shifted.markdown(title: title).write(to: meeting.transcript, atomically: true, encoding: .utf8)
        var changed = ["transcript.json", "transcript.md"]
        let moves = moves(transcript, fromCall: fromCall)
        if !moves.isEmpty, let corrected = try? String(contentsOf: meeting.corrected, encoding: .utf8) {
            let wholeCall = !fromCall.contains(false)
            let moved = moved(corrected: corrected, moves: moves) { wholeCall || !SpeakerLabels.own.contains($0) }
            try moved.text.write(to: meeting.corrected, atomically: true, encoding: .utf8)
            changed.append("korjattu.md")
            for file in [meeting.minutes, meeting.questions] {
                guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
                try Self.retimed(text, by: moved.times).write(to: file, atomically: true, encoding: .utf8)
                changed.append(file.lastPathComponent)
                let left = Set(text.matches(of: #/\d{2}:\d{2}:\d{2}/#).map { String($0.output) }).intersection(moved.split)
                if !left.isEmpty {
                    report("\(file.lastPathComponent): ajat \(left.sorted().joined(separator: ", ")) jäivät ennalleen, koska "
                        + "samalla sekunnilla alkaa sekä käyttäjän että puhelun rivi.")
                }
            }
        }
        try? FileManager.default.removeItem(at: meeting.listening)
        report("Muuttuivat: \(changed.joined(separator: ", ")).")
    }

    /// For each half minute whose levels on the two tracks match by 0.4 or more, how many seconds
    /// the call track runs ahead of the mic. What the Mac's speakers played reaches the mic about
    /// 0.2 s after the call track had it, and a room on the call reaches the call 0.1 s to 2 s after
    /// the mic, so either puts a late call track about its shortfall ahead.
    static func aheadOfMic(mic: [Float], call: [Float], upTo seconds: Float) -> [Float] {
        let micLevels = RoomOnCall.envelope(mic)
        let callLevels = RoomOnCall.envelope(call)
        let perSecond = Float(16_000 / RoomOnCall.frame)
        let farthest = Int((seconds + 2.5) * perSecond)
        var ahead: [Float] = []
        for start in stride(from: 0, to: min(micLevels.count, callLevels.count) - RoomOnCall.block + 1, by: RoomOnCall.block) {
            let best = (-farthest...RoomOnCall.echo)
                .map { (lag: $0, correlation: RoomOnCall.correlation(micLevels, callLevels, from: start, lag: $0)) }
                .max { $0.correlation < $1.correlation }!
            if best.correlation >= RoomOnCall.alike { ahead.append(Float(-best.lag) / perSecond) }
        }
        return ahead
    }

    private static func decimal(_ value: Float) -> String {
        String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",")
    }

    /// Which lines came from the call track: none in a room meeting or without call sound, all in
    /// a room on the call, and at a desk every line but the user's own.
    public static func fromCall(_ transcript: Transcript, callHasSound: Bool, own: Set<String>? = nil) -> [Bool] {
        let own = own ?? SpeakerLabels.own
        return transcript.utterances.map { utterance in
            guard callHasSound, transcript.room == nil else { return false }
            return transcript.roomOnCall != nil || !own.contains(utterance.speaker)
        }
    }

    /// The transcript with the call's lines from `from` on this much later, in time order.
    public func shifted(_ transcript: Transcript, fromCall: [Bool]) -> Transcript {
        var result = transcript
        for index in result.utterances.indices where fromCall[index] && result.utterances[index].start >= fromSeconds {
            result.utterances[index].start += seconds
            result.utterances[index].end += seconds
            result.utterances[index].words = result.utterances[index].words?.map {
                Word(start: $0.start + seconds, end: $0.end + seconds, text: $0.text)
            }
        }
        result.utterances = result.utterances.enumerated()
            .sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }
            .map(\.element)
        return result
    }

    /// The seconds the user's words overlap the call's with the call's lines from `from` on `shift` later.
    public static func overlap(_ transcript: Transcript, fromCall: [Bool], shift: Float, from: Float = 0) -> Float {
        func frames(call: Bool) -> Set<Int> {
            var frames = Set<Int>()
            for (utterance, isCall) in zip(transcript.utterances, fromCall) where isCall == call {
                let shift = call && utterance.start >= from ? shift : 0
                for word in utterance.words ?? [Word(start: utterance.start, end: utterance.end, text: "")] {
                    let first = Int((word.start + shift) * 10)
                    frames.formUnion(first...max(first, Int((word.end + shift) * 10)))
                }
            }
            return frames
        }
        return Float(frames(call: false).intersection(frames(call: true)).count) / 10
    }

    /// Writes this much silence into the track before `from`, or takes this much out before it, in
    /// the track's own format, and keeps its dates, which tell how long the recording ran.
    public func apply(to track: URL) throws {
        let files = FileManager.default
        let dates = try track.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        let draft = track.deletingLastPathComponent().appending(path: ".\(UUID().uuidString).caf")
        defer { try? files.removeItem(at: draft) }
        try autoreleasepool {
            let source = try AVAudioFile(forReading: track, commonFormat: .pcmFormatFloat32, interleaved: false)
            let target = try AVAudioFile(forWriting: draft, settings: source.fileFormat.settings,
                                         commonFormat: .pcmFormatFloat32, interleaved: false)
            let chunk = 160_000
            guard let buffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: AVAudioFrameCount(chunk)) else {
                throw CocoaError(.fileWriteUnknown)
            }
            func copy(until end: AVAudioFramePosition) throws {
                while source.framePosition < end {
                    try source.read(into: buffer, frameCount: AVAudioFrameCount(min(AVAudioFramePosition(chunk), end - source.framePosition)))
                    try target.write(from: buffer)
                }
            }
            try copy(until: AVAudioFramePosition(min(from, from + samples)))
            for start in stride(from: 0, to: samples, by: chunk) {
                let count = min(chunk, samples - start)
                buffer.floatChannelData![0].update(repeating: 0, count: count)
                buffer.frameLength = AVAudioFrameCount(count)
                try target.write(from: buffer)
            }
            source.framePosition = AVAudioFramePosition(from)
            try copy(until: source.length)
        }
        _ = try files.replaceItemAt(track, withItemAt: draft)
        try files.setAttributes([.creationDate: dates.creationDate as Any, .modificationDate: dates.contentModificationDate as Any]
            .filter { $0.value is Date }, ofItemAtPath: track.path)
    }

    /// Each old time a line of the call from `from` on starts at, to its new one.
    public func moves(_ transcript: Transcript, fromCall: [Bool]) -> [String: String] {
        var moves: [String: String] = [:]
        for (utterance, isCall) in zip(transcript.utterances, fromCall) where isCall && utterance.start >= fromSeconds {
            let old = Transcript.timestamp(utterance.start)
            if moves[old] == nil { moves[old] = Transcript.timestamp(utterance.start + seconds) }
        }
        return moves
    }

    /// `korjattu.md` with each of the call's lines at its new time, in time order. `moves` takes a
    /// line's old time to its transcript line's new one, and a line no transcript line starts at
    /// moves by `seconds` when it starts after `from`. Also returns each old time all of whose lines moved to one new time, and
    /// those whose lines went to two, where a time the minutes cite cannot tell which it meant.
    public func moved(corrected: String, moves: [String: String], isCall: (String) -> Bool)
        -> (text: String, times: [String: String], split: Set<String>) {
        var head: [Substring] = []
        var entries: [(time: String, lines: [Substring])] = []
        var targets: [String: Set<String>] = [:]
        for line in corrected.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let match = line.prefixMatch(of: #/\[(\d{2}:\d{2}:\d{2})\] \*\*(.+?):\*\*/#) else {
                if entries.isEmpty { head.append(line) } else { entries[entries.count - 1].lines.append(line) }
                continue
            }
            let old = String(match.output.1)
            let new = !isCall(String(match.output.2)) ? old
                : moves[old] ?? (Self.seconds(of: old) + 0.5 >= fromSeconds ? Transcript.timestamp(Self.seconds(of: old) + 0.5 + seconds) : old)
            targets[old, default: []].insert(new)
            entries.append((new, [line.replacing(old, with: new, maxReplacements: 1)]))
        }
        let sorted = entries.enumerated().sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }.map(\.element)
        let text = (head + sorted.flatMap(\.lines)).joined(separator: "\n")
        let times = targets.compactMapValues { $0.count == 1 ? $0.first : nil }.filter { $0.key != $0.value }
        return (text, times, Set(targets.filter { $0.value.count > 1 }.keys))
    }

    /// `text` with each time `times` names replaced, as the minutes cite the lines.
    public static func retimed(_ text: String, by times: [String: String]) -> String {
        text.replacing(#/\d{2}:\d{2}:\d{2}/#) { times[String($0.output)] ?? String($0.output) }
    }

    static func seconds(of time: String) -> Float {
        time.split(separator: ":").compactMap { Float($0) }.reduce(0) { $0 * 60 + $1 }
    }
}
