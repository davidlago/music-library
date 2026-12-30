import Foundation

/// Finds covers on Discogs for CDs and records that have none. Discogs lists far more records than MusicBrainz, but its
/// search is loose, so a release's cover is only taken when its artist, title and track list fit the copy's. Only the
/// cover comes from it: the copy isn't linked to that release, which may be another pressing with the same cover.
public struct DiscogsCoverFinder: Sendable {
    public struct Sources: Sendable {
        public var search: @Sendable (CollectionReleaseQuery) async throws -> [CollectionEdition]
        public var release: @Sendable (Int) async throws -> DiscogsRelease
        public var image: @Sendable (URL) async throws -> Data?

        public init(search: @escaping @Sendable (CollectionReleaseQuery) async throws -> [CollectionEdition],
                    release: @escaping @Sendable (Int) async throws -> DiscogsRelease,
                    image: @escaping @Sendable (URL) async throws -> Data?) {
            self.search = search; self.release = release; self.image = image
        }

        public init(_ discogs: DiscogsClient) {
            self.init(search: { try await discogs.searchEditions($0) }, release: { try await discogs.release(id: $0) },
                      image: { try await discogs.image($0) })
        }
    }

    public struct Found: Sendable {
        public var jpeg: Data
        public var release: DiscogsRelease
    }

    /// Releases looked at per copy, at most: each is a request, and Discogs takes 60 a minute.
    static let maxReleases = 4

    let sources: Sources
    /// Waits before asking again when Discogs is busy or can't be reached.
    let retries: [TimeInterval]

    public init(sources: Sources, retries: [TimeInterval] = [5, 20, 60, 60]) {
        self.sources = sources; self.retries = retries
    }

    /// The copy's cover, or nil when Discogs has none that surely is its. `songs` are its songs' titles; `pricedFrom` is the
    /// release its value came from (found by name, so it has to fit like any other), which saves the searches. Throws when
    /// Discogs can't be asked (no account, unreachable), so the copy isn't taken for one without a cover there.
    public func cover(for item: CollectionItem, songs: [String], pricedFrom: Int? = nil) async throws -> Found? {
        if let id = item.discogsReleaseID {
            if let release = try await asking({ try await sources.release(id) }), let found = try await image(of: release) { return found }
        }
        var seen = Set<Int>([item.discogsReleaseID].compactMap { $0 })
        if let id = pricedFrom, seen.insert(id).inserted, let release = try await asking({ try await sources.release(id) }),
           Self.fits(release, item, songs: songs), let found = try await image(of: release) { return found }
        var looked = 0
        for query in Self.queries(for: item) {
            let editions = try await asking { try await sources.search(query) } ?? []
            for id in Self.candidates(editions, for: item, byCode: query.barcode != nil || query.text == item.catalogNumber) where seen.insert(id).inserted {
                guard looked < Self.maxReleases else { return nil }
                looked += 1
                guard let release = try await asking({ try await sources.release(id) }), Self.fits(release, item, songs: songs),
                      let found = try await image(of: release) else { continue }
                return found
            }
        }
        return nil
    }

    private func image(of release: DiscogsRelease) async throws -> Found? {
        for url in release.images.prefix(2) where Self.isPicture(url) {
            if let data = try await asking({ try await sources.image(url) }) ?? nil, ImageBytes.isJPEG(data) { return Found(jpeg: data, release: release) }
        }
        return nil
    }

