import CryptoKit
import Foundation
import Observation

struct Chapter: Codable, Identifiable, Hashable {
    let podcast: String
    let slug: String
    var title: String
    var duration: Double
    var audioVersion: String
    var lyricsVersion: String?
    var audioHash: String? = nil

    var id: String { "\(podcast)/\(slug)" }
}

struct Podcast: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var chapters: [Chapter]

    var duration: Double { chapters.reduce(0) { $0 + $1.duration } }
}

struct RemotePodcast: Decodable, Identifiable {
    struct Entry: Decodable {
        let id: String
        var chapter: String? = nil
        let title: String
        let duration: Double?
        let audio: String?
        let lyrics: String?
        var hash: String? = nil
    }
    let id: String
    let title: String
    let scripts: [Entry]

    var playable: [Entry] { scripts.filter { $0.audio != nil } }
    var duration: Double { playable.reduce(0) { $0 + ($1.duration ?? 0) } }
}

private struct RemoteList: Decodable {
    let podcasts: [RemotePodcast]
}

private struct RemoteScripts: Decodable {
    let scripts: [RemotePodcast.Entry]
}

private struct LegacyChapter: Decodable {
    let id: String
    let title: String
    let duration: Double
    let audioVersion: String
    let lyricsVersion: String?
}

@Observable
@MainActor
final class Library {
    private(set) var podcasts: [Podcast] = []
    private(set) var remote: [RemotePodcast] = []
    private(set) var positions: [String: Double]
    private(set) var finished: Set<String>
    var selectedID: String? {
        didSet { defaults.set(selectedID, forKey: "podcast") }
    }
    var server: String {
        didSet { defaults.set(server, forKey: "server") }
    }
    private(set) var lastSync: Date?
    private(set) var syncing = false
    private(set) var syncStatus: String?
    private(set) var syncError: String?
    private(set) var syncProgress: Double = 0
    private(set) var reloading: String?

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var lyricsCache: [String: Lyrics] = [:]

    static let root = URL.documentsDirectory.appending(path: "Podcasts", directoryHint: .isDirectory)
    private static let manifest = root.appending(path: "podcasts.json")
    private static let legacyFolder = URL.documentsDirectory.appending(path: "Kapitel", directoryHint: .isDirectory)

    init() {
        server = defaults.string(forKey: "server") ?? ""
        positions = defaults.dictionary(forKey: "positions") as? [String: Double] ?? [:]
        finished = Set(defaults.stringArray(forKey: "finished") ?? [])
        lastSync = defaults.object(forKey: "lastSync") as? Date
        selectedID = defaults.string(forKey: "podcast")
        migrateLegacy()
        if let data = try? Data(contentsOf: Self.manifest),
           let list = try? JSONDecoder().decode([Podcast].self, from: data) {
            podcasts = list.map { p in
                var p = p
                p.chapters = p.chapters.filter { FileManager.default.fileExists(atPath: audioURL($0).path) }
                return p
            }
        }
        if selected == nil { selectedID = podcasts.first?.id }
    }

    var selected: Podcast? { podcasts.first { $0.id == selectedID } }
    var chapters: [Chapter] { selected?.chapters ?? [] }

    func folder(_ podcast: String) -> URL { Self.root.appending(path: Self.safe(podcast), directoryHint: .isDirectory) }
    func audioURL(_ ch: Chapter) -> URL { folder(ch.podcast).appending(path: "\(Self.safe(ch.slug)).wav") }
    func lyricsURL(_ ch: Chapter) -> URL { folder(ch.podcast).appending(path: "\(Self.safe(ch.slug)).json") }

