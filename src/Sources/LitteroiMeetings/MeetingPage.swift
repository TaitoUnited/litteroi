import Foundation

/// A meeting as one page to open in a browser: the skill's questions about who spoke, each with a
/// field for its answer, the minutes and the whole transcript. Each timestamp plays the meeting
/// from that moment and shows the screens as they were, each video only while it was recorded, and
/// `#t-hh-mm-ss` in the address opens the page at that transcript line.
public struct MeetingPage {
    public var title: String
    /// The meeting folder as the answers' prompt names it.
    public var folder: String
    public var name: String?
    public var questions: String?
    public var minutes: String?
    public var transcript: String
    /// When each word of each line was said, which the questions' clips start and end by.
    public var lines: [TimedLine]
    /// File names next to the page.
    public var audio: String?
    public var screens: [String]

    public init(title: String, folder: String? = nil, name: String? = nil, questions: String? = nil,
                minutes: String? = nil, transcript: String, lines: [TimedLine] = [], audio: String? = nil,
                screens: [String] = []) {
        self.title = title
        self.folder = folder ?? "~/Litteroi/\(title)"
        self.name = name
        self.questions = questions
        self.minutes = minutes
        self.transcript = transcript
        self.lines = lines
        self.audio = audio
        self.screens = screens
    }

    /// Reads the corrected transcript where there is one, else Whisper's.
    public init(meeting: MeetingFolder) throws {
        let files = FileManager.default
        func read(_ url: URL) -> String? { try? String(contentsOf: url, encoding: .utf8) }
        self.init(
            title: meeting.title,
            folder: (meeting.url.path as NSString).abbreviatingWithTildeInPath,
            name: meeting.name,
            questions: read(meeting.questions),
            minutes: read(meeting.minutes),
            transcript: try read(meeting.corrected) ?? String(contentsOf: meeting.transcript, encoding: .utf8),
            lines: TimedLine.read(meeting.transcriptJSON),
            audio: files.fileExists(atPath: meeting.listening.path) ? meeting.listening.lastPathComponent : nil,
            screens: meeting.screens.map(meeting.browserCopy(of:)).filter { files.fileExists(atPath: $0.path) }
                .map(\.lastPathComponent)
        )
    }

    public var html: String {
        var sections: [(id: String, heading: String, body: String)] = []
        if let questions {
            sections.append(("kysymykset", "Kysymykset", Self.form(questions, folder: folder, name: name, audio: audio != nil, lines: lines)))
        }
        if let minutes { sections.append(("muistio", "Muistio", Self.blocks(minutes))) }
        sections.append(("litteraatti", "Litteraatti", Self.lines(transcript)))
        let player = audio.map { "<audio id=\"audio\" controls preload=\"metadata\" src=\"\(Self.escape($0))\"></audio>" } ?? ""
        let videos = screens.map {
            "<video class=\"screen\" muted preload=\"auto\" data-start=\"\(MeetingFolder.start(of: URL(filePath: $0)))\" src=\"\(Self.escape($0))\"></video>"
        }
        return """
        <!doctype html>
        <html lang="fi">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(Self.escape(name ?? "Palaveri \(title)"))</title>
        <style>\(Self.style)</style>
        </head>
        <body class="\(videos.isEmpty ? "" : "with-screens")">
        <header>
        <h1>Palaveri \(Self.escape(title))\(name.map { ": " + Self.escape($0) } ?? "")</h1>
        <nav>\(sections.map { "<a href=\"#\($0.id)\">\($0.heading)</a>" }.joined(separator: " "))</nav>
        \(questions == nil ? "" : Self.progress)
        \(player)
        </header>
        <main>
        \(sections.map { "<section id=\"\($0.id)\"><h2>\($0.heading)</h2>\n\($0.body)</section>" }.joined(separator: "\n"))
        </main>
        \(videos.isEmpty ? "" : "<aside>\(videos.joined())</aside>")
        <script>\(Self.script)</script>
        </body>
        </html>

        """
    }

