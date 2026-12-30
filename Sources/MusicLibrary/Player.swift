import AVFoundation
import AppKit
import MediaPlayer
import MusicLibraryCore

private struct ImageBox: @unchecked Sendable { let image: NSImage }

@MainActor @Observable
final class Player {
    private(set) var queue = PlayQueue()
    var isPlaying = false
    var currentTime: Double = 0
    var duration: Double = 0
    var volume: Float = 1 { didSet { avPlayer.volume = volume } }
    var cover: NSImage?
    var lastError: String?
    var root: URL
    var outputState: OutputState?
    var matchOutputRate = true
    var matchOutputBitDepth = true
    @ObservationIgnored var formatProvider: (@MainActor (Track) async -> AudioFormat?)?
    /// Called when a track actually starts playing (after any output format change).
    @ObservationIgnored var onTrackStart: (@MainActor (Track) -> Void)?
    /// Called on every playback position update.
    @ObservationIgnored var onProgress: (@MainActor (Track, Double, Bool) -> Void)?
    /// Called before playback starts or resumes (stops a catalog preview).
    @ObservationIgnored var onWillPlay: (@MainActor () -> Void)?
    /// Called when playback stops for good: the queue ran out or the player was stopped.
    @ObservationIgnored var onPlaybackEnded: (@MainActor () -> Void)?
    /// A song offloaded to iCloud (D20) is downloaded before it plays (`download`, false when it can't be), and the next
    /// one in the queue is fetched ahead while the current one plays (`prefetch`).
    @ObservationIgnored var isOffloaded: (@MainActor (Track) -> Bool)?
    @ObservationIgnored var download: (@MainActor (Track) async -> Bool)?
    @ObservationIgnored var prefetch: (@MainActor (Track) -> Void)?
    /// A song with no file, played from Apple Music (`Track.isStreamed`): where its clip is (nil: Apple doesn't have
    /// it), its cover, and looking up the next one ahead.
    @ObservationIgnored var streamURL: (@MainActor (Track) async throws -> URL?)?
    @ObservationIgnored var streamCover: (@MainActor (Track) -> URL?)?
    @ObservationIgnored var prefetchStream: (@MainActor (Track) -> Void)?
    /// The current song is being looked up on Apple Music before it plays.
    private(set) var isFindingStream = false
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    /// The current song is being downloaded from iCloud before it plays.
    private(set) var isDownloading = false
    /// The player's audio goes to an AirPlay device (picked with `AirPlayButton`), not the Mac's output: the
    /// output device's format is left alone.
    private(set) var isAirPlaying = false
    /// The queue ran out; pressing play again starts the last track over as a new play.
    @ObservationIgnored private var finishedQueue = false
    /// The current song was restored at launch and isn't loaded yet: playing it loads it from `currentTime`.
    /// Until then the output device is left alone and no play is recorded.
    @ObservationIgnored private var restoredPaused = false
    @ObservationIgnored let matcher: OutputMatcher
    @ObservationIgnored private var loadGeneration = 0

    @ObservationIgnored private let avPlayer = AVPlayer()
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var airPlayObservation: NSKeyValueObservation?

    /// The player `AirPlayButton`'s route picker routes.
    var routedPlayer: AVPlayer { avPlayer }

    var currentTrack: Track? { queue.current }

