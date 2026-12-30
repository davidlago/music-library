import Foundation

/// What was found for one imported item (or that nothing was).
public struct ImportMatch: Sendable {
    public var lookup: ImportLookup
    public var edition: CollectionEdition?
    public var cover: Data?

    /// The item with the match's details where it had none. The very edition fills in everything; when only the album is
    /// sure, its edition's barcode, country and catalog number could be another pressing's, so just the album is linked.
    public func applied(to item: CollectionItem) -> CollectionItem {
        guard let e = edition else { return item }
        var item = item
        if item.album == lookup.album, item.artist == lookup.artist {
            // The same names, written properly: a title in another language or with more to it stays the user's.
            if !lookup.isPartOfSet, ImportScore.title(item.album, e.title) >= 0.75 { item.album = CollectionItem.clip(e.title, CollectionItem.maxTitle) }
            if ImportScore.isSameArtist(item.artist, e.artist), ImportScore.covers(e.artist, item.artist), !e.artist.isEmpty { item.artist = CollectionItem.clip(e.artist, CollectionItem.maxTitle) }
            let key = SearchIndex.albumKey(album: lookup.album, artist: lookup.artist)
            if item.albumKey == key { item.albumKey = SearchIndex.albumKey(album: item.album, artist: item.artist) }
        }
        if item.releaseID == nil, item.releaseGroupID == nil, item.discogsReleaseID == nil {
            item.releaseGroupID = MBID.validated(e.releaseGroupId)
            if lookup.certainty == .edition || e.isDiscogs {
                // A Discogs release has no album to link to on its own, so it's kept either way.
                item.releaseID = MBID.validated(e.id)
                item.discogsReleaseID = e.discogsReleaseID
            }
        }
        guard lookup.certainty == .edition else { return item.normalized() }
        item.year = item.year ?? e.year
        item.barcode = item.barcode ?? CollectionDraft.barcode(e.barcode)
        item.catalogNumber = item.catalogNumber ?? CollectionDraft.field(e.catalogNumber)
        item.recordLabel = item.recordLabel ?? CollectionDraft.field(e.recordLabel)
        item.country = item.country ?? CollectionDraft.field(e.country)
        item.formatDetail = item.formatDetail ?? CollectionDraft.field(e.formatDetail)
        item.discCount = item.discCount ?? (e.discCount > 0 ? e.discCount : nil)
        item.trackCount = item.trackCount ?? (e.trackCount > 0 ? e.trackCount : nil)
        return item.normalized()
    }
}

/// How alike an imported item and an edition are.
enum ImportScore {
    /// Words that say which edition, not which album.
    private static let noise: Set<String> = ["the", "a", "an", "and", "of", "vol", "part", "cd", "lp", "disc", "deluxe", "edition", "expanded",
                                             "remaster", "remastered", "special", "bonus", "version", "ost", "original", "soundtrack",
                                             "motion", "picture", "y", "e", "et", "und", "de"]

    private static func words(_ title: String) -> (Set<String>, [String]) {
        let t = DiscogsReleaseMatcher.tokens(CollectionImporter.splitDisc(title).title)
        let kept = t.words.subtracting(noise)
        return (kept.isEmpty ? t.words : kept, t.volumes)
    }

    /// 0–1: the share of both titles' words that they have in common; 0 when they're different volumes.
    static func title(_ a: String, _ b: String) -> Double {
        let (x, v) = words(a), (y, w) = words(b)
        guard !x.isEmpty, !y.isEmpty, v == w else { return 0 }
        return Double(x.intersection(y).count) / Double(x.union(y).count)
    }

