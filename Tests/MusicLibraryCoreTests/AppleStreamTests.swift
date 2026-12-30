import Foundation
import Testing
@testable import MusicLibraryCore

/// Songs of a copy you have no file of, played from Apple Music (`AppleStream`).
@Suite struct AppleStreamTests {
    private final class Requests: @unchecked Sendable {
        private let lock = NSLock()
        private var urls: [URL] = []
        func add(_ url: URL) { lock.withLock { urls.append(url) } }
        var all: [URL] { lock.withLock { urls } }
        func count(entity: String) -> Int { all.filter { $0.absoluteString.contains("entity=\(entity)") }.count }
    }

    private static func song(_ id: Int, _ title: String, _ artist: String, number: Int = 1) -> [String: Any] {
        ["wrapperType": "track", "kind": "song", "trackId": id, "trackName": title, "artistName": artist, "trackNumber": number, "discNumber": 1,
         "collectionId": 9, "collectionName": "Album", "previewUrl": "https://audio-ssl.itunes.apple.com/\(id).m4a", "trackTimeMillis": 180_000]
    }

    private static func collection(_ title: String, _ artist: String, count: Int) -> [String: Any] {
        ["wrapperType": "collection", "collectionType": "Album", "collectionId": 9, "collectionName": title, "artistName": artist, "trackCount": count]
    }

    private static func finder(_ requests: Requests, _ answer: @escaping @Sendable (URL) throws -> Data) -> AppleStreamFinder {
        AppleStreamFinder(client: ApplePreviewClient(minInterval: 0) { url in requests.add(url); return try answer(url) })
    }

    private static func json(_ results: [[String: Any]]) -> Data {
        try! JSONSerialization.data(withJSONObject: ["resultCount": results.count, "results": results])
    }

    private func streams(artist: String, _ songs: [(String, String)]) -> [AppleStream] {
        let rows = songs.enumerated().map { AlbumTracklist.Row.missing(TracklistEntry(disc: 1, number: $0.offset + 1, title: $0.element.0, artist: $0.element.1)) }
        let made = AppleStream.streams(key: "item", title: "Album", artist: artist, year: 1969, rows: rows, album: AppleMusicAlbumQuery(title: "Album", artist: artist))
        return rows.compactMap { made[$0.id] }
    }

    @Test func tracksAreNeverMistakenForTheLibrarys() throws {
        let owned = Track(id: 7, path: "Music/a.flac", metadata: TrackMetadata(), duration: 100, format: "flac", sha256: "x")
        let rows: [AlbumTracklist.Row] = [.owned(owned, nil), .missing(TracklistEntry(disc: 1, number: 2, title: "Sugar Sugar", artist: "THE ARCHIES"))]
        let made = AppleStream.streams(key: "item", title: "Hits", artist: "Various Artists", year: 1969, rows: rows,
                                       album: AppleMusicAlbumQuery(title: "Hits", artist: "Various Artists", trackCount: 1))
        // Only the song without a file.
        #expect(made.count == 1)
        let stream = try #require(made[rows[1].id])
        #expect(stream.track.isStreamed && stream.track.id < 0 && !owned.isStreamed)
        #expect(stream.track.artist == "THE ARCHIES" && stream.track.albumArtist == "Various Artists" && stream.track.album == "Hits")
        #expect(stream.album.trackCount == 2 && stream.index == 1)
        // The same row is the same track (the page knows which song plays); another copy's isn't.
        let again = AppleStream.streams(key: "item", title: "Hits", artist: "Various Artists", year: 1969, rows: rows, album: stream.album)
        let other = AppleStream.streams(key: "item2", title: "Hits", artist: "Various Artists", year: 1969, rows: rows, album: stream.album)
        #expect(again[rows[1].id]?.track.id == stream.track.id && other[rows[1].id]?.track.id != stream.track.id)
    }

    @Test func aSavedQueueLeavesThemOut() throws {
        let stream = try #require(streams(artist: "The Archies", [("Sugar Sugar", "")]).first).track
        let owned = Track(id: 7, path: "Music/a.flac", metadata: TrackMetadata(), duration: 100, format: "flac", sha256: "x")
        var queue = PlayQueue()
        queue.replace(with: [stream, owned], startAt: 0)
        let saved = try #require(queue.snapshot(position: 12))
        var restored = PlayQueue()
        #expect(restored.restore(saved) { $0 == 7 ? owned : nil } == 0)
        #expect(restored.entries.map(\.track.id) == [7])
    }

    @Test func compilationsAreFoundSongBySong() async throws {
        let requests = Requests()
        let finder = Self.finder(requests) { url in
            url.absoluteString.contains("Archies") || url.absoluteString.contains("ARCHIES")
                ? Self.json([Self.song(1, "Sugar, Sugar", "Karaoke Stars"), Self.song(2, "Sugar, Sugar", "The Archies")]) : Self.json([])
        }
        let songs = streams(artist: "Various Artists", [("Sugar Sugar", "THE ARCHIES"), ("Unknown Song", "NOBODY"), ("No Singer", "")])
        #expect(try await finder.song(for: songs[0])?.id == 2)
        #expect(try await finder.song(for: songs[0])?.id == 2)
        #expect(try await finder.song(for: songs[1]) == nil)
        // No singer to go by: a title alone could be anyone's, so it isn't asked for.
        #expect(try await finder.song(for: songs[2]) == nil)
        #expect(requests.all.count == 2 && requests.count(entity: "album") == 0)
    }

    @Test func anAlbumIsAskedForOnce() async throws {
        let requests = Requests()
        let finder = Self.finder(requests) { url in
            if url.path.contains("lookup") {
                return Self.json([Self.collection("Album", "The Band", count: 2), Self.song(1, "One", "The Band"), Self.song(2, "Two (Remastered)", "The Band", number: 2)])
            }
            return url.absoluteString.contains("entity=album") ? Self.json([Self.collection("Album", "The Band", count: 2)]) : Self.json([])
        }
        let songs = streams(artist: "The Band", [("One", ""), ("Two", "")])
        #expect(try await finder.song(for: songs[0])?.id == 1)
        #expect(try await finder.song(for: songs[1])?.id == 2)
        #expect(requests.all.count == 2)
    }

    @Test func aFailedRequestIsTriedAgain() async throws {
        let requests = Requests()
        let finder = Self.finder(requests) { _ in
            if requests.all.count == 1 { throw URLError(.notConnectedToInternet) }
            return Self.json([Self.song(2, "Sugar, Sugar", "The Archies")])
        }
        let song = streams(artist: "Various Artists", [("Sugar Sugar", "THE ARCHIES")])[0]
        await #expect(throws: URLError.self) { try await finder.song(for: song) }
        #expect(try await finder.song(for: song)?.id == 2)
    }

    /// Opt-in: a real compilation's songs on Apple's search.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["MUSICLIB_LIVE_TESTS"] == "1"))
    func liveCompilation() async throws {
        let finder = AppleStreamFinder(client: ApplePreviewClient())
        for song in streams(artist: "Various Artists", [("Sugar Sugar", "THE ARCHIES"), ("He's So Fine", "THE CHIFFONS"), ("Calendar Girl", "NEIL SEDAKA"),
                                                        ("Don't Sleep In The Subway", "PETULA CLARK"), ("Yummy, Yummy, Yummy", "OHIO EXPRESS")]) {
            let found = try await finder.song(for: song)
            print("live:", song.track.title, "->", found.map { "\($0.title) | \($0.artist)" } ?? "not found")
            #expect(found?.previewURL != nil)
        }
    }
}
