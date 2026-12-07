import Foundation
import Observation

struct Chapter: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var duration: Double
    var audioVersion: String
    var lyricsVersion: String?
}

private struct RemoteOverview: Decodable {
    struct Entry: Decodable {
        let id: String
        let title: String
        let duration: Double?
        let audio: String?
        let lyrics: String?
    }
    let scripts: [Entry]
}

@Observable
@MainActor
final class Library {
    private(set) var chapters: [Chapter] = []
    private(set) var positions: [String: Double]
    private(set) var finished: Set<String>
    var server: String {
        didSet { defaults.set(server, forKey: "server") }
    }
    private(set) var lastSync: Date?
    private(set) var syncing = false
    private(set) var syncStatus: String?
    private(set) var syncError: String?
    private(set) var syncProgress: Double = 0

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var lyricsCache: [String: Lyrics] = [:]

    static let folder = URL.documentsDirectory.appending(path: "Kapitel", directoryHint: .isDirectory)
    private static let manifest = folder.appending(path: "kapitel.json")

    init() {
        server = defaults.string(forKey: "server") ?? ""
        positions = defaults.dictionary(forKey: "positions") as? [String: Double] ?? [:]
        finished = Set(defaults.stringArray(forKey: "finished") ?? [])
        lastSync = defaults.object(forKey: "lastSync") as? Date
        if let data = try? Data(contentsOf: Self.manifest),
           let list = try? JSONDecoder().decode([Chapter].self, from: data) {
            chapters = list.filter { FileManager.default.fileExists(atPath: audioURL($0.id).path) }
        }
    }

    func audioURL(_ id: String) -> URL { Self.folder.appending(path: "\(id).wav") }
    func lyricsURL(_ id: String) -> URL { Self.folder.appending(path: "\(id).json") }

    func chapter(_ id: String?) -> Chapter? { chapters.first { $0.id == id } }

    func index(of id: String?) -> Int? { chapters.firstIndex { $0.id == id } }

    func lyrics(for id: String) -> Lyrics? {
        if let l = lyricsCache[id] { return l }
        guard let data = try? Data(contentsOf: lyricsURL(id)),
              let file = try? JSONDecoder().decode(LyricsFile.self, from: data) else { return nil }
        let l = Lyrics(file: file)
        lyricsCache[id] = l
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

    func resumePoint(_ id: String) -> Double {
        guard let saved = positions[id], saved > 0.5 else { return 0 }
        return lyrics(for: id)?.lineStart(at: saved) ?? max(0, saved - 2)
    }

    func progress(_ chapter: Chapter) -> Double {
        if finished.contains(chapter.id) { return 1 }
        guard chapter.duration > 0 else { return 0 }
        return min(1, (positions[chapter.id] ?? 0) / chapter.duration)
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

    func sync() async {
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
            let (data, response) = try await session.data(from: base.appending(path: "api/scripts"))
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw SyncError.badResponse }
            let remote = try JSONDecoder().decode(RemoteOverview.self, from: data).scripts.filter { $0.audio != nil }
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)

            let todo = remote.filter { r in
                let local = chapter(r.id)
                return local?.audioVersion != r.audio || !FileManager.default.fileExists(atPath: audioURL(r.id).path)
            }
            var result: [Chapter] = []
            var done = 0
            for r in remote {
                guard let audio = r.audio, let audioRemote = URL(string: audio, relativeTo: base)?.absoluteURL else { continue }
                var ch = chapter(r.id) ?? Chapter(id: r.id, title: r.title, duration: r.duration ?? 0, audioVersion: "", lyricsVersion: nil)
                ch.title = r.title
                if todo.contains(where: { $0.id == r.id }) {
                    syncStatus = "Lade „\(r.title)“ (\(done + 1) von \(todo.count))"
                    let base = Double(done) / Double(todo.count)
                    let step = 1 / Double(todo.count)
                    try await download(audioRemote, to: audioURL(r.id), session: session) { [weak self] f in
                        Task { @MainActor in self?.syncProgress = base + step * f }
                    }
                    ch.audioVersion = audio
                    ch.duration = r.duration ?? ch.duration
                    done += 1
                    syncProgress = Double(done) / Double(todo.count)
                }
                if let lyrics = r.lyrics, let url = URL(string: lyrics, relativeTo: base)?.absoluteURL {
                    if ch.lyricsVersion != lyrics || !FileManager.default.fileExists(atPath: lyricsURL(r.id).path) {
                        let (json, resp) = try await session.data(from: url)
                        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw SyncError.badResponse }
                        try json.write(to: lyricsURL(r.id), options: .atomic)
                        ch.lyricsVersion = lyrics
                        lyricsCache[r.id] = nil
                    }
                } else {
                    try? FileManager.default.removeItem(at: lyricsURL(r.id))
                    ch.lyricsVersion = nil
                    lyricsCache[r.id] = nil
                }
                if let d = lyrics(for: r.id)?.duration, d > 0 { ch.duration = d }
                result.append(ch)
            }

            let keep = Set(result.map(\.id))
            for old in chapters where !keep.contains(old.id) {
                try? FileManager.default.removeItem(at: audioURL(old.id))
                try? FileManager.default.removeItem(at: lyricsURL(old.id))
                lyricsCache[old.id] = nil
            }
            chapters = result
            try JSONEncoder().encode(result).write(to: Self.manifest, options: .atomic)
            lastSync = Date()
            defaults.set(lastSync, forKey: "lastSync")
            syncProgress = 1
            syncStatus = todo.isEmpty
                ? "Alles aktuell, \(result.count) Kapitel offline verfügbar."
                : "Fertig: \(todo.count) Kapitel geladen, \(result.count) offline verfügbar."
        } catch {
            syncStatus = nil
            syncError = Self.describe(error)
        }
    }

    private func download(_ url: URL, to target: URL, session: URLSession, progress: @escaping @Sendable (Double) -> Void) async throws {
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