    /// `title`, or how alike they are without the artist's name and what's in parentheses, if that's more: "Greatest Hits
    /// Volume 2" is "Barbra Streisand's Greatest Hits, Volume 2". For editions already known to be by that artist.
    static func title(_ a: String, _ b: String, by artist: String) -> Double {
        let whole = title(a, b)
        guard whole < 1, !MusicCollectorNames.isVarious(artist) else { return whole }
        let names = Set(DiscogsReleaseMatcher.words(artist).split(separator: " ").map(String.init) + ["s"])
        func plain(_ s: String) -> (Set<String>, [String])? {
            let bare = s.replacingOccurrences(of: #"[\(\[][^\)\]]*[\)\]]"#, with: " ", options: .regularExpression)
            let (w, v) = words(bare)
            let kept = w.subtracting(names)
            return kept.isEmpty ? nil : (kept, v)
        }
        guard let (x, v) = plain(a), let (y, w) = plain(b), v == w else { return whole }
        return max(whole, Double(x.intersection(y).count) / Double(x.union(y).count))
    }

    static func distinctWords(_ title: String) -> Int { words(title).0.count }

    /// Nearly all the shorter name's words are in the longer: "Paul Mauriat" and "Le Grand Orchestre de Paul Mauriat".
    static func isSameArtist(_ a: String, _ b: String) -> Bool {
        if MusicCollectorNames.isVarious(a) || MusicCollectorNames.isVarious(b) {
            return MusicCollectorNames.isVarious(a) && MusicCollectorNames.isVarious(b)
        }
        let x = names(a), y = names(b)
        guard !x.isEmpty, !y.isEmpty else { return false }
        return Double(x.intersection(y).count) >= 0.8 * Double(min(x.count, y.count))
    }

    private static func names(_ s: String) -> Set<String> {
        let all = Set(DiscogsReleaseMatcher.words(s).split(separator: " ").map(String.init))
        let kept = all.subtracting(["the", "and", "his", "her", "with", "y", "los", "las", "la", "el", "le", "les", "orchestra", "orchestre",
                                    "orquesta", "band", "feat", "featuring"])
        return kept.isEmpty ? all : kept
    }

    /// `other` credits everyone `artist` does: "Bing Crosby" leaves out half of "Frank Sinatra & Bing Crosby".
    static func covers(_ other: String, _ artist: String) -> Bool {
        let mine = names(artist)
        return Double(mine.intersection(names(other)).count) >= 0.75 * Double(mine.count)
    }

    static func sameBarcode(_ a: String?, _ b: String) -> Bool {
        let x = (a ?? "").filter(\.isNumber).drop { $0 == "0" }, y = b.filter(\.isNumber).drop { $0 == "0" }
        return !x.isEmpty && x == y
    }

    enum Evidence { case barcode, disc, search }

    /// The best of `editions` for an item, and whether it's surely that edition; nil when none is the album.
    static func best(_ editions: [CollectionEdition], for item: CollectionItem, lookup: ImportLookup, by evidence: Evidence)
        -> (edition: CollectionEdition, certainty: ImportLookup.Certainty)? {
        var best: (edition: CollectionEdition, certainty: ImportLookup.Certainty, points: Double)?
        for e in editions {
            let artist = isSameArtist(lookup.artist, e.artist)
            let titles = [e.title, e.releaseGroupTitle].filter { !$0.isEmpty }.map {
                artist ? title(lookup.album, $0, by: lookup.artist) : title(lookup.album, $0)
            }.max() ?? 0
            switch evidence {
            // A mistyped or reused barcode, and other discs with tracks of the same lengths, name something else entirely.
            case .barcode, .disc: guard titles >= 0.5 || (artist && titles > 0) else { continue }
            case .search:
                guard artist, titles >= 0.75 else { continue }
                // One of two artists' own album of that name is another album.
                if !covers(e.artist, lookup.artist), e.trackCount != lookup.trackCount { continue }
                // "Love Songs" by Various Artists is many albums.
                if MusicCollectorNames.isVarious(lookup.artist), distinctWords(lookup.album) < 3, e.trackCount != lookup.trackCount { continue }
            }
            if evidence != .barcode, let medium = e.medium, medium != item.medium { continue }
            let tracks = lookup.trackCount.map { $0 == e.trackCount } ?? false
            let label = item.recordLabel.map { !e.recordLabel.isEmpty && isSameLabel($0, e.recordLabel) } ?? false
            let years = item.year.flatMap { y in e.year.map { abs($0 - y) } }
            var points = titles * 20 + (e.medium == item.medium ? 20 : 0) + (tracks ? 15 : 0) + (label ? 10 : 0)
            points += years == 0 ? 10 : years == 1 ? 4 : 0
            points += e.status == "Official" ? 3 : e.status == "Bootleg" ? -10 : 0
            let certainty: ImportLookup.Certainty = switch evidence {
            case .barcode: e.medium == item.medium || e.medium == nil ? .edition : .album
            case .disc: .edition
            case .search: tracks && label && (years ?? 9) <= 1 ? .edition : .album
            }
            if certainty == .edition { points += 8 }
            if points > best?.points ?? -.infinity { best = (e, certainty, points) }
        }
        return best.map { ($0.edition, $0.certainty) }
    }

    static func isSameLabel(_ a: String, _ b: String) -> Bool {
        func names(_ s: String) -> Set<String> {
            Set(DiscogsReleaseMatcher.words(s).split(separator: " ").map(String.init))
                .subtracting(["records", "record", "music", "the", "import", "discos", "int", "l", "uk", "us", "sa", "s", "a", "of", "entertainment"])
        }
        return !names(a).isDisjoint(with: names(b))
    }
}

/// Finds imported items on MusicBrainz (by barcode, many at a time; by the disc's table of contents; by artist and title),
/// then on Discogs when an account is connected, and gets their covers: what Add to Collection does for one album at a time.
/// MusicBrainz takes about one request a second, so a big collection takes an hour or more; everything found is handed over
/// a few albums at a time, and what's left is picked up where it stopped.
public struct CollectionImportMatcher: Sendable {
    public struct Sources: Sendable {
        public var search: @Sendable (_ lucene: String, _ limit: Int, _ offset: Int) async throws -> [CollectionEdition]
        public var disc: @Sendable (CDTOC) async throws -> [DiscRelease]
        /// Nil without a Discogs account.
        public var discogsSearch: (@Sendable (CollectionReleaseQuery) async throws -> [CollectionEdition])?
        public var discogsRelease: (@Sendable (Int) async throws -> DiscogsRelease)?
        public var discogsImage: (@Sendable (URL) async throws -> Data?)?
        public var cover: @Sendable (_ releaseID: String, _ groupID: String?) async throws -> Data?

