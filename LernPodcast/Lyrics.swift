import Foundation

struct LyricsFile: Decodable {
    struct Line: Decodable {
        let turn: Int
        let speaker: String
        let style: String?
        let text: String
        let start: Double
        let end: Double
    }
    let duration: Double?
    let lines: [Line]
}

struct Segment: Identifiable, Hashable {
    let id: Int
    let text: String
    let start: Double
    let end: Double
    let line: Int
}

struct Turn: Identifiable, Hashable {
    let id: Int
    let speaker: String
    let style: String?
    var segments: [Segment]
    var showSpeaker: Bool
    var start: Double { segments.first?.start ?? 0 }
}

struct Position: Equatable {
    let turn: Int
    let segment: Int
}

struct Lyrics {
    let duration: Double?
    let turns: [Turn]
    private let flat: [(turn: Int, segment: Int, start: Double)]

    init(file: LyricsFile) {
        var turns: [Turn] = []
        var index: [Int: Int] = [:]
        for line in file.lines {
            if index[line.turn] == nil {
                let previous = turns.last?.speaker
                index[line.turn] = turns.count
                turns.append(Turn(id: turns.count, speaker: line.speaker, style: line.style, segments: [], showSpeaker: previous != line.speaker))
            }
            let ti = index[line.turn]!
            let sentences = Lyrics.sentences(Lyrics.clean(line.text)).flatMap { Lyrics.chunks($0) }
            let chars = max(1, sentences.reduce(0) { $0 + $1.count })
            var at = line.start
            for sentence in sentences {
                let d = (line.end - line.start) * Double(sentence.count) / Double(chars)
                turns[ti].segments.append(Segment(id: turns[ti].segments.count, text: sentence, start: at, end: at + d, line: ti * 1000 + turns[ti].segments.count))
                at += d
            }
        }
        self.turns = turns.filter { !$0.segments.isEmpty }.enumerated().map { ti, t in
            var t = t
            t = Turn(id: ti, speaker: t.speaker, style: t.style, segments: t.segments.enumerated().map { si, s in
                Segment(id: si, text: s.text, start: s.start, end: s.end, line: ti * 1000 + si)
            }, showSpeaker: t.showSpeaker)
            return t
        }
        self.duration = file.duration
        var flat: [(Int, Int, Double)] = []
        for (ti, t) in self.turns.enumerated() {
            for s in t.segments { flat.append((ti, s.id, s.start)) }
        }
        self.flat = flat
    }

    func locate(_ time: Double) -> Position? {
        var lo = 0, hi = flat.count - 1, k = -1
        while lo <= hi {
            let m = (lo + hi) / 2
            if flat[m].start <= time + 0.05 { k = m; lo = m + 1 } else { hi = m - 1 }
        }
        guard k >= 0 else { return nil }
        return Position(turn: flat[k].turn, segment: flat[k].segment)
    }

    func lineStart(at time: Double) -> Double? {
        guard let p = locate(time) else { return nil }
        return turns[p.turn].segments[p.segment].start
    }

    static func clean(_ text: String) -> String {
        var t = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "[PAUSE]", with: " ")
        t = t.replacingOccurrences(of: "*", with: "")
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespaces)
    }

    private static let sentenceRegex = try! NSRegularExpression(pattern: "[^.!?…]+(?:[.!?…]+[\"“”‘’»«)]*|$)\\s*")

    private static let clauseRegex = try! NSRegularExpression(pattern: "[^,;:–—]+(?:[,;:–—]+|$)\\s*")

    static func chunks(_ sentence: String, limit: Int = 72) -> [String] {
        guard sentence.count > limit else { return [sentence] }
        let ns = sentence as NSString
        let clauses = clauseRegex.matches(in: sentence, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var out: [String] = []
        var current = ""
        for c in clauses.flatMap({ byWords($0, limit: limit) }) {
            if current.isEmpty {
                current = c
            } else if current.count + c.count + 1 <= limit || current.count < 20 || c.count < 18 {
                current += " " + c
            } else {
                out.append(current)
                current = c
            }
        }
        if !current.isEmpty { out.append(current) }
        return out.isEmpty ? [sentence] : out
    }

    private static func byWords(_ text: String, limit: Int) -> [String] {
        guard text.count > limit + 15 else { return [text] }
        let words = text.split(separator: " ").map(String.init)
        let parts = Int((Double(text.count) / Double(limit)).rounded(.up))
        let target = text.count / parts
        var out: [String] = []
        var current = ""
        for w in words {
            if !current.isEmpty && current.count + w.count + 1 > target && out.count < parts - 1 {
                out.append(current)
                current = w
            } else {
                current = current.isEmpty ? w : current + " " + w
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    static func sentences(_ text: String) -> [String] {
        let ns = text as NSString
        let parts = sentenceRegex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return parts.isEmpty && !text.isEmpty ? [text] : parts
    }
}
