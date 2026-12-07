import Foundation

/// The seconds of the meeting between which the part of a line that a question quotes is said.
/// A line carries the time its utterance starts, and an utterance can run for minutes, so the
/// page plays a quoted part from its own first word.
struct Clip: Equatable {
    var start: Double
    var end: Double?
    /// The line's speaker is the one its question asks about.
    var asked = false

    /// A clip under 6 s, such as a lone "Joo.", plays as much more on each side as makes it 6 s:
    /// with 1.5 s on each side a word was still too short to make out.
    var audible: Clip {
        guard let end, end - start < 6 else { return self }
        let more = (6 - (end - start)) / 2
        return Clip(start: max(0, start - more), end: end + more, asked: asked)
    }
}

/// A transcript line's times and words as `transcript.json` holds them.
public struct TimedLine: Decodable, Sendable {
    public struct Word: Decodable, Sendable {
        public var start: Double
        public var end: Double
        public var text: String

        public init(start: Double, end: Double, text: String) {
            self.start = start
            self.end = end
            self.text = text
        }
    }

    public var start: Double
    public var end: Double
    public var words: [Word]?

    public init(start: Double, end: Double, words: [Word]? = nil) {
        self.start = start
        self.end = end
        self.words = words
    }

    /// The lines of a meeting's `transcript.json`, none when it cannot be read.
    public static func read(_ file: URL) -> [TimedLine] {
        struct Transcript: Decodable { var utterances: [TimedLine] }
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode(Transcript.self, from: data))?.utterances ?? []
    }

    /// Where `quote` is said on the line that starts at `second`: the line as the corrected
    /// transcript words it, cut to its parts that matter with `...`. Whisper's words differ from
    /// the corrected ones, so each clause is matched to the stretch of words most like it, in
    /// order, and one Whisper heard otherwise is passed over.
    static func clip(of quote: String, at second: Int, in lines: [TimedLine]) -> Clip {
        let found = lines.filter { Int($0.start) == second }
            .compactMap { $0.clip(of: quote) }
            .max { $0.score < $1.score }?.clip
        return (found ?? said(at: second, in: lines)).audible
    }

    /// A quote none of whose parts Whisper heard alike plays the lines that start in the second
    /// before its time or in it, at most 10 s, and with no such line 8 s from its time: a clip
    /// with no end played on to the end of the meeting.
    static func said(at second: Int, in lines: [TimedLine]) -> Clip {
        let near = lines.filter { (second - 1...second).contains(Int($0.start)) }
        guard let start = near.map(\.start).min(), let end = near.map(\.end).max() else {
            return Clip(start: Double(second), end: Double(second) + 8)
        }
        return Clip(start: start, end: min(end, start + 10))
    }

    func clip(of quote: String) -> (clip: Clip, score: Int)? {
        guard let words, !words.isEmpty else { return nil }
        // A word such as "AWS-tunnuksista" is two tokens of one word.
        let heard = words.indices.flatMap { index in Self.tokens(words[index].text).map { (token: $0, word: index) } }
        // A mark such as [?] or [epäselvä] makes its part, or the part after a mark standing alone,
        // the asked one.
        var parts: [(tokens: [[Character]], marked: Bool)] = []
        var carried = false
        for piece in quote.replacing("…", with: "...").replacing(#/\[[^\]]*\]/#, with: " \u{1} ")
            .split(separator: "...").flatMap({ $0.split { ".,;:!?".contains($0) } }) {
            let tokens = Self.tokens(String(piece))
            let marked = carried || piece.contains("\u{1}")
            carried = tokens.isEmpty && marked
            if !tokens.isEmpty { parts.append((tokens, marked)) }
        }
        var from = 0
        var first: Int?
        var last: Int?
        var asked: ClosedRange<Int>?
        // A marked part Whisper heard otherwise matches nothing, and lies between the parts that
        // match around it.
        var unheard: Int?
        var score = 0
        var rest = 0
        for part in parts {
            rest = part.tokens.count
            guard let match = Self.fit(part.tokens, into: heard[from...].map(\.token)) else {
                if part.marked, asked == nil, unheard == nil, from < heard.count { unheard = heard[from].word }
                continue
            }
            let start = heard[from + match.first].word
            if let unheard, asked == nil { asked = unheard...max(unheard, start - 1) }
            first = first ?? start
            last = heard[from + match.last].word
            if part.marked, asked == nil { asked = start...heard[from + match.last].word }
            score += match.score
            rest = match.rest
            from += match.last + 1
        }
        if asked == nil, let unheard { asked = unheard...unheard }
        guard var first, var last else { return nil }
        if let asked {
            first = min(first, asked.lowerBound)
            if asked.upperBound > last { last = asked.upperBound; rest = max(rest - 1, 0) }
        }
        if quote.prefixMatch(of: #/[\s.…]*\[(?:epäselvä|unclear)\]/#) != nil { first = clauseStart(before: first) }
        let unclearEnd = quote.contains(#/\[(?:epäselvä|unclear)\][\s.,;:!?…]*$/#)
        if !unclearEnd, quote.contains(#/[^.][.,;:!?]\s*$/#) {
            last = rest == 0 ? last : end(after: last, atLeast: rest, at: Self.closesClause)
        } else {
            last = end(after: last, atLeast: max(rest, unclearEnd ? 1 : 0), at: Self.endsSentence)
        }
        // A pause over 3 s holds other voices or none, as the 16 s before "Huomenta." closing a
        // line of 3.12.2026 did, so the clip keeps to the side of it with the asked words, else to
        // the first.
        let pauses = (first..<last).filter { words[$0 + 1].start - words[$0].end > 3 }
        if let before = pauses.last(where: { $0 < (asked?.lowerBound ?? first) }) { first = before + 1 }
        if let after = pauses.first(where: { $0 >= (asked?.upperBound ?? first) }) { last = after }
        return (Clip(start: words[first].start, end: words[last].end), score)
    }

    /// A quote that ends in punctuation plays to its own last word. One cut midway or ending in
    /// `[epäselvä]` stops short of what the question is about, and an unclear word is made out
    /// from the words after it, so its clip plays on to where Whisper's punctuation ends the
    /// sentence, within five seconds, else to the last clause end within them. A quote whose last
    /// words Whisper heard otherwise plays at least as many words more, and one ending in
    /// `[epäselvä]` at least one.
    func end(after edge: Int, atLeast: Int, at closes: (String) -> Bool) -> Int {
        guard let words, atLeast > 0 || !closes(words[edge].text) else { return edge }
        var index = edge
        var clause = atLeast == 0 && Self.closesClause(words[edge].text) ? edge : nil
        while index + 1 < words.count, words[index + 1].start - words[edge].end <= 5 {
            index += 1
            guard index - edge >= atLeast else { continue }
            if closes(words[index].text) { return index }
            if Self.closesClause(words[index].text) { clause = index }
        }
        return clause ?? index
    }

    /// An `[epäselvä]` that opens a quote stands for words before its first matched one, back
    /// to the start of Whisper's clause, within five seconds.
    func clauseStart(before edge: Int) -> Int {
        guard let words else { return edge }
        var index = edge
        while index > 0, words[edge].start - words[index - 1].start <= 5 {
            index -= 1
            if index == 0 || Self.closesClause(words[index - 1].text) { break }
        }
        return index
    }

    static func closesClause(_ word: String) -> Bool {
        word.last.map(".,;:!?…".contains) ?? false
    }

    static func endsSentence(_ word: String) -> Bool {
        word.last.map(".!?…".contains) ?? false
    }

    static func tokens(_ text: String) -> [[Character]] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(Array.init)
    }

    /// The stretch of `heard` that reads most like `part`, all of `part` against any run of
    /// `heard`: the indices of its first and last token, and how many tokens of `part` follow the
    /// last. Nil when under half of `part` is there.
    static func fit(_ part: [[Character]], into heard: [[Character]]) -> (first: Int, last: Int, rest: Int, score: Int)? {
        guard !part.isEmpty, !heard.isEmpty else { return nil }
        // score[i][j]: the first i tokens of the part, ending at token j of the heard ones.
        var score = [[Int]](repeating: [Int](repeating: 0, count: heard.count + 1), count: part.count + 1)
        for i in 1...part.count {
            score[i][0] = -i
            for j in 1...heard.count {
                score[i][j] = max(score[i - 1][j - 1] + likeness(part[i - 1], heard[j - 1]),
                                  score[i - 1][j] - 1, score[i][j - 1] - 1)
            }
        }
        var j = (1...heard.count).max { score[part.count][$0] < score[part.count][$1] }!
        // max(by:) returns the last of equal ones, and the earliest stretch is the one quoted.
        j = (1...j).first { score[part.count][$0] == score[part.count][j] }!
        let best = score[part.count][j]
        guard best * 2 >= part.count else { return nil }
        var i = part.count
        var first: Int?
        var last: Int?
        var rest = 0
        while i > 0, j > 0 {
            if score[i][j] == score[i - 1][j - 1] + likeness(part[i - 1], heard[j - 1]) {
                if last == nil { last = j - 1; rest = part.count - i }
                first = j - 1
                i -= 1
                j -= 1
            } else if score[i][j] == score[i - 1][j] - 1 {
                i -= 1
            } else {
                j -= 1
            }
        }
        guard let first, let last else { return nil }
        return (first, last, rest, best)
    }

    /// 2 for the same token, 1 for one a letter or two off, as a corrected ending is, else -1.
    static func likeness(_ a: [Character], _ b: [Character]) -> Int {
        if a == b { return 2 }
        let shorter = min(a.count, b.count)
        guard shorter >= 4, abs(a.count - b.count) <= 2 else { return -1 }
        var row = Array(0...b.count)
        for i in 1...a.count {
            var previous = row[0]
            row[0] = i
            for j in 1...b.count {
                let next = min(previous + (a[i - 1] == b[j - 1] ? 0 : 1), row[j] + 1, row[j - 1] + 1)
                previous = row[j]
                row[j] = next
            }
        }
        return row[b.count] <= (shorter >= 7 ? 2 : 1) ? 1 : -1
    }
}
