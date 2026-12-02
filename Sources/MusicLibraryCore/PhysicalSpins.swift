import Foundation

// Scrobbling a CD or record you play on your own turntable or CD player (Spin This), not the app's digital copy.
// Last.fm only: nothing is written to the library's listening history.

/// One track of a copy you play, as it's sent to Last.fm.
public struct SpinTrack: Codable, Hashable, Sendable, Identifiable {
    public var id: Int { index }
    /// Its place in the whole copy, from 0.
    public var index: Int
    /// The side (a record) or disc (a CD) it's on, an index into `SpinAlbum.sides`.
    public var side: Int
    public var number: Int
    /// A record's printed position ("A1", "B2"); nil on CDs.
    public var position: String?
    public var title: String
    public var artist: String
    /// Seconds; nil when neither the release nor the library knows.
    public var duration: Double?
    public var recordingID: String?

    public init(index: Int, side: Int, number: Int, position: String? = nil, title: String, artist: String,
                duration: Double? = nil, recordingID: String? = nil) {
        self.index = index; self.side = side; self.number = number; self.position = position
        self.title = title; self.artist = artist
        self.duration = duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        self.recordingID = recordingID.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// "A1" on a record, else the track number.
    public var label: String { position ?? String(number) }
}

/// A copy (CD or record) as it's played: its tracks in order and where each side or disc starts.
public struct SpinAlbum: Codable, Hashable, Sendable {
    public var itemID: String
    public var album: String
    public var artist: String
    public var isVinyl: Bool
    /// "Vinyl #12", when the copy has a label.
    public var label: String?
    /// "Side A", "Disc 2", "Record 1"; one empty name for a single CD.
    public var sides: [String]
    public var tracks: [SpinTrack]

    public init(itemID: String, album: String, artist: String, isVinyl: Bool, label: String? = nil,
                sides: [String], tracks: [SpinTrack]) {
        self.itemID = itemID; self.album = album; self.artist = artist; self.isVinyl = isVinyl; self.label = label
        self.sides = sides; self.tracks = tracks
    }