    /// Asks again after a pause while Discogs is busy; nil for what it doesn't have.
    private func asking<T: Sendable>(_ body: @Sendable () async throws -> T) async throws -> T? {
        for wait in retries + [nil] {
            try Task.checkCancellation()
            do {
                return try await body()
            } catch let error as DiscogsError {
                switch error {
                case .accountNeeded, .unauthorized: throw error
                case .http(let code) where (400..<500).contains(code): return nil
                case .badResponse: return nil
                case .busy, .http: guard wait != nil else { throw error }
                }
            } catch {
                try Task.checkCancellation()
                guard wait != nil else { throw error }
            }
            if let wait { try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
        }
        return nil
    }

    // MARK: What to ask, and which answers are the copy

    /// The barcode, artist and title, the catalog number, then the title alone (the artist may be credited otherwise), and
    /// last on the other medium, which mostly has the same cover.
    static func queries(for item: CollectionItem) -> [CollectionReleaseQuery] {
        let title = plain(CollectionImporter.splitDisc(item.album).title)
        guard !title.isEmpty else { return [] }
        let isVarious = MusicCollectorNames.isVarious(item.artist)
        let whole = isVarious ? title : plain(item.artist) + " " + title
        var out: [CollectionReleaseQuery] = []
        func add(_ text: String?, _ medium: CollectionMedium) {
            guard let text, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            let query = CollectionReleaseQuery(text: text, medium: medium)
            if !out.contains(query) { out.append(query) }
        }
        add(item.barcode, item.medium)
        add(whole, item.medium)
        add(item.catalogNumber, item.medium)
        add(title, item.medium)
        add(whole, item.medium == .cd ? .vinyl : .cd)
        return out
    }

    /// What to type in Discogs' search for a cover picked by hand: artist and album, then the album alone (compilations are
    /// credited to "Various" there).
    public static func searchTexts(album: String, artist: String) -> [String] {
        let title = plain(album), name = MusicCollectorNames.isVarious(artist) ? "" : plain(artist)
        let whole = [name, title].filter { !$0.isEmpty }.joined(separator: " ")
        return whole.isEmpty ? [] : title.isEmpty || whole == title ? [whole] : [whole, title]
    }

    /// Without what's in brackets and the marks Discogs' search trips on.
    private static func plain(_ s: String) -> String {
        let bare = s.replacingOccurrences(of: #"[\(\[][^\)\]]*[\)\]]"#, with: " ", options: .regularExpression)
        let words = CollectionReleaseQuery.words(bare)
        return (words.isEmpty ? CollectionReleaseQuery.words(s) : words).prefix(12).joined(separator: " ")
    }

    /// The releases worth a look, likeliest first. Those Discogs has no picture of are left out.
    static func candidates(_ editions: [CollectionEdition], for item: CollectionItem, byCode: Bool) -> [Int] {
        editions.enumerated().compactMap { i, e -> (id: Int, points: Double, index: Int)? in
            guard let id = e.discogsReleaseID, let thumbnail = e.thumbnail, isPicture(thumbnail) else { return nil }
            let artist = ImportScore.isSameArtist(item.artist, e.artist), title = ImportScore.title(item.album, e.title, by: item.artist)
            guard byCode || title >= 0.5 || (artist && title > 0) else { return nil }
            var points = title * 20 + (artist ? 10 : 0) + (e.medium == item.medium ? 5 : 0)
            if let mine = item.year, let year = e.year { points += mine == year ? 5 : abs(mine - year) <= 1 ? 2 : 0 }
            if let label = item.recordLabel, !e.recordLabel.isEmpty, ImportScore.isSameLabel(label, e.recordLabel) { points += 4 }
            return (id, points, i)
        }
        .sorted { ($0.points, $1.index) > ($1.points, $0.index) }.map(\.id)
    }

    /// Discogs sends a blank picture for releases without one.
    public static func isPicture(_ url: URL) -> Bool {
        let name = url.lastPathComponent.lowercased()
        return DiscogsLink.isImageURL(url) && !name.hasPrefix("spacer") && !name.hasPrefix("default-")
    }

    /// Whether a release is the copy's album: the songs decide, and how many must be the same depends on how well the title
    /// and artist agree. "Greatest Hits" by the same artist is many albums, and so is "Love Songs" by various ones.
    static func fits(_ release: DiscogsRelease, _ item: CollectionItem, songs: [String]) -> Bool {
        let title = ImportScore.title(item.album, release.title, by: item.artist)
        let artist = ImportScore.isSameArtist(item.artist, release.artist)
        let mine = titles(songs), theirs = titles(release.tracks.map(\.title))
        guard mine.count >= 3, theirs.count >= 3 else {
            return artist && !MusicCollectorNames.isVarious(item.artist) && title >= 0.9 && ImportScore.distinctWords(item.album) >= 2
        }
        let shared = Double(mine.filter { m in theirs.contains { $0 == m || CollectionSong.isClose($0, m) } }.count)
        let ofBoth = shared / Double(max(mine.count, theirs.count)), ofMine = shared / Double(mine.count)
        switch (artist, title) {
        // Editions differ by a song or two, and one disc of a set has only some of its songs.
        case (true, 0.75...): return ofBoth >= 0.5 || (ofMine >= 0.8 && mine.count >= 5)
        case (true, 0.5...): return ofBoth >= 0.6
        // "White Album" is "The Beatles".
        case (true, _): return ofBoth >= 0.85 && mine.count >= 6
        // Credited to someone else ("Various" for a tribute, an orchestra by its other name).
        case (false, 0.75...): return ofBoth >= 0.7 && mine.count >= 5
        default: return false
        }
    }

    private static func titles(_ songs: [String]) -> Set<String> {
        Set(songs.map(CollectionSong.shortTitle).filter { !$0.isEmpty })
    }
}

extension Database {
    /// Gives copies a cover of their own where they still have none. Not an edit of the user's, so `updatedAt` stays.
    /// Returns the items as saved.
    @discardableResult
    public func fillCovers(_ covers: [String: Data], root: URL) throws -> [CollectionItem] {
        var written: [URL] = []
        do {
            return try transaction {
                var changed: [CollectionItem] = []
                for var item in try collectionItems().items {
                    guard let jpeg = covers[item.id], item.coverFile == nil, item.isEditable, ImageBytes.isJPEG(jpeg) else { continue }
                    let file = try CollectionCovers.write(jpeg, itemID: item.id, root: root)
                    if let url = CollectionCovers.url(file, root: root) { written.append(url) }
                    item.coverFile = file
                    try writeCollectionItem(item)
                    changed.append(item)
                }
                return changed
            }
        } catch {
            for url in written { try? FileManager.default.removeItem(at: url) }
            throw error
        }
    }
}

/// The copies already looked up without finding a cover, so going on after a restart doesn't ask for them again. Kept in
/// Application Support; untrusted when read.
public struct MissingCoverLog: Codable, Equatable, Sendable {
    /// When each was looked up, by item ID.
    public var checked: [String: Date] = [:]
    /// A search the user started and that isn't done yet.
    public var isRunning = false
    /// The folder of the library it was started in: another one isn't searched unasked.
    public var library: String?

    public init() {}

    public static var fileURL: URL { AppCopy.supportFolder.appendingPathComponent("missing-covers.json") }

    public static func load(from url: URL = fileURL) -> MissingCoverLog {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(MissingCoverLog.self, from: $0) } ?? MissingCoverLog()
    }

    public func save(to url: URL = fileURL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}
