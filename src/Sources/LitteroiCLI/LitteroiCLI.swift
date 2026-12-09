import AppKit
import ArgumentParser
import LitteroiCore

@main
struct LitteroiCLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "litteroi-cli",
        abstract: "Litteroi suomenkielisen palaverin äänitiedostoista.",
        subcommands: [Transcribe.self, TranscribePending.self, Live.self, Words.self, Retime.self, Names.self, Speakers.self, Status.self, Page.self, Export.self, Shot.self, PDF.self],
        defaultSubcommand: Transcribe.self
    )
}

struct Transcribe: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Litteroi palaverikansion tai äänitiedostot.")

    @Argument(help: "Litteroin palaverikansio tai mikrofonin äänitiedosto. Ilman --call-raitaa puhujat erotellaan mikrofonista.")
    var input: String

    @Option(help: "Puhelun äänitiedosto (Teams, Meet, Slack). Mikrofoni merkitään silloin käyttäjän etunimellä.")
    var call: String?

    @Option(help: "Kansio, johon transcript.md ja transcript.json kirjoitetaan. Palaverikansiolle kansio itse.")
    var output: String?

    @Option(help: "Kansio, johon mallit ladataan.")
    var models: String?

    mutating func run() async throws {
        let inputURL = URL(filePath: input)
        var isFolder: ObjCBool = false
        FileManager.default.fileExists(atPath: inputURL.path, isDirectory: &isFolder)
        let mic: URL
        var callURL = call.map { URL(filePath: $0) }
        let folder: URL
        let title: String
        var span: TimeInterval?
        var screenMeeting: MeetingFolder?
        if isFolder.boolValue {
            let meeting = MeetingFolder(url: inputURL)
            mic = meeting.mic
            if callURL == nil, FileManager.default.fileExists(atPath: meeting.call.path) {
                callURL = meeting.call
            }
            folder = output.map { URL(filePath: $0) } ?? meeting.url
            title = meeting.title
            span = meeting.span
            if output == nil { screenMeeting = meeting }
        } else {
            guard let output else { throw ValidationError("Anna --output, kun litteroit äänitiedoston.") }
            mic = inputURL
            folder = URL(filePath: output)
            title = inputURL.deletingPathExtension().lastPathComponent
        }

        try await transcribe(mic: mic, call: callURL, span: span, into: folder, title: title, models: models)
        if let screenMeeting {
            try await readScreenNames(screenMeeting)
            try await readScreenSpeakers(screenMeeting)
        }
    }
}

struct TranscribePending: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "transcribe-pending",
        abstract: "Litteroi litteroimattomat palaverit yksi kerrallaan. Käynnissä olevaa nauhoitusta ei kosketa."
    )

    @Option(help: "Litteroin kansio.")
    var root: String?

    @Option(help: "Kansio, johon mallit ladataan.")
    var models: String?

    mutating func run() async throws {
        var meetings = MeetingFolder.pending(in: root.map { URL(filePath: $0) } ?? MeetingFolder.defaultRoot)
        // While the app runs, it is recording the newest meeting.
        if appRunning {
            meetings = Array(meetings.dropLast())
        }
        var failed = false
        for meeting in meetings {
            let call = FileManager.default.fileExists(atPath: meeting.call.path) ? meeting.call : nil
            do {
                try await transcribe(mic: meeting.mic, call: call, span: meeting.span, into: meeting.url, title: meeting.title, models: models)
                try await readScreenNames(meeting)
                try await readScreenSpeakers(meeting)
            } catch {
                FileHandle.standardError.write(Data("\(meeting.title): \(error.localizedDescription)\n".utf8))
                failed = true
            }
        }
        if failed { throw ExitCode.failure }
    }
}