    private static func safe(_ s: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let cleaned = String(s.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
        return cleaned.isEmpty || cleaned.hasPrefix(".") ? "_" + cleaned : cleaned
    }

    func chapter(_ id: String?) -> Chapter? {
        guard let id else { return nil }
        for p in podcasts { if let c = p.chapters.first(where: { $0.id == id }) { return c } }
        return nil
    }

    func podcast(_ id: String?) -> Podcast? { podcasts.first { $0.id == id } }

    func siblings(of ch: Chapter?) -> [Chapter] { podcast(ch?.podcast)?.chapters ?? [] }

    func index(of ch: Chapter?) -> Int? { siblings(of: ch).firstIndex { $0.id == ch?.id } }

    func lyrics(for ch: Chapter) -> Lyrics? {
        if let l = lyricsCache[ch.id] { return l }
        guard let data = try? Data(contentsOf: lyricsURL(ch)),
              let file = try? JSONDecoder().decode(LyricsFile.self, from: data) else { return nil }
        let l = Lyrics(file: file)
        lyricsCache[ch.id] = l
        return l
    }

    func setPosition(_ id: String, _ time: Double) {
        positions[id] = max(0, time)
        defaults.set(positions, forKey: "positions")
    }

    func setFinished(_ id: String, _ done: Bool) {
        if done { finished.insert(id) } else { finished.remove(id) }
        defaults.set(Array(finished), forKey: "finished")
    }

    func resumePoint(_ ch: Chapter) -> Double {
        guard let saved = positions[ch.id], saved > 0.5 else { return 0 }
        return lyrics(for: ch)?.lineStart(at: saved) ?? max(0, saved - 2)
    }

    func progress(_ chapter: Chapter) -> Double {
        if finished.contains(chapter.id) { return 1 }
        guard chapter.duration > 0 else { return 0 }
        return min(1, (positions[chapter.id] ?? 0) / chapter.duration)
    }

    private func saveManifest() {
        try? FileManager.default.createDirectory(at: Self.root, withIntermediateDirectories: true)
        try? JSONEncoder().encode(podcasts).write(to: Self.manifest, options: .atomic)
    }

    private func migrateLegacy() {
        let fm = FileManager.default
        let old = Self.legacyFolder.appending(path: "kapitel.json")
        guard !fm.fileExists(atPath: Self.manifest.path),
              let data = try? Data(contentsOf: old),
              let list = try? JSONDecoder().decode([LegacyChapter].self, from: data) else { return }
        let pid = "v2"
        try? fm.createDirectory(at: Self.root, withIntermediateDirectories: true)
        try? fm.removeItem(at: folder(pid))
        guard (try? fm.moveItem(at: Self.legacyFolder, to: folder(pid))) != nil else { return }
        try? fm.removeItem(at: folder(pid).appending(path: "kapitel.json"))
        var chapters: [Chapter] = []
        for c in list {
            let ch = Chapter(podcast: pid, slug: c.id, title: c.title, duration: c.duration, audioVersion: c.audioVersion, lyricsVersion: c.lyricsVersion)
            let src = folder(pid)
            if Self.safe(c.id) != c.id {
                try? fm.moveItem(at: src.appending(path: "\(c.id).wav"), to: audioURL(ch))
                try? fm.moveItem(at: src.appending(path: "\(c.id).json"), to: lyricsURL(ch))
            }
            chapters.append(ch)
            if let p = positions.removeValue(forKey: c.id) { positions[ch.id] = p }
            if finished.remove(c.id) != nil { finished.insert(ch.id) }
        }
        if let cur = defaults.string(forKey: "current"), list.contains(where: { $0.id == cur }) {
            defaults.set("\(pid)/\(cur)", forKey: "current")
        }
        defaults.set(positions, forKey: "positions")
        defaults.set(Array(finished), forKey: "finished")
        podcasts = [Podcast(id: pid, title: "Version 2", chapters: chapters)]
        selectedID = pid
        saveManifest()
    }

    static func baseURL(_ raw: String) -> URL? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if !s.contains("://") { s = "http://" + s }
        guard var c = URLComponents(string: s), let host = c.host, !host.isEmpty else { return nil }
        if c.port == nil { c.port = 47822 }
        c.path = ""
        c.query = nil
        c.fragment = nil
        return c.url
    }

    func refresh() async {
        await run { base, session in
            let list = try await self.fetchList(base, session)
            self.remote = list
            var loaded = 0
            for r in list { loaded += try await self.download(r, base: base, session: session) }
            if list.isEmpty { return "Auf dem Mac ist noch nichts vertont." }
            return loaded == 0 ? "Alles aktuell." : "Fertig: \(loaded) Kapitel geladen."
        }
    }