        public init(search: @escaping @Sendable (String, Int, Int) async throws -> [CollectionEdition],
                    disc: @escaping @Sendable (CDTOC) async throws -> [DiscRelease],
                    cover: @escaping @Sendable (String, String?) async throws -> Data?) {
            self.search = search; self.disc = disc; self.cover = cover
        }

        /// The app's own clients. `isConnected` is asked before each Discogs search, which answers nothing without an
        /// account: one connected while the lookups run is used from then on.
        public init(musicBrainz: MusicBrainzClient, coverArt: CoverArtClient, discogs: DiscogsClient?, isConnected: @escaping @Sendable () -> Bool = { true }) {
            search = { try await musicBrainz.searchEditions(lucene: $0, limit: $1, offset: $2) }
            disc = { try await musicBrainz.lookupDisc($0) }
            cover = { release, group in
                for size in [1200, 500] {
                    if let data = try await coverArt.fetchFront(releaseId: release, releaseGroupId: group, size: size), ImageBytes.isJPEG(data) { return data }
                }
                return nil
            }
            if let discogs {
                discogsSearch = {
                    guard isConnected() else { throw DiscogsError.accountNeeded }
                    return try await discogs.searchEditions($0)
                }
                discogsRelease = { try await discogs.release(id: $0) }
                discogsImage = { try await discogs.image($0) }
            }
        }
    }

    let sources: Sources
    /// Waits before trying a failed request again.
    let retries: [TimeInterval]
    static let barcodesAtOnce = 20, searchesAtOnce = 8, batch = 6, covers = 6

    public init(sources: Sources, retries: [TimeInterval] = [1, 2, 2, 3, 3, 5, 5, 10, 10, 20, 30, 60, 120, 240]) {
        self.sources = sources; self.retries = retries
    }