struct Live: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Litteroi käynnissä olevaa nauhoitusta sitä mukaa kuin se etenee, noin puoli minuuttia perässä, ja kirjoittaa tekstin ilman puhujia tiedostoon live.md. Päättyy nauhoituksen kanssa. Koko litterointi puhujineen tehdään sen jälkeen kuten ennenkin."
    )

    @Argument(help: "Palaverikansio tai mikrofonin äänitiedosto. Ilman sitä palaveri, jota nauhoitetaan.")
    var input: String?

    @Option(help: "Palaverin sekunti, josta aloitetaan. Teksti lisätään silloin tiedoston loppuun.")
    var from: Double = 0

    @Option(help: "Tiedosto, johon teksti kirjoitetaan. Palaverikansiolle oletuksena sen live.md.")
    var output: String?

    @Option(help: "Kansio, johon mallit ladataan.")
    var models: String?

    mutating func run() async throws {
        let meeting: MeetingFolder?
        let track: URL
        if let input {
            var isFolder: ObjCBool = false
            FileManager.default.fileExists(atPath: input, isDirectory: &isFolder)
            meeting = isFolder.boolValue ? MeetingFolder(url: URL(filePath: input)) : nil
            track = meeting?.mic ?? URL(filePath: input)
        } else {
            guard appRunning, let recorded = MeetingFolder.all().last, recorded.recordingMode != nil else {
                throw ValidationError("Mitään ei nauhoiteta. Anna palaverikansio.")
            }
            meeting = recorded
            track = recorded.mic
        }
        guard let target = output.map({ URL(filePath: $0) }) ?? meeting?.live else {
            throw ValidationError("Anna --output, kun litteroit äänitiedoston.")
        }
        let transcriber = models.map { MeetingTranscriber(modelsFolder: URL(filePath: $0)) } ?? MeetingTranscriber()
        FileHandle.standardError.write(Data("Teksti: \(target.path)\n".utf8))
        try await LiveTranscriber(transcriber: transcriber).follow(
            track,
            from: from,
            into: target,
            title: meeting?.title ?? track.deletingPathExtension().lastPathComponent,
            recording: { meeting?.recordingMode != nil && appRunning },
            line: { print($0); fflush(stdout) },
            progress: { FileHandle.standardError.write(Data("\($0)...\n".utf8)) }
        )
        FileHandle.standardError.write(Data("Nauhoitus päättyi: \(target.path)\n".utf8))
    }
}

private var appRunning: Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: "fi.taitounited.litteroi").isEmpty
}

private func transcribe(mic: URL, call: URL?, span: TimeInterval?, into folder: URL, title: String, models: String?) async throws {
    let transcriber = models.map { MeetingTranscriber(modelsFolder: URL(filePath: $0)) } ?? MeetingTranscriber()
    let started = Date()
    let transcript = try await transcriber.transcribe(mic: mic, call: call, span: span) { step in
        FileHandle.standardError.write(Data("\(step)...\n".utf8))
    } warning: { warning in
        FileHandle.standardError.write(Data("Varoitus, \(title): \(warning)\n".utf8))
    }
    try transcript.write(to: folder, title: title)
    let seconds = Int(Date().timeIntervalSince(started))
    print("\(transcript.utterances.count) puheenvuoroa, \(seconds) s: \(folder.appending(path: "transcript.md").path)")
}

struct Words: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Lisää sanojen ajat palaverin transcript.json-tiedostoon, kun palaveri on litteroitu ennen kuin ne tallennettiin. Litteroi äänen uudelleen eikä muuta litteraatin tekstiä tai aikaleimoja. Sivun pätkät alkavat sen jälkeen lainatusta kohdasta."
    )

    @Argument(help: "Palaverikansio.")
    var folder: String

    @Option(help: "Kansio, johon mallit ladataan.")
    var models: String?

    mutating func run() async throws {
        let meeting = MeetingFolder(url: URL(filePath: folder))
        let transcript = try Transcript.read(meeting.transcriptJSON)
        guard !transcript.utterances.contains(where: { $0.words != nil }) else {
            print("Sanojen ajat ovat jo tiedostossa: \(meeting.transcriptJSON.path)")
            return
        }
        let transcriber = models.map { MeetingTranscriber(modelsFolder: URL(filePath: $0)) } ?? MeetingTranscriber()
        let call = FileManager.default.fileExists(atPath: meeting.call.path) ? meeting.call : nil
        let timed = try await transcriber.addingWords(to: transcript, mic: meeting.mic, call: call) { step in
            FileHandle.standardError.write(Data("\(step)...\n".utf8))
        }
        try timed.writeJSON(to: meeting.transcriptJSON)
        let found = timed.utterances.filter { $0.words != nil }.count
        print("Sanojen ajat \(found) puheenvuorolle \(timed.utterances.count):stä: \(meeting.transcriptJSON.path)")
    }
}

struct Retime: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Korjaa puhelun ajoituksen, kun puhelun raita on eri mittainen kuin mikrofonin raita. Ennen 7.12.2026 puhelun raita alkoi myöhässä ja jäi lyhyemmäksi, joten puhelun puhe kuului liian aikaisin: komento lisää raidan alkuun puuttuvan hiljaisuuden. 7.12.2026 käyttöön otettu nauhuri saattoi kirjoittaa laitteen vaihtuessa liikaa hiljaisuutta, jolloin raita on pidempi ja puhe kuuluu sen jälkeen liian myöhään: komento poistaa ylimääräisen hiljaisuuden siitä hiljaisesta kohdasta, jonka poisto vähentää päällekkäisyyttä eniten. Siirtää puhelun puheenvuorot yhtä paljon tiedostoissa transcript.json, transcript.md, korjattu.md, muistio.md ja kysymykset.md. Tulostaa siirron ja sen, kuinka paljon puheenvuorot menevät päällekkäin ennen sitä ja sen jälkeen, ja jättää palaverin ennalleen, jos siirto lisäisi päällekkäisyyttä."
    )

    @Argument(help: "Litteroitu palaverikansio.")
    var folder: String

    func run() throws {
        try CallTrackShift.retime(MeetingFolder(url: URL(filePath: folder))) { print($0) }
    }
}