    /// The copy's tracks: the item page's rows (`AlbumTracklist.merge` of its library songs and the release's track
    /// list). A record's sides come from its positions ("A1", "B2"); without them each record is one side. A CD's
    /// discs are its sides. Nil for a copy that isn't a CD or record, or without tracks.
    public static func make(item: CollectionItem, rows: [AlbumTracklist.Row]) -> SpinAlbum? {
        let isVinyl: Bool
        switch item.medium {
        case .cd: isVinyl = false
        case .vinyl: isVinyl = true
        default: return nil
        }
        struct Raw { var disc: Int; var number: Int; var position: String?; var title: String; var artist: String
                     var duration: Double?; var recording: String? }
        let raws: [Raw] = rows.enumerated().compactMap { i, row in
            switch row {
            case .owned(let t, let e):
                let title = t.title.isEmpty ? (e?.title ?? "") : t.title
                return Raw(disc: row.disc, number: e?.number ?? t.trackNo ?? i + 1, position: e?.position, title: title,
                           artist: t.artist.isEmpty ? (e?.artist ?? "") : t.artist,
                           duration: t.duration > 0 ? t.duration : e?.duration,
                           recording: t.metadata.mbRecordingId ?? e?.recordingId)
            case .missing(let e):
                return Raw(disc: e.disc, number: e.number, position: e.position, title: e.title, artist: e.artist,
                           duration: e.duration, recording: e.recordingId)
            }
        }
        .filter { !$0.title.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !raws.isEmpty else { return nil }

        var sides: [String] = []
        var keys: [String] = []
        var tracks: [SpinTrack] = []
        let discs = Set(raws.map(\.disc)).count
        for raw in raws {
            let key: String
            let name: String
            if isVinyl, let letters = sideLetters(raw.position) {
                key = "\(raw.disc)-\(letters)"
                name = "Side \(letters)"
            } else if isVinyl, raw.position != nil, let last = keys.last, last.hasPrefix("\(raw.disc)-"), last != "\(raw.disc)" {
                // A position without a side ("1", "2") after lettered ones on the same record: the same side.
                key = last
                name = sides[sides.count - 1]
            } else {
                key = "\(raw.disc)"
                name = isVinyl ? "Record \(raw.disc)" : (discs > 1 ? "Disc \(raw.disc)" : "")
            }
            if keys.last != key {
                keys.append(key)
                sides.append(name)
            }
            tracks.append(SpinTrack(index: tracks.count, side: sides.count - 1, number: raw.number,
                                    position: isVinyl ? raw.position : nil, title: raw.title,
                                    artist: raw.artist.isEmpty ? item.artist : raw.artist,
                                    duration: raw.duration, recordingID: raw.recording))
        }
        // A record with no positions at all: "Record 1" alone says nothing.
        if sides == ["Record 1"] { sides = [""] }
        return SpinAlbum(itemID: item.id, album: item.album, artist: item.artist, isVinyl: isVinyl,
                         label: item.sticker?.text, sides: sides, tracks: tracks)
    }

    /// "A" of "A1", "AA" of "AA2", "C" of "C"; nil for "1" or nil.
    static func sideLetters(_ position: String?) -> String? {
        guard let position else { return nil }
        let letters = position.trimmingCharacters(in: .whitespaces).prefix { $0.isLetter && $0.isASCII }.uppercased()
        return letters.isEmpty || letters.count > 2 ? nil : letters
    }

    public func tracks(onSide side: Int) -> [SpinTrack] { tracks.filter { $0.side == side } }

    /// What Last.fm gets for a listen of track `index` that started at `startedAt`.
    public func scrobble(_ index: Int, startedAt: Date) -> Scrobble {
        let t = tracks[index]
        return Scrobble(artist: t.artist, track: t.title, album: album,
                        albumArtist: album.isEmpty || artist == t.artist ? "" : artist,
                        timestamp: Int(startedAt.timeIntervalSince1970),
                        duration: t.duration.map { Int($0.rounded()) }, trackNumber: t.number, mbid: t.recordingID)
    }

    // MARK: Already listened

    /// A track's length, or an estimate for one nobody knows: the median of the copy's known lengths, else 3½ min.
    public func estimatedDuration(_ index: Int) -> Double {
        if let d = tracks[index].duration { return d }
        let known = tracks.compactMap(\.duration).sorted()
        return known.isEmpty ? 210 : known[known.count / 2]
    }

    /// How long `indices` take, played one after another.
    public func length(of indices: [Int]) -> Double {
        indices.filter(tracks.indices.contains).reduce(0) { $0 + estimatedDuration($1) }
    }

    /// Scrobbles for `indices` heard one after another and ending at `end`, timed backwards from it. Tracks of 30
    /// seconds or less take their time but aren't scrobbled (Last.fm ignores them); so are listens older than two
    /// weeks (Last.fm refuses them).
    public func backdated(_ indices: [Int], endingAt end: Date, now: Date = Date()) -> [Scrobble] {
        var at = end
        var result: [Scrobble] = []
        for i in indices.filter(tracks.indices.contains).sorted().reversed() {
            at = at.addingTimeInterval(-estimatedDuration(i))
            guard Spin.counts(listened: estimatedDuration(i), duration: tracks[i].duration, movedOn: true),
                  now.timeIntervalSince(at) < ScrobbleQueue.maxAge else { continue }
            let s = scrobble(i, startedAt: at)
            if s.isSubmittable { result.append(s) }
        }
        return result.reversed()
    }
}

/// One listen of one track during a spin.
public struct SpinListen: Codable, Hashable, Sendable {
    public var index: Int
    public var startedAt: Date
    public var listened: Double
    /// You said the record moved on (Next, or a later track picked): it counts once it played 30 seconds.
    public var movedOn: Bool

    public init(index: Int, startedAt: Date, listened: Double, movedOn: Bool = false) {
        self.index = index; self.startedAt = startedAt; self.listened = listened; self.movedOn = movedOn
    }

    /// Once per listen: a track started at the same second is the same listen.
    public var key: String { "\(index)@\(Int(startedAt.timeIntervalSince1970))" }
}

/// A copy playing on your turntable or CD player, followed by the clock: the app can't hear it, so the track playing
/// is worked out from when it was put on, the track lengths, pauses and your corrections. Everything is computed from
/// those dates, so it stays right while the app is suspended or quits; `advance(to:)` catches up.
public struct Spin: Codable, Hashable, Sendable {
    public enum Phase: Codable, Hashable, Sendable {
        /// Track `index` was at `position` seconds at `since`; it started at `trackStartedAt`.
        case playing(index: Int, position: Double, since: Date, trackStartedAt: Date)
        /// Stopped at `position` in track `index` (not started when `trackStartedAt` is nil).
        case paused(index: Int, position: Double, trackStartedAt: Date?, at: Date)
        /// A side or disc ended: waiting for you to put on the one track `index` starts.
        case waiting(index: Int, since: Date)
        case finished(at: Date)
    }

    public var album: SpinAlbum
    public var phase: Phase
    /// Listens that are over, oldest first.
    public var listens: [SpinListen] = []
    /// Keys (`SpinListen.key`) of the listens sent to Last.fm.
    public var scrobbled: Set<String> = []