    /// Looks up `lookups` (skipping those whose item is gone), handing each batch of matches to `found`. Stops, throwing,
    /// when the internet stays unreachable or the task is cancelled; what was handed over is done.
    public func run(_ lookups: [ImportLookup], items: [CollectionItem], found: @Sendable ([ImportMatch]) async throws -> Void) async throws {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let work = lookups.compactMap { l in byID[l.itemID].map { (lookup: l, item: $0) } }
        // One request answers many barcodes, so those go first, and the shelf fills up quickly.
        let coded = work.filter { $0.lookup.barcode != nil }
        var rest = work.filter { $0.lookup.barcode == nil }
        for start in stride(from: 0, to: coded.count, by: Self.barcodesAtOnce) {
            let part = Array(coded[start..<min(start + Self.barcodesAtOnce, coded.count)])
            let editions = try await barcodes(part.compactMap(\.lookup.barcode))
            var matches: [ImportMatch] = []
            for w in part {
                let mine = editions.filter { ImportScore.sameBarcode(w.lookup.barcode, $0.barcode) }
                if let best = ImportScore.best(mine, for: w.item, lookup: w.lookup, by: .barcode) {
                    matches.append(match(w.lookup, best.edition, best.certainty))
                } else {
                    rest.append(w)
                }
            }
            try await found(try await withCovers(matches))
        }
        // Then the albums whose edition has as many tracks, several to a request; discs read in a drive are looked up
        // by their table of contents instead.
        var single = rest.filter { $0.lookup.toc != nil || $0.lookup.trackCount == nil }
        rest = rest.filter { $0.lookup.toc == nil && $0.lookup.trackCount != nil }
        for start in stride(from: 0, to: rest.count, by: Self.searchesAtOnce) {
            let part = Array(rest[start..<min(start + Self.searchesAtOnce, rest.count)])
            let clauses = part.compactMap { w in
                Self.query(w.lookup, medium: w.item.medium).map { "(\($0) AND tracks:\(w.lookup.trackCount ?? 0))" }
            }
            let editions = try await pages(clauses.joined(separator: " OR "))
            var matches: [ImportMatch] = []
            for w in part {
                if let best = ImportScore.best(editions.filter { $0.trackCount == w.lookup.trackCount }, for: w.item, lookup: w.lookup, by: .search) {
                    matches.append(match(w.lookup, best.edition, best.certainty))
                } else {
                    single.append(w)
                }
            }
            try await found(try await withCovers(matches))
        }
        // What's left, one by one.
        for start in stride(from: 0, to: single.count, by: Self.batch) {
            var matches: [ImportMatch] = []
            for w in single[start..<min(start + Self.batch, single.count)] { matches.append(try await search(w.lookup, w.item)) }
            try await found(try await withCovers(matches))
        }
    }

    private func match(_ lookup: ImportLookup, _ edition: CollectionEdition?, _ certainty: ImportLookup.Certainty?) -> ImportMatch {
        var l = lookup
        l.state = edition == nil ? .notFound : .found
        l.certainty = certainty
        l.checkedAt = Date()
        return ImportMatch(lookup: l, edition: edition)
    }

    // MARK: Requests

    /// Tries again after a pause when a request fails: at busy times MusicBrainz turns away every third search or so. A
    /// request it refuses for good answers nil, so one odd title doesn't hold up the rest.
    private func retrying<T: Sendable>(_ body: @Sendable () async throws -> T) async throws -> T? {
        for wait in retries + [nil] {
            try Task.checkCancellation()
            do {
                return try await body()
            } catch NetworkError.http(let code, _) where (400..<500).contains(code) && code != 429 {
                return nil
            } catch {
                try Task.checkCancellation()
                guard let wait else { throw error }
                try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            }
        }
        return nil
    }

    /// The ways a barcode is written: as it is, without its leading zeros, and as a 12 and a 13-digit code.
    static func barcodeForms(_ code: String) -> [String] {
        let bare = String(code.drop { $0 == "0" })
        guard !bare.isEmpty else { return [] }
        return CreditDerivation.dedupe([code, bare] + [12, 13].filter { bare.count < $0 }.map { String(repeating: "0", count: $0 - bare.count) + bare })
    }