struct Names: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Lukee näyttövideoista osallistujien nimet tällä Macilla ja kirjoittaa ne tiedostoon nimet-ruudulla.txt: nimi, ensimmäinen ja viimeinen kerta ruudulla sekä luettujen kuvien määrä. Litteroi tekee tämän itse."
    )

    @Argument(help: "Palaverikansio.")
    var folder: String

    mutating func run() async throws {
        try await readScreenNames(MeetingFolder(url: URL(filePath: folder)))
    }
}

/// A meeting recorded without its screens gets no names file, and neither does one whose screen
/// videos cannot be opened: an empty file would say that the screens showed no names.
private func readScreenNames(_ meeting: MeetingFolder) async throws {
    guard !meeting.screens.isEmpty else { return }
    FileHandle.standardError.write(Data("Luetaan nimiä näytöiltä...\n".utf8))
    guard let seen = try await ScreenNames.read(meeting, unreadable: { warnUnreadable($0, in: meeting) }) else { return }
    try ScreenNames.write(seen, to: meeting)
    print("\(seen.count) nimeä ruudulla: \(meeting.screenNames.path)")
}

struct Speakers: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Lukee näyttövideoista tällä Macilla, kenen ruudussa Meet näytti ääntä, ruudun mittarista tai mittarittoman ruudun kehyksestä, ja kirjoittaa tiedostoon puhujat-ruudulla.txt, kenen ruutu näytti ääntä kunkin puhujan ja rivin aikana. Litteroi tekee tämän itse."
    )

    @Argument(help: "Palaverikansio.")
    var folder: String

    mutating func run() async throws {
        let meeting = MeetingFolder(url: URL(filePath: folder))
        try await readScreenSpeakers(meeting) { warnUnreadable($0, in: meeting) }
    }
}

/// Like the names, written only for a meeting whose screen videos open. The names are read first
/// and warn about a video that does not, so this warns only when run on its own.
private func readScreenSpeakers(_ meeting: MeetingFolder, unreadable: (URL) -> Void = { _ in }) async throws {
    guard !meeting.screens.isEmpty else { return }
    let transcript = try Transcript.read(meeting.transcriptJSON)
    FileHandle.standardError.write(Data("Luetaan näytöiltä, kenen ruudussa näkyi ääntä...\n".utf8))
    guard let sightings = try await ScreenSpeakers.read(meeting, unreadable: unreadable) else { return }
    try ScreenSpeakers.report(for: transcript, from: sightings).write(to: meeting.screenSpeakers, atomically: true, encoding: .utf8)
    func seconds(meter: Bool) -> Int { Int(sightings.filter { $0.meter == meter }.reduce(0) { $0 + $1.end - $1.start }) }
    print("Ruudun mittari näytti ääntä \(seconds(meter: true)) s ja mittariton ruutu oli kehystetty \(seconds(meter: false)) s: \(meeting.screenSpeakers.path)")
}

private func warnUnreadable(_ screen: URL, in meeting: MeetingFolder) {
    FileHandle.standardError.write(Data("Varoitus, \(meeting.title): näyttövideo \(screen.lastPathComponent) ei aukea, joten se jää pois.\n".utf8))
}

struct Status: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Listaa palaverit vaiheineen: nauhoitetaan (ääni tai ääni ja video), litteroimatta, litteroitu (odottaa Claudea) tai valmis, sitten kansio, nauhoituksen pituus, kun ääni on tallessa, ja palaverin nimi, kun se tiedetään."
    )

    @Option(help: "Litteroin kansio.")
    var root: String?

    func run() {
        let meetings = MeetingFolder.all(in: root.map { URL(filePath: $0) } ?? MeetingFolder.defaultRoot)
        // While the app runs, it is recording the newest meeting.
        let recorded = appRunning ? meetings.last : nil
        for meeting in meetings {
            let stage = meeting == recorded ? meeting.recordingMode.map { "nauhoitetaan (\($0.rawValue))" } : nil
            print([stage ?? meeting.stage!.rawValue, meeting.url.path, meeting.duration.map(length), meeting.name]
                .compactMap { $0 }.joined(separator: "\t"))
        }
    }

    private func length(_ duration: TimeInterval) -> String {
        duration < 60 ? "\(Int(duration)) s" : "\(Int((duration / 60).rounded())) min"
    }
}

