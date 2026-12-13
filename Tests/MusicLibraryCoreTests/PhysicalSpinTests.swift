import Foundation
import Testing
@testable import MusicLibraryCore

@Suite struct PhysicalSpinTests {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func at(_ seconds: Double) -> Date { t0.addingTimeInterval(seconds) }

    /// A two-sided record: A1 200 s, A2 100 s, B1 300 s, B2 20 s.
    private func record() -> SpinAlbum {
        var item = CollectionItem(id: "lp", medium: .vinyl, album: "Blue", artist: "Joni Mitchell")
        item.stickerNumber = 12
        let rows: [AlbumTracklist.Row] = [
            .missing(TracklistEntry(disc: 1, number: 1, title: "All I Want", duration: 200, recordingId: "rec-1", position: "A1")),
            .missing(TracklistEntry(disc: 1, number: 2, title: "My Old Man", duration: 100, position: "A2")),
            .missing(TracklistEntry(disc: 1, number: 3, title: "Carey", artist: "Joni & Friends", duration: 300, position: "B1")),
            .missing(TracklistEntry(disc: 1, number: 4, title: "Interlude", duration: 20, position: "B2")),
        ]
        return SpinAlbum.make(item: item, rows: rows)!
    }

    @Test func recordSidesComeFromPositions() {
        let album = record()
        #expect(album.sides == ["Side A", "Side B"])
        #expect(album.tracks.map(\.side) == [0, 0, 1, 1])
        #expect(album.tracks.map(\.label) == ["A1", "A2", "B1", "B2"])
        #expect(album.label == "Vinyl #12" && album.isVinyl)
        // A track's own artist, with the album artist beside it.
        let s = album.scrobble(2, startedAt: t0)
        #expect(s.artist == "Joni & Friends" && s.albumArtist == "Joni Mitchell" && s.album == "Blue" && s.duration == 300)
        #expect(album.scrobble(0, startedAt: t0).albumArtist == "" && album.scrobble(0, startedAt: t0).mbid == "rec-1")
    }

    @Test func discsAndOwnedSongs() {
        let item = CollectionItem(id: "cd", medium: .cd, album: "Set", artist: "Band")
        var meta = TrackMetadata(title: "Tagged Title")
        meta.artist = "Band"
        meta.trackNo = 1
        meta.discNo = 1
        let song = Track(id: 7, path: "Music/x.flac", metadata: meta, duration: 181, format: "flac", sha256: "s")
        let rows = AlbumTracklist.merge(library: [song], tracklist: [
            TracklistEntry(disc: 1, number: 1, title: "Release Title", duration: 180),
            TracklistEntry(disc: 2, number: 1, title: "Second Disc"),
        ])
        let album = SpinAlbum.make(item: item, rows: rows)!
        #expect(album.sides == ["Disc 1", "Disc 2"])
        // The library's song wins: its title and its exact length.
        #expect(album.tracks[0].title == "Tagged Title" && album.tracks[0].duration == 181)
        #expect(album.tracks[1].artist == "Band" && album.tracks[1].duration == nil && album.tracks[1].position == nil)
        // One CD is one unnamed side; a record without positions too.
        let single = SpinAlbum.make(item: item, rows: [.missing(TracklistEntry(disc: 1, number: 1, title: "Only"))])!
        #expect(single.sides == [""])
        let lp = CollectionItem(id: "lp", medium: .vinyl, album: "X", artist: "Y")
        #expect(SpinAlbum.make(item: lp, rows: [.missing(TracklistEntry(disc: 1, number: 1, title: "Only"))])!.sides == [""])
        // Downloads aren't spun; nor is a copy without tracks.
        #expect(SpinAlbum.make(item: CollectionItem(medium: .download, album: "X", artist: "Y"), rows: rows) == nil)
        #expect(SpinAlbum.make(item: item, rows: []) == nil)
    }