    public init(album: SpinAlbum, startingAt index: Int = 0, now: Date = Date()) {
        self.album = album
        let start = album.tracks.indices.contains(index) ? index : 0
        phase = .playing(index: start, position: 0, since: now, trackStartedAt: now)
    }

    /// The Last.fm rule (`ListenTracker`) for a listen: over 30 seconds long and heard for half its length or 4 minutes;
    /// a track nobody knows the length of counts at 4 minutes. One you moved on from counts once it played 30 seconds.
    public static func counts(listened: Double, duration: Double?, movedOn: Bool) -> Bool {
        if let duration, duration <= ListenTracker.minimumDuration { return false }
        let threshold = duration.map { min($0 / 2, ListenTracker.maximumThreshold) } ?? ListenTracker.maximumThreshold
        return listened >= threshold || (movedOn && listened >= ListenTracker.minimumDuration)
    }

    /// Each side or disc stops on its own: the app waits for the flip. A spin left waiting or paused this long ends.
    public static let staleAfter: TimeInterval = 6 * 3600

    // MARK: The clock

    /// Moves the spin up to `now`: tracks that ended are listens, and a side that ended waits for the next one.
    public mutating func advance(to now: Date) {
        guard case .playing(var i, var position, var since, var trackStart) = phase else { return }
        while album.tracks.indices.contains(i) {
            let elapsed = max(0, now.timeIntervalSince(since))
            guard let duration = album.tracks[i].duration, position + elapsed >= duration else {
                phase = .playing(index: i, position: position, since: since, trackStartedAt: trackStart)
                return
            }
            let end = since.addingTimeInterval(max(0, duration - position))
            listens.append(SpinListen(index: i, startedAt: trackStart, listened: duration))
            let next = i + 1
            guard album.tracks.indices.contains(next) else {
                phase = .finished(at: end)
                return
            }
            if album.tracks[next].side != album.tracks[i].side {
                phase = .waiting(index: next, since: end)
                return
            }
            i = next; position = 0; since = end; trackStart = end
        }
        phase = .finished(at: now)
    }

    public func advanced(to now: Date) -> Spin {
        var copy = self
        copy.advance(to: now)
        return copy
    }

    /// The track playing or paused and how far into it, after `advance(to:)`.
    public func current(at now: Date) -> (index: Int, position: Double, startedAt: Date?)? {
        switch phase {
        case .playing(let i, let position, let since, let start):
            return (i, position + max(0, now.timeIntervalSince(since)), start)
        case .paused(let i, let position, let start, _):
            return (i, position, start)
        case .waiting, .finished:
            return nil
        }
    }

    /// The listen in progress, if the current track has started.
    func currentListen(at now: Date, movedOn: Bool = false) -> SpinListen? {
        guard let c = current(at: now), let start = c.startedAt, c.position > 0 else { return nil }
        return SpinListen(index: c.index, startedAt: start, listened: c.position, movedOn: movedOn)
    }

    /// Listens that count and haven't been sent yet, the one in progress included (after `advance(to:)`).
    public func due(at now: Date) -> [SpinListen] {
        (listens + [currentListen(at: now)].compactMap { $0 }).filter {
            !scrobbled.contains($0.key) && album.tracks.indices.contains($0.index)
                && Self.counts(listened: $0.listened, duration: album.tracks[$0.index].duration, movedOn: $0.movedOn)
        }
    }

    /// Tracks heard so far that count (sent or about to be).
    public func counted(at now: Date) -> Set<Int> {
        let all = listens + [currentListen(at: now)].compactMap { $0 }
        return Set(all.filter {
            scrobbled.contains($0.key) || (album.tracks.indices.contains($0.index)
                && Self.counts(listened: $0.listened, duration: album.tracks[$0.index].duration, movedOn: $0.movedOn))
        }.map(\.index))
    }

    public var isFinished: Bool { if case .finished = phase { true } else { false } }

    /// Waiting, paused or finished for longer than `staleAfter` (`finished` for an hour): nothing more to follow.
    public func isStale(at now: Date) -> Bool {
        switch phase {
        case .playing: false
        case .paused(_, _, _, let at): now.timeIntervalSince(at) > Self.staleAfter
        case .waiting(_, let since): now.timeIntervalSince(since) > Self.staleAfter
        case .finished(let at): now.timeIntervalSince(at) > 3600
        }
    }

    // MARK: What you do

    public mutating func pause(at now: Date) {
        advance(to: now)
        guard case .playing(let i, _, _, let start) = phase, let c = current(at: now) else { return }
        phase = .paused(index: i, position: c.position, trackStartedAt: start, at: now)
    }

