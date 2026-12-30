import Foundation

// Songs of a CD or record you have no file of, played from Apple Music in the app's own player and queue. In the queue
// each is a `Track` with a negative ID and no path (`Track.isStreamed`), which is never saved in the library; what it is
// on Apple Music is looked up when its turn comes.

public extension Track {
    /// Played from Apple Music: there's no file, no row in the library, and so no likes, plays or playlists.
    var isStreamed: Bool { id < 0 }
}

/// A song to find on Apple Music, and the track that stands for it in the queue.
public struct AppleStream: Hashable, Sendable {
    public let track: Track
    /// The album it's on, and that album's track list, to line up with Apple's.
    public let album: AppleMusicAlbumQuery
    public let songs: [ApplePreviewMatcher.Song]
    /// The song's place in `songs`.
    public let index: Int

    /// How long Apple's samples are.
    public static let sampleLength: Double = 30

    /// The songs of a copy's track list that aren't in the library, by row ID. `filed` has the singers the track list
    /// doesn't name. The same row always gets the same track ID, so the page can tell which one is playing.
    public static func streams(item: CollectionItem, rows: [AlbumTracklist.Row], filed: [String: CollectionSong] = [:],
                               album: AppleMusicAlbumQuery) -> [String: AppleStream] {
        streams(key: item.id, title: item.album, artist: item.artist, year: item.year, rows: rows, filed: filed, album: album)
    }

    public static func streams(key: String, title: String, artist: String, year: Int?, rows: [AlbumTracklist.Row],
                               filed: [String: CollectionSong] = [:], album: AppleMusicAlbumQuery) -> [String: AppleStream] {
        let songs = rows.map { row in
            switch row {
            case .owned(let t, let e): ApplePreviewMatcher.Song(disc: row.disc, number: e?.number ?? t.trackNo ?? 0, title: e?.title ?? t.title)
            case .missing(let e): ApplePreviewMatcher.Song(disc: e.disc, number: e.number, title: e.title)
            }
        }
        var album = album
        // The library may hold only some of the songs: the track list's count is the album's.
        album.trackCount = rows.isEmpty ? nil : rows.count
        var out: [String: AppleStream] = [:]
        for (i, row) in rows.enumerated() {
            guard case .missing(let entry) = row, !entry.title.isEmpty else { continue }
            var m = TrackMetadata()
            m.title = entry.title
            m.artist = CollectionSong.otherArtist(of: entry, filed: filed[row.id], albumArtist: artist) ?? artist
            m.album = title
            m.albumArtist = artist
            m.year = year
            m.trackNo = entry.number
            m.discNo = entry.disc
            let track = Track(id: trackID("\(key)|\(row.id)"), path: "", metadata: m, duration: entry.duration ?? 0, format: "", sha256: "")
            out[row.id] = AppleStream(track: track, album: album, songs: songs, index: i)
        }
        return out
    }

    /// Always negative: the library's IDs are positive.
    static func trackID(_ key: String) -> Int64 {
        let hash = UInt64(CollectionItem.fnv1a64Hex(key), radix: 16) ?? 1
        return -Int64(max(1, hash & UInt64(Int64.max)))
    }
}

/// Finds streamed songs on Apple Music, each album and song once until the app quits (a failed request is tried again).
public actor AppleStreamFinder {
    private let client: ApplePreviewClient
    private var albums: [AppleMusicAlbumQuery: AppleAlbum?] = [:]
    private var songs: [Int64: ApplePreviewTrack?] = [:]

    public init(client: ApplePreviewClient) { self.client = client }

    /// The song on Apple Music, with its sample; nil when Apple doesn't have it. On the album first, so it's the same
    /// recording, else by its own title and artist. A compilation's songs are searched for one by one: few
    /// compilations are on Apple Music, and their titles are too alike to trust.
    public func song(for stream: AppleStream) async throws -> ApplePreviewTrack? {
        if let known = songs[stream.track.id] { return known }
        var found: ApplePreviewTrack?
        if CatalogText.key(stream.album.artist) != "various artists", let album = try await album(stream.album) {
            found = ApplePreviewMatcher.lineUp(stream.songs, with: album)[stream.index]
        }
        if found == nil {
            let artist = CatalogText.key(stream.track.artist) == "various artists" ? "" : stream.track.artist
            // A title alone could be anyone's.
            if !artist.isEmpty {
                let candidates = try await client.searchSongs(term: "\(artist) \(stream.track.title)")
                found = ApplePreviewMatcher.bestSong(candidates, title: stream.track.title, artist: artist)
            }
        }
        songs[stream.track.id] = .some(found)
        return found
    }

    private func album(_ query: AppleMusicAlbumQuery) async throws -> AppleAlbum? {
        if let known = albums[query] { return known }
        var found: AppleAlbum?
        if let id = query.linkedPage.flatMap(ApplePreviewParser.albumId) { found = try await client.album(id: id) }
        if found?.tracks.isEmpty ?? true {
            found = try await ApplePreviewFinder(client: client).album(title: query.title, artist: query.artist, barcodes: query.barcodes,
                                                                      trackCount: query.trackCount, year: query.year)
        }
        albums[query] = .some(found)
        return found
    }
}