    @Test func theClockPlaysASideThenWaitsForTheFlip() {
        var spin = Spin(album: record(), now: t0)
        // Halfway through A1 it counts (and is sent once).
        #expect(spin.advanced(to: at(99)).due(at: at(99)).isEmpty)
        spin.advance(to: at(100))
        #expect(spin.due(at: at(100)).map(\.index) == [0])
        spin.scrobbled.formUnion(spin.due(at: at(100)).map(\.key))
        // At 250 s A2 plays from 200 s.
        spin.advance(to: at(250))
        #expect(spin.current(at: at(250))?.index == 1 && spin.current(at: at(250))?.position == 50)
        #expect(spin.due(at: at(250)).map(\.index) == [1])
        // Side A ends at 300 s and the spin waits, however long it's left.
        spin.advance(to: at(2000))
        #expect(spin.phase == .waiting(index: 2, since: at(300)))
        #expect(spin.due(at: at(2000)).map(\.startedAt) == [at(200)])
        // The flip: Side B from now.
        spin.resume(at: at(2100))
        #expect(spin.current(at: at(2100))?.index == 2)
        spin.advance(to: at(2100 + 320))
        #expect(spin.isFinished)
        // B2 is 20 s: Last.fm ignores tracks of 30 s or less.
        #expect(Set(spin.due(at: at(3000)).map(\.index)) == [1, 2])
        #expect(spin.counted(at: at(3000)) == [0, 1, 2])
    }

    @Test func pausesAndAnAppThatWasAway() {
        var spin = Spin(album: record(), now: t0)
        spin.pause(at: at(60))
        // Paused for an hour: still at 60 s.
        spin.advance(to: at(3660))
        #expect(spin.current(at: at(3660))?.position == 60)
        spin.resume(at: at(3660))
        // The listen keeps its start: 40 more seconds make it count.
        #expect(spin.due(at: at(3699)).isEmpty)
        #expect(spin.due(at: at(3700)).first?.startedAt == t0)
        // Suspended for a day: Side A was heard and the spin waits; it's stale only after six hours of waiting.
        let later = spin.advanced(to: at(86_400))
        #expect(later.phase == .waiting(index: 2, since: at(3660 + 140 + 100)))
        #expect(later.isStale(at: at(86_400)))
        #expect(!spin.advanced(to: at(3900)).isStale(at: at(3900)))
    }

    @Test func nextAndPreviousCorrectTheClock() {
        var spin = Spin(album: record(), now: t0)
        // The record is ahead: Next after 40 s counts A1 (it played over 30 s).
        spin.next(at: at(40))
        #expect(spin.listens == [SpinListen(index: 0, startedAt: t0, listened: 40, movedOn: true)])
        #expect(spin.current(at: at(40))?.index == 1)
        // Next on the last track of a side waits for the flip.
        spin.next(at: at(45))
        #expect(spin.phase == .waiting(index: 2, since: at(45)))
        #expect(spin.due(at: at(45)).map(\.index) == [0])
        // Previous from the wait goes back to A2, heard again from the start (its 5 s listen didn't count, so it goes).
        spin.previous(at: at(50))
        #expect(spin.current(at: at(50))?.index == 1 && spin.listens.count == 1)
        // A track already sent keeps its listen when it's restarted: not sent twice.
        var sent = Spin(album: record(), now: t0)
        sent.advance(to: at(120))
        sent.scrobbled.formUnion(sent.due(at: at(120)).map(\.key))
        sent.previous(at: at(120))
        #expect(sent.current(at: at(120))?.position == 0 && sent.due(at: at(300)).isEmpty)
        // Under 5 s in, Previous is the track before.
        var early = Spin(album: record(), now: t0)
        early.jump(to: 1, at: at(10))
        early.previous(at: at(12))
        #expect(early.current(at: at(12))?.index == 0)
    }

    @Test func stopAndJump() {
        var spin = Spin(album: record(), startingAt: 2, now: t0)
        // Starting on Side B; jumping back doesn't count the track playing.
        spin.jump(to: 0, at: at(100))
        #expect(spin.listens.last?.movedOn == false && spin.due(at: at(100)).isEmpty)
        // Stop: a track that met the rule counts, then it's finished.
        spin.stop(at: at(250))
        #expect(spin.isFinished && spin.due(at: at(250)).map(\.index) == [0])
        // A spin that doesn't fit its tracks is dropped when read back.
        var bad = spin
        bad.phase = .playing(index: 9, position: 0, since: t0, trackStartedAt: t0)
        #expect(bad.validated() == nil && spin.validated() != nil)
    }

    @Test func unknownLengthsWaitForNext() {
        let item = CollectionItem(id: "cd", medium: .cd, album: "A", artist: "B")
        let album = SpinAlbum.make(item: item, rows: [
            .missing(TracklistEntry(disc: 1, number: 1, title: "One")),
            .missing(TracklistEntry(disc: 1, number: 2, title: "Two", duration: 100)),
        ])!
        var spin = Spin(album: album, now: t0)
        spin.advance(to: at(10_000))
        #expect(spin.current(at: at(10_000))?.index == 0)
        #expect(spin.due(at: at(239)).isEmpty && spin.due(at: at(240)).count == 1)
        // The estimate for it is the copy's known lengths.
        #expect(album.estimatedDuration(0) == 100)
    }