    private func barcodes(_ codes: [String]) async throws -> [CollectionEdition] {
        let forms = CreditDerivation.dedupe(codes.flatMap(Self.barcodeForms))
        guard !forms.isEmpty else { return [] }
        return try await pages("barcode:(" + forms.joined(separator: " OR ") + ")")
    }

    /// Every edition a search for several albums finds, within reason.
    private func pages(_ query: String) async throws -> [CollectionEdition] {
        guard !query.isEmpty else { return [] }
        var all: [CollectionEdition] = []
        for page in 0..<4 {
            let editions = try await retrying { try await sources.search(query, 100, page * 100) } ?? []
            all += editions
            if editions.count < 100 { break }
        }
        return all
    }

    static func query(_ lookup: ImportLookup, medium: CollectionMedium?) -> String? {
        let bare = CollectionImporter.splitDisc(lookup.album).title.replacingOccurrences(of: #"[\(\[][^\)\]]*[\)\]]"#, with: " ", options: .regularExpression)
        func words(_ s: String) -> String {
            CollectionReleaseQuery.words(s).prefix(12).map(MusicBrainzClient.luceneEscape).joined(separator: " ")
        }
        let title = words(bare.trimmingCharacters(in: .whitespaces).isEmpty ? lookup.album : bare)
        guard !title.isEmpty else { return nil }
        var parts = ["release:(\(title))"]
        if MusicCollectorNames.isVarious(lookup.artist) {
            parts.append("arid:89ad4ac3-39f7-470e-963a-56509c546377")
        } else {
            let artist = words(lookup.artist)
            guard !artist.isEmpty else { return nil }
            parts.append("artist:(\(artist))")
        }
        if let medium, let clause = CollectionReleaseQuery(text: "", medium: medium).formatClause { parts.append(clause) }
        return parts.joined(separator: " AND ")
    }

    private func search(_ lookup: ImportLookup, _ item: CollectionItem) async throws -> ImportMatch {
        if let toc = lookup.toc {
            let discs = try await retrying { try await sources.disc(toc) } ?? []
            let editions = discs.map { d -> CollectionEdition in
                CollectionEdition(id: d.id, title: d.title, artist: d.artist, date: d.date, country: d.country, recordLabel: d.label,
                                  catalogNumber: d.catalogNumber, barcode: d.barcode, formatDetail: d.format, discCount: d.mediumCount,
                                  trackCount: d.mediumCount <= 1 ? toc.tracks.count : 0, releaseGroupId: d.releaseGroupId, medium: .cd)
            }
            if let best = ImportScore.best(editions, for: item, lookup: lookup, by: .disc) { return match(lookup, best.edition, best.certainty) }
        }
        // On any medium: MusicBrainz may list the album only on another one, whose cover and description are the same album's.
        var editions: [CollectionEdition] = []
        if let query = Self.query(lookup, medium: nil) { editions = try await retrying { try await sources.search(query, 100, 0) } ?? [] }
        if let best = ImportScore.best(editions, for: item, lookup: lookup, by: .search) { return match(lookup, best.edition, best.certainty) }
        if let best = try await discogs(lookup, item) { return best }
        var other = item
        for medium in [item.medium == .cd ? CollectionMedium.vinyl : .cd, .download] {
            other.medium = medium
            if let best = ImportScore.best(editions, for: other, lookup: lookup, by: .search) { return match(lookup, best.edition, .album) }
        }
        return match(lookup, nil, nil)
    }

    /// Nil without an account, or when Discogs doesn't answer: it's an extra, and MusicBrainz goes on without it.
    private func discogs(_ lookup: ImportLookup, _ item: CollectionItem) async throws -> ImportMatch? {
        guard let search = sources.discogsSearch, let release = sources.discogsRelease else { return nil }
        let words = MusicCollectorNames.isVarious(lookup.artist) ? lookup.album : lookup.artist + " " + lookup.album
        var texts = [CollectionImporter.splitDisc(words).title]
        if let barcode = lookup.barcode { texts.insert(barcode, at: 0) }
        for text in texts {
            let query = CollectionReleaseQuery(text: text, medium: item.medium)
            guard let editions = try? await search(query) else { try Task.checkCancellation(); continue }
            guard let best = ImportScore.best(editions, for: item, lookup: lookup, by: query.barcode != nil ? .barcode : .search),
                  let id = best.edition.discogsReleaseID else { continue }
            guard let full = try? await release(id) else { try Task.checkCancellation(); continue }
            // The search result has no track count: judged again with the whole release.
            let certainty = ImportScore.best([full.edition], for: item, lookup: lookup, by: query.barcode != nil ? .barcode : .search)?.certainty ?? best.certainty
            var found = match(lookup, full.edition, certainty)
            if let url = full.images.first, let data = try? await sources.discogsImage?(url), ImageBytes.isJPEG(data) {
                found.cover = data
                found.lookup.hasCover = true
            }
            return found
        }
        return nil
    }

    /// Covers for a batch, a few at a time (they come from another server than the searches). One that fails is left out.
    private func withCovers(_ matches: [ImportMatch]) async throws -> [ImportMatch] {
        var out = matches
        let wanted = matches.indices.filter { matches[$0].cover == nil && matches[$0].edition.map { !$0.isDiscogs } ?? false }
        try await withThrowingTaskGroup(of: (Int, Data?).self) { group in
            var next = wanted.makeIterator()
            func add() {
                guard let i = next.next(), let e = matches[i].edition else { return }
                // Only the album is sure: its own cover, not some pressing's.
                let release = matches[i].lookup.certainty == .edition ? e.id : ""
                group.addTask {
                    for wait in [1, 4, 0] {
                        do { return (i, try await sources.cover(release, e.releaseGroupId)) } catch { try Task.checkCancellation() }
                        try await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000_000)
                    }
                    return (i, nil)
                }
            }
            for _ in 0..<Self.covers { add() }
            while let (i, data) = try await group.next() {
                out[i].cover = data
                out[i].lookup.hasCover = data != nil
                add()
            }
        }
        return out
    }
}

extension MusicBrainzClient {
    /// A release search in MusicBrainz's own query language, one page of at most 100.
    func searchEditions(lucene: String, limit: Int, offset: Int) async throws -> [CollectionEdition] {
        guard var c = URLComponents(string: "\(Self.baseURL)/release") else { return [] }
        c.queryItems = [.init(name: "query", value: lucene), .init(name: "fmt", value: "json"),
                        .init(name: "limit", value: String(limit)), .init(name: "offset", value: String(offset))]
        guard let url = c.url else { return [] }
        return try CollectionEditionParser.parseSearch(try await fetchData(url))
    }
}

/// Artist names of imported items nothing was found for, written as MusicBrainz writes them for the same artist's other
/// albums ("ROLLING STONES" on one, "The Rolling Stones" on the rest).
extension Database {
    @discardableResult
    public func adoptImportedArtistNames(at date: Date = Date()) throws -> Int {
        try transaction {
            let lookups = try importLookups()
            let items = Dictionary(try collectionItems().items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            func plain(_ s: String) -> String { ArtistResolver.normalized(s) }
            var votes: [String: [String: Int]] = [:]
            for l in lookups where l.state == .found {
                if let name = items[l.itemID]?.artist, plain(name) == plain(l.artist), !plain(name).isEmpty { votes[plain(l.artist), default: [:]][name, default: 0] += 1 }
            }
            var renamed = 0
            for l in lookups {
                guard var item = items[l.itemID], item.isEditable, item.artist == l.artist,
                      let name = votes[plain(l.artist)]?.max(by: { ($0.value, $1.key) < ($1.value, $0.key) })?.key, name != item.artist else { continue }
                let old = item.albumKey
                item.artist = name
                if old == SearchIndex.albumKey(album: item.album, artist: l.artist) { item.albumKey = SearchIndex.albumKey(album: item.album, artist: name) }
                item.updatedAt = date
                try writeCollectionItem(item)
                if old != item.albumKey { try moveImportedInfo(from: old, to: item.albumKey) }
                try projectLegacyOwnership(keys: [old, item.albumKey])
                renamed += 1
            }
            return renamed
        }
    }
}