    /// The transcript, one paragraph per line, each with an id from its timestamp.
    static func lines(_ markdown: String) -> String {
        let line = #/^\[(\d\d):(\d\d):(\d\d)\] \*\*(.+?):\*\* ?(.*)$/#
        var speakers: [String] = []
        var ids: Set<String> = []
        var html: [String] = []
        for text in markdown.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let match = text.wholeMatch(of: line) else {
                if !text.hasPrefix("# ") { html.append("<p>\(inline(String(text)))</p>") }
                continue
            }
            let speaker = String(match.4)
            if !speakers.contains(speaker) { speakers.append(speaker) }
            let time = "\(match.1):\(match.2):\(match.3)"
            var id = "t-\(match.1)-\(match.2)-\(match.3)"
            var number = 2
            while ids.contains(id) {
                id = "t-\(match.1)-\(match.2)-\(match.3)-\(number)"
                number += 1
            }
            ids.insert(id)
            let speakerClass = speakers.firstIndex(of: speaker)! % 8
            html.append("<p class=\"line s\(speakerClass)\" id=\"\(id)\">\(timeLink(time)) <b>\(escape(speaker)):</b> \(inline(String(match.5)))</p>")
        }
        return html.joined(separator: "\n")
    }

    /// The questions, each numbered one with a field for its answer, and a button that copies the
    /// answers as a prompt for the litteroi skill. A question left blank stays open in the prompt.
    /// The cursor stays in an answer, so the selected question lists only the keys of its field.
    static func form(_ markdown: String, folder: String, name: String?, audio: Bool = false,
                     lines: [TimedLine] = []) -> String {
        """
        <form id="answers" data-folder="\(escape(folder))" data-name="\(escape(name ?? ""))">
        \(questionList(markdown, lines: lines))
        <div class="keys" id="keys" hidden>\(keys(audio: audio))</div>
        \(copyButton)
        </form>
        """
    }

    /// The count of answers and a button that copies the answers given so far, in the header, so a
    /// long round can be copied halfway without scrolling past every question.
    static let progress = """
    <span id="progress"></span> <button type="button" class="make-prompt">Kopioi vastaukset</button> <span class="prompt-status"></span>
    """

    static let copyButton = """
    <p><button type="button" id="make-prompt" class="make-prompt">Kopioi vastaukset kehotteeksi</button> <span id="prompt-status" class="prompt-status"></span></p>
    <textarea id="prompt" rows="8" readonly hidden></textarea>
    """

    /// The questions with their fields. A sub-item that quotes a transcript line is a clip, played
    /// from where its quoted part starts. It is an asked one when the question's own line names its
    /// speaker in bold.
    static func questionList(_ markdown: String, lines: [TimedLine]) -> String {
        let quoted = #/^\[(\d\d):(\d\d):(\d\d)\] \*\*(.+?):\*\* ?(.*)$/#
        func clip(_ item: String, asking question: String) -> Clip? {
            guard let match = item.wholeMatch(of: quoted) else { return nil }
            let second = Int(match.1)! * 3600 + Int(match.2)! * 60 + Int(match.3)!
            var clip = TimedLine.clip(of: String(match.5), at: second, in: lines)
            clip.asked = question.contains("**\(match.4)**") || question.contains("**\(match.4):")
            return clip
        }
        var preamble: [String] = []
        var questions: [(number: Substring, lines: [String])] = []
        for line in markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if let number = line.prefixMatch(of: #/(\d+)\. /#)?.1 {
                questions.append((number, [line]))
            } else if questions.isEmpty {
                preamble.append(line)
            } else {
                questions[questions.count - 1].lines.append(line)
            }
        }
        let fields = questions.map { question in
            """
            <div class="question">\(blocks(question.lines.joined(separator: "\n"), clip: { clip($0, asking: question.lines[0]) }))
            <textarea class="answer" data-q="\(question.number)" data-key="\(answerKey(question.lines[0]))" rows="2" placeholder="\(answerHint)"></textarea></div>
            """
        }
        return blocks(preamble.joined(separator: "\n")) + "\n" + fields.joined(separator: "\n")
    }

    /// The page keeps an answer under its question's words, not its number, so a new round of
    /// questions starts with empty fields and a question that moved keeps its answer.
    static func answerKey(_ question: String) -> String {
        let words = question.replacing(#/^\d+\. /#, with: "")
        return String(words.utf8.reduce(UInt64(0xcbf29ce484222325)) { ($0 ^ UInt64($1)) &* 0x100000001b3 }, radix: 36)
    }

    static let answerHint = "Enter tyhjään kenttään on kyllä. Muuten nimi, sama kuin toinen puhuja, kahden sekoitus, epäselvä, en tiedä tai muu vastaus"

    /// The keys inside an answer, shown while one has the cursor.
    static func keys(audio: Bool) -> String {
        let typing = [("Enter", "seuraava kysymys, tyhjä kenttä on kyllä, viimeisestä kopioi vastaukset"),
                      ("Shift+Enter", "edellinen kysymys")]
            + (audio ? [("Ctrl+P", "toista tai pysäytä"), ("Ctrl+L", "kysytty kohta")] : [])
        return typing.map { "<span class=\"type\"><kbd>\($0.0)</kbd> \($0.1)</span>" }.joined()
    }

    /// The Markdown the skill writes: headings, paragraphs and lists nested one level. The
    /// document's own `#` heading is left out, since each section has its own. `clip` gives the
    /// clip of a list item that is one.
    static func blocks(_ markdown: String, clip: (String) -> Clip? = { _ in nil }) -> String {
        let item = #/^( *)([-*]|(\d+)\.) +(.*)$/#
        var html: [String] = []
        var paragraph: [String] = []
        var lists: [(tag: String, indent: Int)] = []

        func closeParagraph() {
            if !paragraph.isEmpty { html.append("<p>\(inline(paragraph.joined(separator: " ")))</p>") }
            paragraph = []
        }
        func closeLists(deeperThan indent: Int = -1) {
            while let last = lists.last, last.indent > indent {
                html.append("</li></\(last.tag)>")
                lists.removeLast()
            }
        }

        for text in markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                closeParagraph()
                continue
            }
            if let heading = trimmed.firstMatch(of: #/^(#{1,4}) +(.*)$/#) {
                closeParagraph()
                closeLists()
                if heading.1.count > 1 {
                    html.append("<h\(heading.1.count + 1)>\(inline(String(heading.2)))</h\(heading.1.count + 1)>")
                }
                continue
            }
            if let match = text.wholeMatch(of: item) {
                closeParagraph()
                let indent = match.1.count
                let tag = match.3 == nil ? "ul" : "ol"
                if let last = lists.last, last.indent >= indent {
                    closeLists(deeperThan: indent)
                    html.append("</li><li>")
                } else {
                    html.append(match.3.map { "<ol start=\"\($0)\"><li>" } ?? "<ul><li>")
                    lists.append((tag, indent))
                }
                html.append(inline(String(match.4), clip: clip(String(match.4))))
                continue
            }
            if lists.isEmpty {
                paragraph.append(trimmed)
            } else {
                html.append("<br>\(inline(trimmed))")
            }
        }
        closeParagraph()
        closeLists()
        return html.joined(separator: "\n")
    }

    /// A clip's own timestamp, the one its text starts with, plays the clip.
    static func inline(_ text: String, clip: Clip? = nil) -> String {
        let html = escape(text)
            .replacing(#/\*\*(.+?)\*\*/#) { "<b>\($0.1)</b>" }
            .replacing(#/`([^`]+)`/#) { "<code>\($0.1)</code>" }
        let time = #/\[?\b(\d\d):(\d\d):(\d\d)\b\]?/#
        guard let clip, let own = html.prefixMatch(of: time) else {
            return html.replacing(time) { timeLink("\($0.1):\($0.2):\($0.3)") }
        }
        return timeLink("\(own.1):\(own.2):\(own.3)", clip: clip)
            + html[own.range.upperBound...].replacing(time) { timeLink("\($0.1):\($0.2):\($0.3)") }
    }

    static func timeLink(_ time: String, clip: Clip? = nil) -> String {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        let seconds = parts[0] * 3600 + parts[1] * 60 + parts[2]
        func tenths(_ value: Double) -> String {
            value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
        }
        let plays = clip.map { " data-t=\"\(tenths($0.start))\"" + ($0.end.map { " data-end=\"\(tenths($0))\"" } ?? "") }
        return "<a class=\"t\(clip.map { $0.asked ? " clip asked" : " clip" } ?? "")\" href=\"#t-\(time.replacing(":", with: "-"))\""
            + "\(plays ?? " data-t=\"\(seconds)\"")>\(time)</a>"
    }

    static func escape(_ text: String) -> String {
        text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
            .replacing("\"", with: "&quot;")
    }

    static let style = """
    :root { color-scheme: light dark; --bg: #fbfbf8; --fg: #1d1d1b; --muted: #6b6b66; --line: #e4e3dc;
      --now: #fff2b3; --link: #2357b5;
      --s0: #b4361f; --s1: #1f6fb4; --s2: #2f8a3a; --s3: #8a3fb0; --s4: #b07a10; --s5: #0f8a8a; --s6: #b0306a; --s7: #55606e; }
    @media (prefers-color-scheme: dark) { :root { --bg: #18181a; --fg: #e8e8e3; --muted: #9a9a94; --line: #2c2c30;
      --now: #4a4120; --link: #8ab4ff;
      --s0: #ff8a70; --s1: #7ab8ff; --s2: #7fd68a; --s3: #d3a0ff; --s4: #f0c060; --s5: #6fdcdc; --s6: #ff8ac0; --s7: #b4bcc8; } }
    * { box-sizing: border-box; }
    body { margin: 0; background: var(--bg); color: var(--fg); font: 16px/1.5 -apple-system, "Helvetica Neue", sans-serif; }
    header { position: sticky; top: 0; z-index: 1; display: flex; flex-wrap: wrap; align-items: center; gap: 8px 20px;
      padding: 10px 24px; background: var(--bg); border-bottom: 1px solid var(--line); }
    header h1 { font-size: 18px; margin: 0; }
    #progress, header .prompt-status { color: var(--muted); font-size: 14px; white-space: nowrap; }
    nav a { margin-right: 12px; }
    audio { flex: 1 1 320px; min-width: 0; height: 36px; }
    main { max-width: 900px; padding: 8px 24px 40vh; }
    body.with-screens main { margin-right: 46vw; }
    aside { position: fixed; top: 64px; right: 16px; width: 44vw; max-height: calc(100vh - 80px); overflow: auto; }
    aside video { width: 100%; margin-bottom: 8px; border: 1px solid var(--line); background: #000; }
    a { color: var(--link); }
    a.t { font: 13px ui-monospace, Menlo, monospace; text-decoration: none; }
    a.t::before { content: "\\25B6\\FE0E "; font-size: 10px; }
    h2 { margin-top: 32px; border-bottom: 1px solid var(--line); padding-bottom: 4px; scroll-margin-top: 70px; }
    section { scroll-margin-top: 70px; }
    .line { margin: 0; padding: 4px 8px; border-radius: 6px; scroll-margin-top: 90px; }
    .line:target, .line.now, li.playing { background: var(--now); }
    \((0..<8).map { ".s\($0) b { color: var(--s\($0)); }" }.joined(separator: " "))
    li { margin: 4px 0; }
    code { font: 14px ui-monospace, Menlo, monospace; }
    .question { margin: 0 -10px 10px; padding: 4px 10px 8px; border-radius: 8px; }
    .question.selected { box-shadow: 0 0 0 2px var(--link); }
    .question ol { margin-bottom: 4px; }
    .keys { display: flex; flex-wrap: wrap; gap: 4px 14px; margin: 8px 0 0 40px; font-size: 13px; color: var(--muted); }
    .keys:not(.typing) .type { display: none; }
    .keys.away { visibility: hidden; }
    kbd { font: 12px ui-monospace, Menlo, monospace; padding: 0 5px; border: 1px solid var(--line); border-bottom-width: 2px; border-radius: 5px; }
    textarea { display: block; width: 100%; margin-top: 4px; padding: 6px 8px; font-family: inherit;
      font-size: 15px; line-height: 1.4; color: var(--fg); background: var(--bg); border: 1px solid var(--line); border-radius: 6px; }
    textarea.answer { margin-left: 40px; width: calc(100% - 40px); }
    button { font: inherit; padding: 6px 14px; color: var(--bg); background: var(--link); border: 0; border-radius: 6px; cursor: pointer; }
    @media (max-width: 800px) { body.with-screens main { margin-right: 0; } aside { position: static; width: auto; padding: 0 24px; } }
    """

    static let script = """
    // The one page, vastattavat.html, has a part per meeting to answer, whose player and screens
    // carry its data-part; a meeting's own page is one part.
    const sections = [...document.querySelectorAll("section.meeting")];
    const parts = sections.length ? sections.map(section => {
      const box = name => document.querySelector(`${name}[data-part="${section.dataset.part}"]`);
      const player = box(".player"), screenBox = box(".screens");
      return { section, player, screenBox, audio: player?.querySelector("audio"), screens: [...(screenBox?.querySelectorAll("video.screen") ?? [])] };
    }) : [{ audio: document.getElementById("audio"), screens: [...document.querySelectorAll("video.screen")] }];
    const partOf = element => parts.find(part => part.section?.contains(element)) ?? parts[0];
    // The one page frames a meeting's own page at this address to share its answers.
    const framed = window.parent !== window && location.hash === "#vastattavat";
    if (framed) for (const media of document.querySelectorAll("audio, video")) { media.removeAttribute("src"); media.load(); }
    const lines = [...document.querySelectorAll(".line")].map(line => [Number(line.querySelector("a.t").dataset.t), line]);
    // A clip stops half a second after its quoted part; any other timestamp plays on.
    let current, shown, clip, stopAt = null, touched = false;
    function show(part, seconds) {
      for (const video of part.screens) {
        const local = seconds - Number(video.dataset.start);
        video.hidden = local < 0 || local > video.duration;
        if (!video.hidden && Math.abs(video.currentTime - local) > 0.6) video.currentTime = local;
      }
      let hit;
      for (const [start, line] of lines) { if (start <= seconds) hit = line; else break; }
      if (hit !== current) { current?.classList.remove("now"); hit?.classList.add("now"); current = hit; }
    }
    function seek(part, seconds, play) {
      if (part.audio) { part.audio.currentTime = Math.max(0, seconds - 1); if (play) part.audio.play(); }
      show(part, seconds);
    }
    // Only the selected meeting's player and screens show, and the other meetings stop.
    function setPart(part) {
      if (part === shown) return;
      shown = part;
      stopAt = null;
      for (const other of parts) {
        if (other.player) other.player.hidden = other !== part;
        if (other.screenBox) other.screenBox.hidden = other !== part;
        if (other !== part) other.audio?.pause();
      }
      if (sections.length) document.body.classList.toggle("with-screens", part.screens.length > 0);
    }
    function play(link) {
      const part = partOf(link);
      setPart(part);
      clip?.closest("li").classList.remove("playing");
      clip = link.classList.contains("clip") ? link : undefined;
      clip?.closest("li").classList.add("playing");
      stopAt = clip?.dataset.end ? Number(clip.dataset.end) + 1.5 : null;
      seek(part, Number(link.dataset.t), true);
    }
    document.addEventListener("click", event => {
      const link = event.target.closest("a.t");
      if (!link) return;
      event.preventDefault();
      if (event.detail) link.blur();
      // On the one page a timestamp links to the line on its meeting's own page.
      if (link.getAttribute("href").startsWith("#")) history.replaceState(null, "", link.getAttribute("href"));
      play(link);
    });
    for (const part of parts) part.audio?.addEventListener("timeupdate", () => {
      show(part, part.audio.currentTime);
      if (part !== shown || stopAt === null || part.audio.currentTime < stopAt) return;
      // Further on, the user moved the player there.
      if (part.audio.currentTime < stopAt + 2) part.audio.pause();
      stopAt = null;
    });
    const target = location.hash ? document.getElementById(location.hash.slice(1)) : null;
    if (target?.classList.contains("line")) seek(parts[0], Number(target.querySelector("a.t").dataset.t), false);
    // Enter in an empty answer takes the guess: the field shows kyllä greyed out and stays empty.
    function accept(field, yes) {
      field.dataset.yes = yes ? "1" : "";
      field.placeholder = yes ? "kyllä" : field.dataset.hint;
    }
    const accepted = field => field.dataset.yes === "1" && !field.value.trim();
    // Each meeting keeps its answers under its folder, with the time they were saved.
    const forms = [...document.querySelectorAll("form[data-folder]")];
    const id = field => field.dataset.key || field.id;
    const key = form => "litteroi " + form.dataset.folder;
    const fieldsOf = form => [...form.querySelectorAll("textarea:not(#prompt)")];
    const frameOf = form => form.closest("section.meeting")?.querySelector("iframe");
    function saved(form) {
      try { return JSON.parse(localStorage.getItem(key(form))); } catch { return null; }
    }
    function store(form, answers) {
      try { localStorage.setItem(key(form), JSON.stringify(answers)); } catch {}
    }
    function restore(form, answers) {
      for (const field of fieldsOf(form)) {
        const value = answers?.[id(field)];
        field.value = typeof value === "string" ? value : "";
        accept(field, value?.yes === true);
      }
    }
    const progress = document.getElementById("progress");
    const asked = [...document.querySelectorAll("textarea.answer")];
    const answered = field => field.value.trim() || accepted(field);
    function count() {
      const done = asked.filter(answered).length;
      if (progress) progress.textContent = `Vastattu ${done} / ${asked.length}`;
      for (const section of sections) {
        const own = asked.filter(field => section.contains(field));
        section.querySelector(".count").textContent = `Vastattu ${own.filter(answered).length} / ${own.length}`;
      }
    }
    for (const form of forms) {
      for (const field of fieldsOf(form)) field.dataset.hint = field.placeholder;
      restore(form, saved(form));
    }
    count();
    for (const type of ["keydown", "mousedown", "wheel", "input"]) addEventListener(type, () => { touched = true; }, { capture: true, passive: true });
    document.addEventListener("input", event => {
      const form = event.target.closest("form[data-folder]");
      if (!form) return;
      if (event.target.matches("textarea.answer") && event.target.value.trim()) accept(event.target, false);
      count();
      const answers = { ...Object.fromEntries(fieldsOf(form).map(field => [id(field), accepted(field) ? { yes: true } : field.value])), "@": Date.now() };
      store(form, answers);
      frameOf(form)?.contentWindow?.postMessage({ litteroi: key(form), answers }, "*");
    });
    // Firefox keeps a file: page's local storage to that one file, so the one page frames each
    // meeting's own page, which hands over its answers and keeps the ones typed on the one page.
    // The answers saved last win.
    function handOver() {
      if (framed && forms.length) parent.postMessage({ litteroi: key(forms[0]), answers: saved(forms[0]) ?? {} }, "*");
    }
    addEventListener("message", event => {
      if (framed) {
        if (event.source !== parent || !forms.length || event.data?.litteroi !== key(forms[0])) return;
        if (event.data.answers) store(forms[0], event.data.answers); else handOver();
        return;
      }
      const form = forms.find(form => frameOf(form)?.contentWindow === event.source);
      const theirs = event.data?.answers;
      if (!form || event.data?.litteroi !== key(form) || !theirs) return;
      const mine = saved(form);
      if (mine && (mine["@"] ?? 0) > (theirs["@"] ?? 0)) {
        event.source.postMessage({ litteroi: key(form), answers: mine }, "*");
        return;
      }
      restore(form, theirs);
      store(form, theirs);
      count();
      if (!touched) start();
    });
    // Another tab of the same page, or its frame on the one page, saved answers.
    addEventListener("storage", event => {
      const form = forms.find(form => key(form) === event.key);
      if (!form) return;
      restore(form, saved(form));
      count();
      handOver();
    });
    handOver();
    for (const form of forms) frameOf(form)?.contentWindow?.postMessage({ litteroi: key(form) }, "*");
    for (const button of document.querySelectorAll(".make-prompt")) button.addEventListener("click", async () => {
      const one = text => text.trim().replace(/\\s*\\n\\s*/g, "; ");
      const blocks = forms.map(form => {
        const name = form.dataset.name ? " (" + form.dataset.name + ")" : "";
        const lines = ["litteroi, vastaukset palaveriin " + form.dataset.folder + name + ":"];
        for (const field of form.querySelectorAll("textarea[data-q]")) {
          lines.push(field.dataset.q + ". " + (one(field.value) || (accepted(field) ? "kyllä" : "ei vastausta, jää auki")));
        }
        return lines.join("\\n");
      });
      const prompt = document.getElementById("prompt");
      prompt.value = blocks.join("\\n\\n");
      prompt.rows = prompt.value.split("\\n").length + 1;
      for (const status of document.querySelectorAll(".prompt-status")) status.textContent = "";
      // The header's button leaves the page where it is unless the copy fails.
      const shown = () => {
        prompt.hidden = false;
        prompt.select();
        document.getElementById("prompt-status").textContent = "Kopioi valittu teksti Cmd+C:llä ja liitä se Claude Codeen.";
      };
      if (button.id === "make-prompt") shown();
      try {
        await navigator.clipboard.writeText(prompt.value);
        button.parentElement.querySelector(".prompt-status").textContent = "Kopioitu. Liitä se Claude Codeen.";
      } catch {
        shown();
      }
    });
    const questions = [...document.querySelectorAll(".question")];
    const keys = document.getElementById("keys");
    const header = document.querySelector("header");
    let selected = -1;
    function select(index, scroll) {
      if (!questions.length) return;
      selected = Math.max(0, Math.min(questions.length - 1, index));
      questions.forEach((question, i) => question.classList.toggle("selected", i === selected));
      questions[selected].append(keys);
      keys.hidden = false;
      setPart(partOf(questions[selected]));
      if (!scroll) return;
      // A first question shows its section's heading too.
      const section = questions[selected].closest("section");
      const top = section.querySelector(".question") === questions[selected] ? section : questions[selected];
      const smooth = !matchMedia("(prefers-reduced-motion: reduce)").matches;
      scrollTo({ top: top.getBoundingClientRect().top + scrollY - header.offsetHeight - 8, behavior: smooth ? "smooth" : "auto" });
    }
    function answer(preventScroll) {
      const field = questions[selected]?.querySelector("textarea.answer");
      field?.focus({ preventScroll });
      field?.setSelectionRange(field.value.length, field.value.length);
    }
    document.addEventListener("click", event => {
      const question = event.target.closest(".question");
      if (!question) return;
      select(questions.indexOf(question), false);
      // A played timestamp hands the cursor back to the answer.
      if (event.target.closest("a.t")) answer(true);
    });
    document.addEventListener("focusin", event => {
      const field = event.target.closest("input, textarea, select, [contenteditable]");
      keys?.classList.toggle("typing", Boolean(field));
      keys?.classList.toggle("away", Boolean(field) && !field.matches("textarea.answer"));
      const question = event.target.closest(".question");
      if (question) select(questions.indexOf(question), false);
    });
    document.addEventListener("focusout", () => keys?.classList.remove("typing", "away"));
    // Chrome's player keeps every key from the page while it has focus.
    for (const part of parts) for (const type of ["play", "pause", "seeked", "volumechange", "ratechange"]) part.audio?.addEventListener(type, () => part.audio.blur());
    function toggle(audio) { if (audio.paused) audio.play(); else audio.pause(); }
    function playNext(clips) { if (clips.length) play(clips[(clips.indexOf(clip) + 1) % clips.length]); }
    function nextClip() { playNext([...(questions[selected]?.querySelectorAll("a.clip") ?? [])]); }
    // A question that names no quoted line's speaker asks about every line it quotes.
    function askedClip() {
      const asked = [...(questions[selected]?.querySelectorAll("a.clip.asked") ?? [])];
      if (asked.length) playNext(asked); else nextClip();
    }
    document.addEventListener("keydown", event => {
      // Ctrl, since a plain key types into the answer: Firefox itself has only Ctrl+M and Ctrl+Tab.
      const audio = (shown ?? parts[0]).audio;
      if (audio && event.ctrlKey && !event.metaKey && !event.altKey && !event.shiftKey && ["p", "l"].includes(event.key)) {
        if (!event.repeat) ({ p: () => toggle(audio), l: askedClip })[event.key]();
        event.preventDefault();
        return;
      }
      if (event.metaKey || event.ctrlKey || event.altKey || event.isComposing) return;
      const field = event.target.closest("input, textarea, select, [contenteditable]");
      if (field) {
        if (event.key === "Escape") {
          field.blur();
          event.preventDefault();
        } else if (event.key === "Enter" && field.matches("textarea.answer")) {
          event.preventDefault();
          for (const part of parts) part.audio?.pause();
          stopAt = null;
          const index = questions.indexOf(field.closest(".question"));
          if (event.shiftKey) {
            if (index > 0) { select(index - 1, true); answer(true); }
            return;
          }
          if (!field.value.trim()) {
            accept(field, true);
            field.dispatchEvent(new Event("input", { bubbles: true }));
          }
          if (index === questions.length - 1) { document.getElementById("make-prompt").click(); return; }
          select(index + 1, true);
          answer(true);
        }
      }
    });
    function start() {
      const unanswered = questions.findIndex(question => {
        const field = question.querySelector("textarea.answer");
        return !field.value.trim() && !accepted(field);
      });
      select(unanswered < 0 ? 0 : unanswered, unanswered > 0 && !location.hash);
      if (!location.hash) answer(true);
    }
    start();
    """
}