    func reload(_ id: String) async {
        reloading = id
        defer { reloading = nil }
        await run { base, session in
            let list = try await self.fetchList(base, session)
            self.remote = list
            guard let r = list.first(where: { $0.id == id }) else {
                return "Diese Version gibt es am Mac nicht mehr, sie bleibt unverändert auf dem iPhone."
            }
            let n = try await self.download(r, base: base, session: session, force: true)
            return "„\(r.title)“ neu geladen (\(n) Kapitel)."
        }
    }

    private func run(_ work: @escaping (URL, URLSession) async throws -> String) async {
        guard !syncing else { return }
        guard let base = Self.baseURL(server) else {
            syncError = "Bitte die Adresse vom Mac eintragen, zum Beispiel 192.168.178.20:47822."
            return
        }
        syncing = true
        syncError = nil
        syncProgress = 0
        syncStatus = "Verbinde mit dem Mac …"
        defer { syncing = false }

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config)

        do {
            let message = try await work(base, session)
            lastSync = Date()
            defaults.set(lastSync, forKey: "lastSync")
            syncProgress = 1
            syncStatus = message
        } catch {
            syncStatus = nil
            syncError = Self.describe(error)
        }
    }

    private func fetchList(_ base: URL, _ session: URLSession) async throws -> [RemotePodcast] {
        let (data, response) = try await session.data(from: base.appending(path: "api/podcasts"))
        let code = (response as? HTTPURLResponse)?.statusCode
        if code == 200 {
            return try JSONDecoder().decode(RemoteList.self, from: data).podcasts.filter { !$0.playable.isEmpty }
        }
        guard code == 404 || code == 405 else { throw SyncError.badResponse }
        let (old, resp) = try await session.data(from: base.appending(path: "api/scripts"))
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw SyncError.badResponse }
        let scripts = try JSONDecoder().decode(RemoteScripts.self, from: old).scripts
        let p = RemotePodcast(id: "standard", title: "Podcast vom Mac", scripts: scripts)
        return p.playable.isEmpty ? [] : [p]
    }

    private func download(_ r: RemotePodcast, base: URL, session: URLSession, force: Bool = false) async throws -> Int {
        try FileManager.default.createDirectory(at: folder(r.id), withIntermediateDirectories: true)
        let existing = podcast(r.id)
        func local(_ slug: String) -> Chapter? { existing?.chapters.first { $0.slug == slug } }
        let entries = r.playable
        func slug(_ e: RemotePodcast.Entry) -> String {
            if let c = e.chapter, !c.isEmpty { return c }
            return e.id.hasPrefix(r.id + ".") ? String(e.id.dropFirst(r.id.count + 1)) : e.id
        }
        var todo: [String] = []
        for e in entries {
            guard let l = local(slug(e)), FileManager.default.fileExists(atPath: audioURL(l).path), !force else {
                todo.append(e.id)
                continue
            }
            if l.audioVersion == e.audio { continue }
            if try await !sameAudio(l, e, base: base, session: session) { todo.append(e.id) }
        }
        var result: [Chapter] = []
        var done = 0
        syncProgress = 0
        for e in r.scripts {
            guard let audio = e.audio, let audioRemote = URL(string: audio, relativeTo: base)?.absoluteURL else {
                if let l = local(slug(e)) { result.append(l) }
                continue
            }
            var ch = local(slug(e)) ?? Chapter(podcast: r.id, slug: slug(e), title: e.title, duration: e.duration ?? 0, audioVersion: "", lyricsVersion: nil)
            ch.title = e.title
            if todo.contains(e.id) {
                syncStatus = "\(r.title): „\(e.title)“ (\(done + 1) von \(todo.count))"
                let start = Double(done) / Double(todo.count)
                let step = 1 / Double(todo.count)
                try await fetchFile(audioRemote, to: audioURL(ch), session: session) { [weak self] f in
                    Task { @MainActor in self?.syncProgress = start + step * f }
                }
                ch.audioVersion = audio
                ch.audioHash = e.hash ?? Self.sha256(audioURL(ch))
                ch.duration = e.duration ?? ch.duration
                done += 1
                syncProgress = Double(done) / Double(todo.count)
            } else if ch.audioVersion != audio {
                ch.audioVersion = audio
                if let h = e.hash { ch.audioHash = h }
            }
            if let lyrics = e.lyrics, let url = URL(string: lyrics, relativeTo: base)?.absoluteURL {
                if force || ch.lyricsVersion != lyrics || !FileManager.default.fileExists(atPath: lyricsURL(ch).path) {
                    let (json, resp) = try await session.data(from: url)
                    guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw SyncError.badResponse }
                    try json.write(to: lyricsURL(ch), options: .atomic)
                    ch.lyricsVersion = lyrics
                    lyricsCache[ch.id] = nil
                }
            } else {
                try? FileManager.default.removeItem(at: lyricsURL(ch))
                ch.lyricsVersion = nil
                lyricsCache[ch.id] = nil
            }
            if let d = lyrics(for: ch)?.duration, d > 0 { ch.duration = d }
            result.append(ch)
        }

        let keep = Set(result.map(\.id))
        for old in existing?.chapters ?? [] where !keep.contains(old.id) {
            try? FileManager.default.removeItem(at: audioURL(old))
            try? FileManager.default.removeItem(at: lyricsURL(old))
            lyricsCache[old.id] = nil
        }
        let updated = Podcast(id: r.id, title: r.title, chapters: result)
        if let i = podcasts.firstIndex(where: { $0.id == r.id }) {
            podcasts[i] = updated
        } else {
            podcasts.append(updated)
        }
        if selected == nil { selectedID = r.id }
        saveManifest()
        return done
    }

    private func sameAudio(_ l: Chapter, _ e: RemotePodcast.Entry, base: URL, session: URLSession) async throws -> Bool {
        if let remoteHash = e.hash?.lowercased() {
            let mine = l.audioHash ?? Self.sha256(audioURL(l))
            return mine?.lowercased() == remoteHash
        }
        guard let audio = e.audio, let url = URL(string: audio, relativeTo: base)?.absoluteURL else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"
        guard let (_, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse, http.statusCode == 200,
              http.expectedContentLength > 0,
              let size = (try? FileManager.default.attributesOfItem(atPath: audioURL(l).path)[.size]) as? NSNumber else { return false }
        return size.int64Value == http.expectedContentLength
    }

    nonisolated private static func sha256(_ url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func fetchFile(_ url: URL, to target: URL, session: URLSession, progress: @escaping @Sendable (Double) -> Void) async throws {
        let observer = DownloadProgress(progress)
        let (tmp, response) = try await session.download(from: url, delegate: observer)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw SyncError.badResponse }
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: tmp, to: target)
    }

    private enum SyncError: Error { case badResponse }

    private static func describe(_ error: Error) -> String {
        if let e = error as? URLError {
            switch e.code {
            case .cannotConnectToHost, .timedOut, .cannotFindHost, .networkConnectionLost, .notConnectedToInternet, .dnsLookupFailed:
                return "Mac nicht erreichbar. Läuft der Podcast-Vertoner, ist unter „iPhone“ die Freigabe an und sind beide im selben WLAN? Falls iOS gefragt hat: Zugriff aufs lokale Netzwerk muss erlaubt sein (Einstellungen › Apps › Lern-Podcast)."
            case .badURL, .unsupportedURL:
                return "Die Adresse stimmt nicht. Sie sieht so aus: 192.168.178.20:47822"
            default:
                return "Verbindung fehlgeschlagen: \(e.localizedDescription)"
            }
        }
        if error is DecodingError || error is SyncError {
            return "Der Mac hat unerwartet geantwortet. Ist das wirklich die Adresse aus dem Podcast-Vertoner?"
        }
        return error.localizedDescription
    }
}

private final class DownloadProgress: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let onChange: @Sendable (Double) -> Void
    private var observation: NSKeyValueObservation?

    init(_ onChange: @escaping @Sendable (Double) -> Void) {
        self.onChange = onChange
    }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        observation = task.progress.observe(\.fractionCompleted) { [onChange] p, _ in
            onChange(p.fractionCompleted)
        }
    }
}