    init(root: URL, matcher: OutputMatcher) {
        self.root = root
        self.matcher = matcher
        timeObserver = avPlayer.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                let t = time.seconds
                if t.isFinite {
                    self.currentTime = t
                    if let track = self.currentTrack { self.onProgress?(track, t, self.isPlaying) }
                }
                if let d = self.avPlayer.currentItem?.duration.seconds, d.isFinite, d > 0 { self.duration = d }
            }
        }
        airPlayObservation = avPlayer.observe(\.isExternalPlaybackActive, options: [.initial, .new]) { @Sendable [weak self] player, _ in
            let active = player.isExternalPlaybackActive
            Task { @MainActor in self?.airPlayChanged(active) }
        }
        setupRemoteCommands()
    }

    /// Going to AirPlay puts the Mac's output device back as it was (the music no longer plays there); coming back,
    /// the next song matches it again.
    private func airPlayChanged(_ active: Bool) {
        guard active != isAirPlaying else { return }
        isAirPlaying = active
        guard active else { return }
        outputState = nil
        let matcher = matcher
        Task.detached { matcher.restoreAll() }
    }

    /// Plays `tracks` from `startAt`, replacing the queue. `source` names the list ("Next from …").
    func play(queue tracks: [Track], startAt: Int, source: String? = nil) {
        guard tracks.indices.contains(startAt) else { return }
        queue.replace(with: tracks, startAt: startAt, source: source)
        loadCurrent()
    }

    /// Queues `tracks` to play right after the current song; plays them if nothing is playing.
    func playNext(_ tracks: [Track]) { enqueue { $0.playNext(tracks) } }

    /// Appends `tracks` to the end of the queue; plays them if nothing is playing.
    func addToQueue(_ tracks: [Track]) { enqueue { $0.addToQueue(tracks) } }

    private func enqueue(_ change: (inout PlayQueue) -> Void) {
        let idle = currentTrack == nil
        change(&queue)
        if idle && currentTrack != nil { loadCurrent() }
    }

    /// Plays a queue entry now (double-click in the queue).
    func jump(to id: PlayQueue.Entry.ID) {
        if queue.jump(to: id) { loadCurrent() } else if id == queue.currentEntry?.id { seek(to: 0) }
    }

    func removeFromQueue(_ ids: Set<PlayQueue.Entry.ID>) { queue.remove(ids) }
    func clearQueued() { queue.clearQueued() }

    /// Drops songs removed from the library from the queue. When the current one was removed, the next one plays
    /// in its place (or waits, if paused), and playback stops when nothing is left.
    func removeTracks(_ ids: Set<Int64>) {
        guard queue.removeTracks(ids) else { return }
        guard let current = currentTrack else { stop(); return }
        if isPlaying { loadCurrent(); return }
        loadGeneration += 1
        avPlayer.pause()
        avPlayer.replaceCurrentItem(with: nil)
        finishedQueue = false
        restoredPaused = true
        currentTime = 0
        duration = current.duration
        loadCover(for: current)
    }
    func moveQueued(from offsets: IndexSet, to destination: Int) { queue.moveQueued(from: offsets, to: destination) }
    func moveUpcoming(from offsets: IndexSet, to destination: Int) { queue.moveUpcoming(from: offsets, to: destination) }

    /// The queue to save when the app quits.
    var snapshot: PlayQueue.Snapshot? { queue.snapshot(position: currentTime) }

    /// Puts back a queue saved at the last quit, paused where it was.
    func restore(_ snapshot: PlayQueue.Snapshot, track: (Int64) -> Track?) {
        guard currentTrack == nil, let position = queue.restore(snapshot, track: track), let current = currentTrack else { return }
        restoredPaused = true
        isPlaying = false
        duration = current.duration
        currentTime = min(position, max(0, current.duration - 1))
        loadCover(for: current)
    }

    func stop() {
        onPlaybackEnded?()
        finishedQueue = false
        restoredPaused = false
        loadGeneration += 1
        isDownloading = false
        isFindingStream = false
        avPlayer.pause()
        avPlayer.replaceCurrentItem(with: nil)
        queue.clear(); isPlaying = false; currentTime = 0; duration = 0; cover = nil; outputState = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    /// Starts the queue's current song, from `position` seconds in.
    private func loadCurrent(at position: Double = 0) {
        restoredPaused = false
        guard let track = queue.current else { return }
        isDownloading = false
        isFindingStream = false
        if track.isStreamed {
            findThenPlay(track, at: position)
            return
        }
        guard let url = track.resolvedFileURL(root: root), FileManager.default.fileExists(atPath: url.path) else {
            if isOffloaded?(track) == true, let download {
                downloadThenPlay(track, at: position, with: download)
                return
            }
            lastError = "File missing: \(track.path)"
            if queue.advance() { loadCurrent() } else { isPlaying = false }
            return
        }
        lastError = nil
        loadGeneration += 1
        let generation = loadGeneration
        avPlayer.pause()
        avPlayer.replaceCurrentItem(with: nil)
        isPlaying = true
        currentTime = position
        duration = track.duration
        loadCover(for: track)
        let matchRate = matchOutputRate && !isAirPlaying
        let matchBits = matchOutputBitDepth
        let matcher = matcher
        Task { [weak self] in
            var state: OutputState?
            if matchRate {
                var format = track.audioFormat
                if format == nil { format = await self?.formatProvider?(track) }
                if let format {
                    state = await Task.detached { matcher.apply(for: format, matchBitDepth: matchBits) }.value
                }
            }
            guard let self, generation == self.loadGeneration else { return }
            self.outputState = state
            self.start(url: url, at: position)
        }
    }

    /// Downloads an offloaded song, then plays it; one that can't be downloaded (offline, say) is skipped, like a
    /// missing file.
    private func downloadThenPlay(_ track: Track, at position: Double, with download: @escaping @MainActor (Track) async -> Bool) {
        loadGeneration += 1
        let generation = loadGeneration
        avPlayer.pause()
        avPlayer.replaceCurrentItem(with: nil)
        isPlaying = true
        isDownloading = true
        lastError = nil
        currentTime = position
        duration = track.duration
        loadCover(for: track)
        Task { [weak self] in
            let ok = await download(track)
            guard let self, generation == self.loadGeneration else { return }
            self.isDownloading = false
            if ok, let url = track.resolvedFileURL(root: self.root), FileManager.default.fileExists(atPath: url.path) {
                self.loadCurrent(at: position)
            } else {
                self.lastError = "Couldn't download “\(track.title)” from iCloud."
                if self.queue.advance() { self.loadCurrent() } else { self.isPlaying = false }
            }
        }
    }

    /// Finds a song on Apple Music, then plays its sample. One Apple doesn't have is skipped; when Apple can't be
    /// reached playback stops there, instead of running through the rest of the queue.
    private func findThenPlay(_ track: Track, at position: Double) {
        loadGeneration += 1
        let generation = loadGeneration
        avPlayer.pause()
        avPlayer.replaceCurrentItem(with: nil)
        isPlaying = true
        isFindingStream = true
        lastError = nil
        outputState = nil
        currentTime = position
        duration = AppleStream.sampleLength
        loadCover(for: track)
        Task { [weak self] in
            let result: Result<URL?, any Error>
            do { result = .success(try await self?.streamURL?(track)) } catch { result = .failure(error) }
            guard let self, generation == self.loadGeneration else { return }
            self.isFindingStream = false
            switch result {
            case .success(let url?): self.start(url: url, at: position)
            case .success(nil): self.skipStream("“\(track.title)” isn't on Apple Music.")
            case .failure: self.failStream("Couldn't reach Apple Music.")
            }
        }
    }

    /// Goes on to the next song, still saying why this one didn't play.
    private func skipStream(_ message: String) {
        if queue.advance() { loadCurrent() } else { failStream(message) }
        lastError = message
    }

    /// Stops at the current song; pressing play tries it again.
    private func failStream(_ message: String) {
        isPlaying = false
        restoredPaused = true
        currentTime = 0
        lastError = message
        updateNowPlaying()
    }

    /// The song after the current one, fetched ahead when it's offloaded or on Apple Music.
    private func prefetchNext() {
        if let index = queue.index, queue.entries.indices.contains(index + 1), queue.entries[index + 1].track.isStreamed {
            prefetchStream?(queue.entries[index + 1].track)
            return
        }
        guard let prefetch, let index = queue.entries.firstIndex(where: { $0.id == queue.currentEntry?.id }),
              queue.entries.indices.contains(index + 1) else { return }
        prefetch(queue.entries[index + 1].track)
    }

    private func start(url: URL, at position: Double) {
        // Without precise timing AVFoundation estimates positions in FLAC files without a seek table, so a seek
        // lands seconds away from where the clock says and the song runs past its length.
        let item = AVPlayerItem(asset: AVURLAsset(url: url, options: url.isFileURL ? [AVURLAssetPreferPreciseDurationAndTimingKey: true] : nil))
        let generation = loadGeneration
        statusObservation = url.isFileURL ? nil : item.observe(\.status) { @Sendable [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor in
                guard let self, generation == self.loadGeneration else { return }
                self.failStream("Couldn't play the sample from Apple Music.")
            }
        }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.trackEnded() }
        }
        finishedQueue = false
        avPlayer.replaceCurrentItem(with: item)
        avPlayer.volume = volume
        // Without a completion handler the seek may be asked for before the item is ready.
        if position > 0 { avPlayer.seek(to: CMTime(seconds: position, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }
        if isPlaying { onWillPlay?(); avPlayer.play() }
        // The time observer can still deliver the previous song's position after `loadCurrent` reset it.
        currentTime = position
        updateNowPlaying()
        if let track = currentTrack { onTrackStart?(track) }
        prefetchNext()
    }

    /// Reloads the current track's cover, after it was replaced.
    func reloadCover() {
        if let track = currentTrack { loadCover(for: track) }
    }

    private func loadCover(for track: Track) {
        cover = (track.isStreamed ? streamCover?(track) : track.coverURL(root: root)).flatMap { NSImage(contentsOf: $0) }
        updateNowPlaying()
    }

    private func trackEnded() {
        if queue.advance() {
            loadCurrent()
        } else {
            isPlaying = false
            avPlayer.seek(to: .zero)
            currentTime = 0
            updateNowPlaying()
            finishedQueue = true
            onPlaybackEnded?()
        }
    }

    func togglePlayPause() {
        guard let track = currentTrack else { return }
        if restoredPaused {
            loadCurrent(at: currentTime)
            return
        }
        // Songs queued after the queue ran out play instead of the last song again.
        if !isPlaying && finishedQueue && queue.advance() {
            loadCurrent()
            return
        }
        if isPlaying { avPlayer.pause() } else { onWillPlay?(); avPlayer.play() }
        isPlaying.toggle()
        updateNowPlaying()
        if isPlaying && finishedQueue {
            finishedQueue = false
            onTrackStart?(track)
        }
    }

    func next() {
        if queue.advance() { loadCurrent() }
    }

    func previous() {
        guard currentTrack != nil else { return }
        if currentTime > 3 || !queue.goBack() { seek(to: 0) } else { loadCurrent() }
    }

    func seek(to seconds: Double) {
        avPlayer.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = seconds
        updateNowPlaying()
    }

    private func updateNowPlaying() {
        guard let track = currentTrack else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.album,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if let image = cover {
            info[MPMediaItemPropertyArtwork] = Self.artwork(ImageBox(image: image))
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }

    /// Built outside the main actor: MediaPlayer calls the image handler on a background thread.
    nonisolated private static func artwork(_ box: ImageBox) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: box.image.size) { _ in box.image }
    }

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in if self?.isPlaying == false { self?.togglePlayPause() } }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in if self?.isPlaying == true { self?.togglePlayPause() } }
            return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = e.positionTime
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
    }
}