    @Test func alreadyListenedIsTimedBackwards() {
        let album = record()
        let end = at(10_000)
        let scrobbles = album.backdated([0, 1, 3], endingAt: end, now: end)
        // B2 (20 s) takes its time but isn't sent.
        #expect(scrobbles.map(\.track) == ["All I Want", "My Old Man"])
        #expect(scrobbles.map(\.timestamp) == [Int(end.timeIntervalSince1970) - 320, Int(end.timeIntervalSince1970) - 120])
        #expect(album.length(of: [0, 1, 3]) == 320)
        // Older than two weeks: Last.fm refuses them.
        #expect(album.backdated([0], endingAt: end, now: end.addingTimeInterval(15 * 86_400)).isEmpty)
    }

    @Test func spinsRoundTrip() throws {
        var spin = Spin(album: record(), now: t0)
        spin.next(at: at(50))
        spin.scrobbled = ["0@1800000000"]
        let data = try JSONEncoder().encode(spin)
        #expect(try JSONDecoder().decode(Spin.self, from: data) == spin)
    }
}

/// `SpinController` with a saved spin, against a fake Last.fm.
@MainActor @Suite struct SpinControllerTests {
    final class FakeScrobbler: SpinScrobbling {
        var takesListens = true
        var added: [Scrobble] = []
        var nowPlaying: [Scrobble] = []
        func add(_ scrobbles: [Scrobble]) -> Int { added += scrobbles; return scrobbles.count }
        func sendNowPlaying(_ s: Scrobble) { nowPlaying.append(s) }
    }

    /// A1 200 s, A2 100 s.
    private func record() -> SpinAlbum {
        let item = CollectionItem(id: "lp", medium: .vinyl, album: "Blue", artist: "Joni Mitchell")
        return SpinAlbum.make(item: item, rows: [
            .missing(TracklistEntry(disc: 1, number: 1, title: "All I Want", duration: 200, position: "A1")),
            .missing(TracklistEntry(disc: 1, number: 2, title: "My Old Man", duration: 100, position: "A2")),
        ])!
    }

    private func saved(_ spin: Spin) throws -> URL {
        let url = try TestSupport.tempDir().appendingPathComponent("MusicLibrary/spin.json")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(spin).write(to: url)
        return url
    }

    @Test func aStaleSpinSavedAtLaunchIsClosedOnce() throws {
        let start = Date().addingTimeInterval(-2 * Spin.staleAfter)
        var spin = Spin(album: record(), now: start)
        spin.pause(at: start.addingTimeInterval(150))   // three quarters of A1: it counts
        let url = try saved(spin)
        let fake = FakeScrobbler()
        let controller = SpinController(scrobbler: fake, url: url)
        #expect(controller.spin == nil)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(fake.added.map(\.track) == ["All I Want"])
    }

    /// 1.41–1.43.0 crashed here (at launch on the Mac, also on becoming active on the iPhone): refresh closed the stale
    /// spin, close stopped it again, which keeps a finished spin's time, so it was still stale, and so on until the stack
    /// ran out.
    @Test func aFinishedSpinLeftOverAnHourIsForgotten() throws {
        let start = Date().addingTimeInterval(-3 * 3600)
        var spin = Spin(album: record(), now: start)
        spin.stop(at: start.addingTimeInterval(50))   // too little of A1 to count
        let url = try saved(spin)
        let fake = FakeScrobbler()
        let controller = SpinController(scrobbler: fake, url: url)
        #expect(controller.spin == nil && fake.added.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func closingSendsWhatCountsOnce() throws {
        let url = try TestSupport.tempDir().appendingPathComponent("spin.json")
        let fake = FakeScrobbler()
        let controller = SpinController(scrobbler: fake, url: url)
        let start = Date().addingTimeInterval(-240)   // A1 done, 40 s into A2 (not enough to count)
        controller.start(record(), now: start)
        #expect(fake.nowPlaying.map(\.track) == ["All I Want"])
        controller.close(now: start.addingTimeInterval(240))
        #expect(fake.added.map(\.track) == ["All I Want"])
        #expect(controller.spin == nil && !controller.isActive)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}
