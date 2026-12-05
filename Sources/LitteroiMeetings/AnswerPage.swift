import Foundation

/// The questions of every meeting that waits for answers, on one page beside the meeting folders,
/// oldest meeting first, each under its date and name. A meeting's clips play its own audio and
/// screens, its answers stay under its own page's keys, and the button copies one prompt that
/// holds each meeting's block as the meeting's own page copies it.
public struct AnswerPage {
    public struct Meeting {
        public var page: MeetingPage
        /// The meeting folder from the page's folder, such as `2026-12-03-0958/`.
        public var path: String
        /// The meeting's own `palaveri.html` is there to share its answers.
        public var hasPage: Bool

        public init(page: MeetingPage, path: String, hasPage: Bool = false) {
            self.page = page
            self.path = path
            self.hasPage = hasPage
        }

        var href: String { MeetingPage.escape(path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path) }
    }

    public var meetings: [Meeting]

    public init(meetings: [Meeting]) {
        self.meetings = meetings
    }

    /// Every meeting under `root` that has a `kysymykset.md`.
    public init(root: URL) {
        let files = FileManager.default
        self.init(meetings: MeetingFolder.all(in: root).filter { files.fileExists(atPath: $0.questions.path) }.compactMap { meeting in
            (try? MeetingPage(meeting: meeting)).map {
                Meeting(page: $0, path: meeting.title + "/", hasPage: files.fileExists(atPath: meeting.page.path))
            }
        })
    }

    public static func url(in root: URL) -> URL { root.appending(path: "vastattavat.html") }

    /// Writes the page for the meetings under `root` and returns its address.
    @discardableResult
    public static func write(in root: URL) throws -> URL {
        let file = url(in: root)
        try AnswerPage(root: root).html.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    public var html: String {
        let audio = meetings.contains { $0.page.audio != nil }
        let players = meetings.enumerated().compactMap { index, meeting in
            meeting.page.audio.map {
                "<div class=\"player\" data-part=\"\(index)\" hidden><span>\(Self.day(meeting.page.title))</span>"
                    + "<audio controls preload=\"metadata\" src=\"\(meeting.href)\(MeetingPage.escape($0))\"></audio></div>"
            }
        }
        let screens = meetings.enumerated().filter { !$0.element.page.screens.isEmpty }.map { index, meeting in
            "<div class=\"screens\" data-part=\"\(index)\" hidden>" + meeting.page.screens.map {
                "<video class=\"screen\" muted preload=\"metadata\" data-start=\"\(MeetingFolder.start(of: URL(filePath: $0)))\" src=\"\(meeting.href)\(MeetingPage.escape($0))\"></video>"
            }.joined() + "</div>"
        }
        let body = meetings.isEmpty ? "<p>Ei vastattavia palavereita.</p>" : """
        \(meetings.enumerated().map { section($1, part: $0) }.joined(separator: "\n"))
        <div class="keys" id="keys" hidden>\(MeetingPage.keys(audio: audio))</div>
        \(MeetingPage.copyButton)
        """
        return """
        <!doctype html>
        <html lang="fi">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>Vastattavat palaverit</title>
        <style>\(Self.style)</style>
        </head>
        <body class="\(screens.isEmpty ? "" : "with-screens")">
        <header>
        <h1>Vastattavat palaverit</h1>
        <nav>\(meetings.map { "<a href=\"#\(Self.anchor($0.page.title))\">\(Self.day($0.page.title))</a>" }.joined(separator: " "))</nav>
        \(meetings.isEmpty ? "" : "<span id=\"progress\"></span>")
        \(players.joined(separator: "\n"))
        </header>
        <main>
        \(body)
        </main>
        \(screens.isEmpty ? "" : "<aside>\(screens.joined())</aside>")
        \(meetings.isEmpty ? "" : "<script>\(MeetingPage.script)</script>")
        </body>
        </html>

        """
    }

    /// A meeting's questions, each timestamp linking to its line on the meeting's own page, and
    /// that page in a hidden frame, which shares the answers typed on either.
    func section(_ meeting: Meeting, part: Int) -> String {
        let page = meeting.page
        let questions = MeetingPage.questionList(page.questions ?? "", lines: page.lines)
            .replacing("href=\"#t-", with: "href=\"\(meeting.href)palaveri.html#t-")
        let frame = meeting.hasPage ? "<iframe hidden src=\"\(meeting.href)palaveri.html#vastattavat\"></iframe>" : ""
        return """
        <section class="meeting" id="\(Self.anchor(page.title))" data-part="\(part)">
        <h2><span class="when">\(Self.date(page.title))</span>\(page.name.map { " " + MeetingPage.escape($0) } ?? "") <span class="count"></span></h2>
        <form class="answers" data-folder="\(MeetingPage.escape(page.folder))" data-name="\(MeetingPage.escape(page.name ?? ""))">
        \(questions)
        </form>
        \(frame)
        </section>
        """
    }

    static func anchor(_ title: String) -> String { MeetingPage.escape("m-" + title) }

    /// `3.12.2026 klo 9.46` for a folder named for its meeting's start, else the folder's name.
    static func date(_ title: String) -> String {
        guard let start = title.prefixMatch(of: #/(\d{4})-(\d\d)-(\d\d)-(\d\d)(\d\d)/#) else { return MeetingPage.escape(title) }
        return "\(Int(start.3)!).\(Int(start.2)!).\(start.1) klo \(Int(start.4)!).\(start.5)"
    }

    /// `3.12. klo 9.46`, for the links and the players.
    static func day(_ title: String) -> String {
        date(title).replacing(#/^(\d+\.\d+\.)\d{4}/#) { $0.1 }
    }

    static let style = MeetingPage.style + """

    .meeting h2 .when { color: var(--muted); font-weight: normal; }
    .meeting h2 .count { margin-left: 10px; color: var(--muted); font-size: 14px; font-weight: normal; white-space: nowrap; }
    .player { flex: 1 1 320px; min-width: 0; display: flex; align-items: center; gap: 8px; color: var(--muted); font-size: 14px; white-space: nowrap; }
    .player[hidden], .screens[hidden] { display: none; }
    """
}