    /// Resumes a pause, or plays the side a wait was for (the record was flipped).
    public mutating func resume(at now: Date) {
        advance(to: now)
        switch phase {
        case .paused(let i, let position, let start, _):
            phase = .playing(index: i, position: position, since: now, trackStartedAt: start ?? now.addingTimeInterval(-position))
        case .waiting(let i, _):
            phase = .playing(index: i, position: 0, since: now, trackStartedAt: now)
        default:
            break
        }
    }

    /// The record moved on to the next track: the one playing counts once it played 30 seconds. At the end of a side
    /// it waits for the flip; after the last track the spin is finished.
    public mutating func next(at now: Date) {
        advance(to: now)
        guard let c = current(at: now) else { return }
        go(to: c.index + 1, from: c.index, at: now, movedOn: true)
    }

    /// Back to the start of the track playing, or, within its first 5 seconds, to the one before: the record is behind.
    /// A track already sent to Last.fm keeps its listen, so it isn't sent twice.
    public mutating func previous(at now: Date) {
        advance(to: now)
        let playing: Bool
        let target: Int
        switch phase {
        case .playing(let i, _, _, _), .paused(let i, _, _, _):
            playing = if case .playing = phase { true } else { false }
            let c = current(at: now)!
            target = c.position > 5 ? i : max(0, i - 1)
            if target == i, let start = c.startedAt, scrobbled.contains(SpinListen(index: i, startedAt: start, listened: 0).key) {
                phase = playing ? .playing(index: i, position: 0, since: now, trackStartedAt: start)
                    : .paused(index: i, position: 0, trackStartedAt: start, at: now)
                return
            }
        case .waiting(let i, _):
            playing = true
            target = max(0, i - 1)
        case .finished:
            return
        }
        // The track before: its last listen, unless it was sent already, is heard again from the start.
        if let last = listens.lastIndex(where: { $0.index == target }) {
            let listen = listens[last]
            if scrobbled.contains(listen.key) {
                phase = playing ? .playing(index: target, position: 0, since: now, trackStartedAt: listen.startedAt)
                    : .paused(index: target, position: 0, trackStartedAt: listen.startedAt, at: now)
                return
            }
            listens.remove(at: last)
        }
        phase = playing ? .playing(index: target, position: 0, since: now, trackStartedAt: now)
            : .paused(index: target, position: 0, trackStartedAt: nil, at: now)
    }

    /// Plays track `index` from its start now: the record is there. Moving on to a later track counts the one playing
    /// like Next.
    public mutating func jump(to index: Int, at now: Date) {
        advance(to: now)
        guard album.tracks.indices.contains(index) else { return }
        let from = current(at: now)?.index
        if let from { commitCurrent(at: now, movedOn: index > from) }
        phase = .playing(index: index, position: 0, since: now, trackStartedAt: now)
    }

    /// Lifts the needle: the track playing counts if it met the rule, and the spin is finished.
    public mutating func stop(at now: Date) {
        advance(to: now)
        commitCurrent(at: now, movedOn: false)
        if !isFinished { phase = .finished(at: now) }
    }

    private mutating func commitCurrent(at now: Date, movedOn: Bool) {
        if let listen = currentListen(at: now, movedOn: movedOn) { listens.append(listen) }
    }

    private mutating func go(to next: Int, from i: Int, at now: Date, movedOn: Bool) {
        let wasPlaying = if case .playing = phase { true } else { false }
        commitCurrent(at: now, movedOn: movedOn)
        guard album.tracks.indices.contains(next) else {
            phase = .finished(at: now)
            return
        }
        if album.tracks[next].side != album.tracks[i].side {
            phase = .waiting(index: next, since: now)
        } else if wasPlaying {
            phase = .playing(index: next, position: 0, since: now, trackStartedAt: now)
        } else {
            phase = .paused(index: next, position: 0, trackStartedAt: nil, at: now)
        }
    }

    /// A spin read back from disk: nil when it doesn't fit its own track list.
    public func validated() -> Spin? {
        let n = album.tracks.count
        guard n > 0, album.tracks.enumerated().allSatisfy({ $0.offset == $0.element.index && album.sides.indices.contains($0.element.side) }),
              listens.allSatisfy({ (0..<n).contains($0.index) && $0.listened.isFinite }) else { return nil }
        switch phase {
        case .playing(let i, let p, _, _), .paused(let i, let p, _, _):
            return (0..<n).contains(i) && p.isFinite && p >= 0 ? self : nil
        case .waiting(let i, _):
            return (0..<n).contains(i) ? self : nil
        case .finished:
            return self
        }
    }
}
