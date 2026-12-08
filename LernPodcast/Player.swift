import AVFoundation
import MediaPlayer
import Observation
import UIKit

@Observable
@MainActor
final class Player {
    private(set) var current: Chapter?
    private(set) var lyrics: Lyrics?
    private(set) var isPlaying = false
    private(set) var time: Double = 0
    private(set) var duration: Double = 0
    var rate: Float {
        didSet {
            UserDefaults.standard.set(rate, forKey: "rate")
            player.defaultRate = rate
            if isPlaying { player.rate = rate }
            updateNowPlaying()
        }
    }

    @ObservationIgnored private let library: Library
    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var lastSaved = Date.distantPast
    @ObservationIgnored private var scrubbing = false

    static let rates: [Float] = [0.75, 1, 1.1, 1.25, 1.5, 1.75, 2]

    init(library: Library) {
        self.library = library
        let saved = UserDefaults.standard.float(forKey: "rate")
        rate = saved > 0 ? saved : 1
        player.defaultRate = rate
        player.automaticallyWaitsToMinimizeStalling = false
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, policy: .longFormAudio)
        observe()
        setupRemote()
        if let id = UserDefaults.standard.string(forKey: "current"), let ch = library.chapter(id) {
            load(ch, autoplay: false)
        }
    }

    var index: Int? { library.index(of: current) }
    var queue: [Chapter] { library.siblings(of: current) }
    var hasPrevious: Bool { (index ?? 0) > 0 }
    var hasNext: Bool { index.map { $0 + 1 < queue.count } ?? false }
    var position: Position? { lyrics?.locate(time) }

    func load(_ chapter: Chapter, autoplay: Bool, at start: Double? = nil) {
        savePosition()
        if library.finished.contains(chapter.id) {
            library.setFinished(chapter.id, false)
            library.setPosition(chapter.id, 0)
        }
        let item = AVPlayerItem(url: library.audioURL(chapter))
        item.audioTimePitchAlgorithm = .timeDomain
        player.replaceCurrentItem(with: item)
        current = chapter
        lyrics = library.lyrics(for: chapter)
        duration = chapter.duration
        UserDefaults.standard.set(chapter.id, forKey: "current")
        if let end = endObserver { NotificationCenter.default.removeObserver(end) }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.finishedChapter() }
        }
        let t = start ?? library.resumePoint(chapter)
        time = t
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        Task { [weak self] in
            if let d = try? await item.asset.load(.duration), d.seconds.isFinite, d.seconds > 0 {
                await MainActor.run {
                    guard let self, self.current?.id == chapter.id else { return }
                    self.duration = d.seconds
                    self.updateNowPlaying()
                }
            }
        }
        if autoplay { play() }
        updateNowPlaying()
    }

    func play() {
        guard player.currentItem != nil else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.playImmediately(atRate: rate)
    }

    func pause() {
        player.pause()
        savePosition()
    }

    func toggle() {
        if isPlaying { pause() } else { play() }
    }

    func skip(_ seconds: Double) {
        seek(to: time + seconds)
    }

    func seek(to target: Double) {
        guard current != nil else { return }
        let t = min(max(0, target), max(0, duration - 0.2))
        time = t
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        savePosition()
        updateNowPlaying()
    }

    func scrub(to t: Double, ending: Bool) {
        scrubbing = !ending
        time = t
        if ending { seek(to: t) }
    }

    func next() {
        guard let i = index, i + 1 < queue.count else { return }
        load(queue[i + 1], autoplay: isPlaying)
    }

    func previous() {
        guard let i = index, i > 0 else { return }
        load(queue[i - 1], autoplay: isPlaying)
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        current = nil
        lyrics = nil
        time = 0
        duration = 0
        UserDefaults.standard.removeObject(forKey: "current")
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func savePosition() {
        guard let id = current?.id else { return }
        if time > 1, library.finished.contains(id) { library.setFinished(id, false) }
        library.setPosition(id, time)
        lastSaved = Date()
    }

    private func finishedChapter() {
        guard let ch = current else { return }
        time = 0
        library.setPosition(ch.id, 0)
        library.setFinished(ch.id, true)
        if let i = index, i + 1 < queue.count {
            load(queue[i + 1], autoplay: true)
        } else {
            player.pause()
            time = 0
            player.seek(to: .zero)
            updateNowPlaying()
        }
    }

    private func observe() {
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 10), queue: .main) { [weak self] t in
            MainActor.assumeIsolated {
                guard let self, !self.scrubbing, t.seconds.isFinite else { return }
                self.time = t.seconds
                if self.isPlaying, Date().timeIntervalSince(self.lastSaved) > 3 { self.savePosition() }
            }
        }
        statusObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
            let playing = p.timeControlStatus != .paused
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.isPlaying != playing else { return }
                    self.isPlaying = playing
                    if !playing { self.savePosition() }
                    self.updateNowPlaying()
                }
            }
        }
    }

    private func setupRemote() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.play() }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.pause() }; return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.toggle() }; return .success }
        c.skipBackwardCommand.preferredIntervals = [15]
        c.skipForwardCommand.preferredIntervals = [15]
        c.skipBackwardCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.skip(-15) }; return .success }
        c.skipForwardCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.skip(15) }; return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.next() }; return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.previous() }; return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            guard let e = e as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            MainActor.assumeIsolated { self?.seek(to: e.positionTime) }
            return .success
        }
        c.changePlaybackRateCommand.supportedPlaybackRates = Self.rates.map { NSNumber(value: $0) }
        c.changePlaybackRateCommand.addTarget { [weak self] e in
            guard let e = e as? MPChangePlaybackRateCommandEvent else { return .commandFailed }
            MainActor.assumeIsolated { self?.rate = e.playbackRate }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let ch = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: ch.title,
            MPMediaItemPropertyArtist: "LF1 Lern-Podcast",
            MPMediaItemPropertyAlbumTitle: library.podcast(ch.podcast)?.title ?? "Mediengestaltung",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: time,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(rate),
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue
        ]
        if let i = index {
            info[MPNowPlayingInfoPropertyPlaybackQueueIndex] = i
            info[MPNowPlayingInfoPropertyPlaybackQueueCount] = queue.count
        }
        if let art = Self.artwork { info[MPMediaItemPropertyArtwork] = art }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private nonisolated static let artwork: MPMediaItemArtwork? = makeArtwork()

    private nonisolated static func makeArtwork() -> MPMediaItemArtwork? {
        guard let image = UIImage(named: "Cover") else { return nil }
        return MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