struct Page: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Kirjoittaa palaverin sivun palaveri.html: kysymykset, muistio ja koko litteraatti, jonka aikaleimat soittavat palaverin äänen. Kirjoittaa myös palaverikansioiden viereen sivun vastattavat.html, jolla ovat kaikkien vastausta odottavien palaverien kysymykset. Tulostaa molempien sivujen osoitteet."
    )

    @Argument(help: "Palaverikansio.")
    var folder: String

    mutating func run() async throws {
        let meeting = MeetingFolder(url: URL(filePath: folder))
        try await MeetingMedia.export(meeting) { warnUnreadable($0, in: meeting) }
        try MeetingPage(meeting: meeting).html.write(to: meeting.page, atomically: true, encoding: .utf8)
        print(meeting.page.absoluteString)
        print(try AnswerPage.write(in: meeting.url.absoluteURL.deletingLastPathComponent()).absoluteString)
    }
}

struct Export: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Kirjoittaa valmiin palaverin muistion ja korjatun litteraatin yhdeksi Markdown-tiedostoksi <palaveri>.md kansioon, josta Claude Code -istunnot lukevat sen. Tulostaa tiedoston polun."
    )

    @Argument(help: "Palaverikansio.")
    var folder: String

    @Argument(help: "Kansio, johon tiedosto kirjoitetaan, kuten ~/.claude/projects/<projekti>/meetings.")
    var destination: String

    func run() throws {
        let meeting = MeetingFolder(url: URL(filePath: folder))
        guard meeting.stage == .finished, FileManager.default.fileExists(atPath: meeting.corrected.path) else {
            throw ValidationError("Palaveri ei ole valmis: siltä puuttuu muistio.md tai korjattu.md.")
        }
        let target = URL(filePath: destination)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let file = target.appending(path: "\(meeting.title).md")
        try meeting.markdown().write(to: file, atomically: true, encoding: .utf8)
        print(file.path)
    }
}

struct Shot: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Tallentaa näyttövideon ruudun annetuilta hetkiltä JPEG-kuviksi palaverikansion kuvat-kansioon, jotta skill voi katsoa ne ennen kuin lisää ne kuvat.txt:hen PDF:ää varten. Tulostaa kunkin kuvan polun."
    )

    @Argument(help: "Palaverikansio.")
    var folder: String

    @Argument(help: "Hetket muodossa hh:mm:ss, rajattuna hh:mm:ss@vasen,ylä,leveys,korkeus osuuksina ruudusta, kuten 00:12:34@0,0.08,0.78,0.85.")
    var moments: [String]

    func run() async throws {
        let meeting = MeetingFolder(url: URL(filePath: folder))
        try FileManager.default.createDirectory(at: meeting.shotFolder, withIntermediateDirectories: true)
        for moment in moments {
            guard let shot = MeetingShot.argument(moment) else { throw ValidationError("Hetki ei ole muotoa hh:mm:ss: \(moment)") }
            guard let jpeg = await meeting.frame(shot) else {
                print("Varoitus: mikään näyttövideo ei kata hetkeä \(shot.time).")
                continue
            }
            let file = meeting.shotFolder.appending(path: shot.time.replacingOccurrences(of: ":", with: "") + (shot.crop == nil ? "" : "-rajattu") + ".jpg")
            try jpeg.write(to: file, options: .atomic)
            print(file.path)
        }
    }
}

struct PDF: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Kirjoittaa valmiin palaverin korjatun litteraatin A4-PDF:ksi jaettavaksi, kuten Slackiin: otsikko, huomautus konelitteroinnista, puhujat muistiosta ja jokainen rivi aikaleimoineen, ja kuvat.txt:n kuvat näyttövideolta sen rivin alla, jonka aikana ne olivat ruudulla. Tulostaa tiedoston polun."
    )

    @Argument(help: "Palaverikansio.")
    var folder: String

    @Argument(help: "Kansio, johon PDF kirjoitetaan, kuten ~/Downloads/litteroi.")
    var destination: String

    @Flag(help: "Ottaa mukaan koko muistion, ei vain puhujia.")
    var minutes = false

    func run() async throws {
        let meeting = MeetingFolder(url: URL(filePath: folder))
        guard meeting.stage == .finished, FileManager.default.fileExists(atPath: meeting.corrected.path) else {
            throw ValidationError("Palaveri ei ole valmis: siltä puuttuu muistio.md tai korjattu.md.")
        }
        var shots: [(shot: MeetingShot, jpeg: Data)] = []
        for shot in meeting.shots {
            if let jpeg = await meeting.frame(shot) {
                shots.append((shot, jpeg))
            } else {
                print("Varoitus: kuvaa \(shot.time) ei saatu, koska mikään näyttövideo ei kata sitä.")
            }
        }
        let pdf = MeetingPDF(meeting: meeting, withMinutes: minutes, shots: shots)
        let target = URL(filePath: destination)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let file = target.appending(path: pdf.fileName)
        try pdf.data().write(to: file, options: .atomic)
        print(file.path)
    }
}
