import Foundation
import Observation

/// What Spin This needs of Last.fm: `Scrobbler` in the apps, a fake in tests.
@MainActor
public protocol SpinScrobbling: AnyObject {
    var takesListens: Bool { get }
    @discardableResult func add(_ scrobbles: [Scrobble]) -> Int
    func sendNowPlaying(_ nowPlaying: Scrobble)
}

extension Scrobbler: SpinScrobbling {}

/// Spin This, shared by the Mac and iPhone apps: the copy playing on your own turntable or CD player, followed by the
/// clock (`Spin`), its tracks scrobbled to Last.fm as they count and announced as Now Playing; and copies you already
/// listened to, scrobbled at once (`scrobble(_:tracks:endingAt:)`). The spin is saved (Application Support
/// `MusicLibrary/spin.json`), so it carries on after the app is suspended or quits; nothing goes in the library.
@MainActor @Observable
public final class SpinController {
    public private(set) var spin: Spin?

    /// Called before a spin starts or resumes, so the app pauses its own player and previews.
    @ObservationIgnored public var onWillSpin: (@MainActor () -> Void)?

    @ObservationIgnored private let scrobbler: any SpinScrobbling
    @ObservationIgnored private let url: URL
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var announced: String?

    public init(scrobbler: any SpinScrobbling, url: URL = SpinController.defaultURL) {
        self.scrobbler = scrobbler
        self.url = url
        spin = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Spin.self, from: $0) }?.validated()
        refresh()
    }

    public static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("MusicLibrary/spin.json")
    }

    /// Spin This shows: Last.fm is connected and scrobbling is on.
    public var isAvailable: Bool { scrobbler.takesListens }

    /// A spin that's playing, paused or waiting for a flip (not a finished one).
    public var isActive: Bool { spin.map { !$0.isFinished } ?? false }

    public func isSpinning(itemID: String) -> Bool { spin?.album.itemID == itemID && isActive }

    // MARK: Playing now

    /// Puts `album` on from track `index`; a spin of another copy ends first (its listens that count are sent).
    public func start(_ album: SpinAlbum, at index: Int = 0, now: Date = Date()) {
        onWillSpin?()
        if spin != nil { change(now: now) { $0.stop(at: now) } }
        announced = nil
        spin = Spin(album: album, startingAt: index, now: now)
        save()
        refresh(now: now)
    }

    public func pause(now: Date = Date()) { change(now: now) { $0.pause(at: now) } }

    /// Resumes, or plays the next side once it's on.
    public func resume(now: Date = Date()) {
        onWillSpin?()
        change(now: now) { $0.resume(at: now) }
    }

    public func togglePause(now: Date = Date()) {
        guard let spin else { return }
        if case .playing = spin.advanced(to: now).phase { pause(now: now) } else { resume(now: now) }
    }

    public func next(now: Date = Date()) { change(now: now) { $0.next(at: now) } }
    public func previous(now: Date = Date()) { change(now: now) { $0.previous(at: now) } }

    public func jump(to index: Int, now: Date = Date()) {
        onWillSpin?()
        change(now: now) { $0.jump(to: index, at: now) }
    }

    /// Lifts the needle: what counts is sent and the spin shows as finished until it's closed.
    public func stop(now: Date = Date()) { change(now: now) { $0.stop(at: now) } }

    /// Stops the spin (sending what counts) and forgets it. It never goes back through `refresh`, which closes a stale
    /// spin: 1.41–1.43.0 did, and a finished spin over an hour old stays stale when stopped again, so the two called
    /// each other until the stack ran out (a crash at launch).
    public func close(now: Date = Date()) {
        if var s = spin {
            s.stop(at: now)
            sendDue(&s, now: now)
        }
        spin = nil
        announced = nil
        save()
        ticker?.cancel()
        ticker = nil
    }

    /// Catches the spin up with the clock: sends the listens that count, announces a new track, ends a stale spin.
    /// Runs every few seconds while a spin plays; call it too when the app becomes active.
    public func refresh(now: Date = Date()) {
        guard var s = spin else { return }
        s.advance(to: now)
        sendDue(&s, now: now)
        if case .playing = s.phase, let c = s.current(at: now), let start = c.startedAt {
            let key = SpinListen(index: c.index, startedAt: start, listened: 0).key
            if key != announced {
                announced = key
                scrobbler.sendNowPlaying(s.album.scrobble(c.index, startedAt: start))
            }
        } else {
            announced = nil
        }
        if s != spin { spin = s; save() }
        if s.isStale(at: now) {
            close(now: now)
            return
        }
        updateTicker()
    }

    /// Queues the listens that count now and marks them sent.
    private func sendDue(_ s: inout Spin, now: Date) {
        let due = s.due(at: now)
        guard !due.isEmpty, scrobbler.takesListens else { return }
        let album = s.album
        scrobbler.add(due.map { album.scrobble($0.index, startedAt: $0.startedAt) })
        s.scrobbled.formUnion(due.map(\.key))
    }

    private func change(now: Date, _ edit: (inout Spin) -> Void) {
        guard var s = spin else { return }
        edit(&s)
        spin = s
        save()
        refresh(now: now)
    }

    private func updateTicker() {
        let playing = if case .playing = spin?.phase { true } else { false }
        if playing, ticker == nil {
            ticker = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5))
                    guard !Task.isCancelled else { return }
                    self?.refresh()
                }
            }
        } else if !playing {
            ticker?.cancel()
            ticker = nil
        }
    }

    private func save() {
        do {
            if let spin {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(spin).write(to: url, options: .atomic)
            } else {
                try? FileManager.default.removeItem(at: url)
            }
        } catch {}
    }

    // MARK: Already listened

    /// Scrobbles `tracks` of `album` heard one after another, ending at `end`. Returns how many were queued.
    @discardableResult
    public func scrobble(_ album: SpinAlbum, tracks: [Int], endingAt end: Date, now: Date = Date()) -> Int {
        scrobbler.add(album.backdated(tracks, endingAt: min(end, now), now: now))
    }
}
