import Foundation

// The Charts pane of Insights: the songs you own that charted, from the positions filed on your copies
// (`CollectionSong.chart`). `ChartLibrary` gathers them once per change to the collection; `ChartStats` is everything shown
// for one `ChartFilter`. Build both off the main thread.

/// The songs in your collection that charted. A song on several copies (a record and a hits collection) counts once.
public struct ChartLibrary: Sendable {
    /// A copy a song is on.
    public struct Copy: Hashable, Identifiable, Sendable {
        public var id: String
        public var album: String
        public var artist: String
        public var medium: CollectionMedium
        public var sticker: Sticker?
    }

    public struct Song: Identifiable, Hashable, Sendable {
        public var id: String
        public var title: String
        public var artist: String
        /// Groups an artist's songs whatever way the name is written.
        public var artistKey: String
        /// Each chart and year once, with its best place.
        public var positions: [ChartPosition]
        public var copies: [Copy]
        public var genres: [String]
    }

    public private(set) var songs: [Song] = []
    /// CDs, records and downloads in the collection, and those with a charted song.
    public private(set) var itemCount = 0
    public private(set) var chartedItemCount = 0
    /// Songs whose text doesn't read as positions ("Grammy 1950"): shown on their pages, not counted here.
    public private(set) var unreadable = 0

    /// Songs dated before there were charts ("31 USA 1856"), surely typed wrong: they count, without the year.
    public struct OddYear: Identifiable, Hashable, Sendable {
        public var id: String
        public var title: String
        public var year: Int
        public var itemID: String
    }
    public private(set) var oddYears: [OddYear] = []

    public static let empty = ChartLibrary()
    private init() {}

    public init(collection: MusicCollection, albumInfos: [String: AlbumInfo]) {
        itemCount = collection.items.count
        // Artists are often typed in capitals; the name a copy is filed under now is the better one.
        var names: [String: String] = [:]
        for item in collection.items where item.artist != item.artist.uppercased() {
            let key = TextNormalizer.normalize(item.artist)
            if names[key] == nil { names[key] = item.artist }
        }
        for artist in collection.filedSongs.values.joined().lazy.compactMap(\.artist).filter({ $0 != $0.uppercased() }).sorted() {
            let key = TextNormalizer.normalize(artist)
            if names[key] == nil { names[key] = artist }
        }
        var places: [String: Int] = [:]
        for item in collection.items {
            guard let filed = collection.filedSongs[item.id] else { continue }
            var charted = false
            for song in filed {
                guard song.chart != nil else { continue }
                var positions = song.positions
                for i in positions.indices {
                    guard let year = positions[i].year, !ChartFields.years.contains(year) else { continue }
                    positions[i].year = nil
                    let odd = OddYear(id: "\(item.id)-\(song.disc)-\(song.number)-\(song.title)", title: song.title, year: year, itemID: item.id)
                    if oddYears.last?.id != odd.id { oddYears.append(odd) }
                }
                guard !positions.isEmpty else { unreadable += 1; continue }
                charted = true
                let artist = song.artist ?? item.artist
                let artistKey = TextNormalizer.normalize(artist)
                let id = artistKey + "\u{1}" + CollectionSong.shortTitle(song.title)
                let copy = Copy(id: item.id, album: item.album, artist: item.artist, medium: item.medium, sticker: item.sticker)
                let genres = item.genres.isEmpty ? Array((albumInfos[item.albumKey]?.genres ?? []).prefix(3)) : item.genres
                if let i = places[id] {
                    songs[i].positions = Self.merged(songs[i].positions + positions)
                    if songs[i].copies.last?.id != item.id { songs[i].copies.append(copy) }
                    songs[i].genres = CollectionGenres.merged(songs[i].genres, genres)
                    if Self.isBetter(song.title, than: songs[i].title) { songs[i].title = song.title }
                } else {
                    places[id] = songs.count
                    songs.append(Song(id: id, title: song.title, artist: names[artistKey] ?? artist, artistKey: artistKey,
                                      positions: Self.merged(positions), copies: [copy], genres: genres))
                }
            }
            if charted { chartedItemCount += 1 }
        }
    }

    /// Of two spellings of a song, the one to show: not all in capitals, then the one without "(Remastered)".
    private static func isBetter(_ a: String, than b: String) -> Bool {
        let shouts = (a: a == a.uppercased(), b: b == b.uppercased())
        return shouts.a != shouts.b ? shouts.b : a.count < b.count
    }

    private static func merged(_ positions: [ChartPosition]) -> [ChartPosition] {
        var out: [ChartPosition] = []
        for p in positions {
            if let i = out.firstIndex(where: { $0.chart == p.chart && $0.year == p.year }) { out[i].peak = min(out[i].peak, p.peak) } else { out.append(p) }
        }
        return out
    }

    /// The charts there are, the ones with most songs first.
    public var charts: [String] {
        var counts: [String: Int] = [:]
        for song in songs { for c in Set(song.positions.compactMap(\.chart)) { counts[c, default: 0] += 1 } }
        return counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    }

    public var decades: [Int] { Set(songs.flatMap(\.positions).compactMap(\.year).map { $0 / 10 * 10 }).sorted() }
    public var media: [CollectionMedium] { Set(songs.flatMap(\.copies).map(\.medium)).sorted() }

    /// The genres with most songs first.
    public var genres: [String] {
        var counts: [String: (name: String, count: Int)] = [:]
        for song in songs { for g in song.genres { counts[g.lowercased(), default: (g, 0)].count += 1 } }
        return counts.values.sorted { ($1.count, $0.name) < ($0.count, $1.name) }.map(\.name)
    }
}

/// What the Charts pane shows. A song counts when one of its positions is on the chart, at the height and in the years asked
/// for, and it's on a copy of the medium.
public struct ChartFilter: Hashable, Sendable {
    public enum Height: String, CaseIterable, Identifiable, Sendable {
        case any, top40, top10, one
        public var id: Self { self }
        /// The worst place that counts.
        public var limit: Int { switch self { case .any: .max; case .top40: 40; case .top10: 10; case .one: 1 } }
        public var name: String { switch self { case .any: "Any Place"; case .top40: "Top 40"; case .top10: "Top 10"; case .one: "#1" } }
    }

    /// "US", "UK"…; nil for any.
    public var chart: String?
    public var height = Height.any
    /// 1960…1969 for a decade, 1965…1965 for a year.
    public var years: ClosedRange<Int>?
    public var medium: CollectionMedium?
    public var genre: String?
    /// An artist, by `ChartLibrary.Song.artistKey`.
    public var artistKey: String?

    public init(chart: String? = nil, height: Height = .any, years: ClosedRange<Int>? = nil, medium: CollectionMedium? = nil,
                genre: String? = nil, artistKey: String? = nil) {
        self.chart = chart; self.height = height; self.years = years; self.medium = medium; self.genre = genre; self.artistKey = artistKey
    }

    public var isEmpty: Bool { self == ChartFilter() }

    func positions(_ song: ChartLibrary.Song, anyChart: Bool = false) -> [ChartPosition] {
        song.positions.filter { p in
            (anyChart || chart == nil || p.chart == chart) && p.peak <= height.limit && (years.map { y in p.year.map(y.contains) ?? false } ?? true)
        }
    }

    func takes(_ song: ChartLibrary.Song) -> Bool {
        (artistKey == nil || song.artistKey == artistKey) && (medium == nil || song.copies.contains { $0.medium == medium })
            && (genre == nil || song.genres.contains { $0.lowercased() == genre!.lowercased() })
    }
}

public struct ChartStats: Sendable {
    /// A song that passed the filter.
    public struct Hit: Identifiable, Hashable, Sendable {
        public var id: String { song.id }
        public var song: ChartLibrary.Song
        /// Its best place (the earliest, when it got there twice).
        public var best: ChartPosition
        /// Its best places in the US and the UK, whatever the chart asked for.
        public var us: Int?
        public var uk: Int?
    }

    /// Songs by how high they got: each counts once, at its best place.
    public struct Tally: Hashable, Sendable {
        public var songs = 0
        public var ones = 0
        /// 2 to 10, 11 to 40, and below.
        public var topTen = 0
        public var topForty = 0
        public var lower = 0

        /// Number ones included.
        public var allTopTen: Int { ones + topTen }
        public var allTopForty: Int { ones + topTen + topForty }

        mutating func add(_ peak: Int) {
            songs += 1
            switch peak { case 1: ones += 1; case ...10: topTen += 1; case ...40: topForty += 1; default: lower += 1 }
        }
    }

    public struct Year: Identifiable, Hashable, Sendable {
        public var id: Int { year }
        public var year: Int
        public var tally: Tally
    }

    /// A chart, artist, album, genre or decade with its songs.
    public struct Group: Identifiable, Hashable, Sendable {
        public var id: String
        public var name: String
        public var detail: String?
        public var tally: Tally
    }

    public struct Band: Identifiable, Hashable, Sendable {
        public var id: Int { range.lowerBound }
        public var range: ClosedRange<Int>
        public var count: Int
        public var name: String { range.count == 1 ? "#\(range.lowerBound)" : range.upperBound >= ChartFields.peaks.upperBound ? "\(range.lowerBound)+" : "\(range.lowerBound)–\(range.upperBound)" }
    }

    /// The US chart against the UK's.
    public struct Rivalry: Hashable, Sendable {
        public var usOnly = 0
        public var ukOnly = 0
        public var higherUS = 0
        public var higherUK = 0
        public var same = 0
        public var bothOnes = 0
        /// The widest gaps each way.
        public var usFavorites: [Hit] = []
        public var ukFavorites: [Hit] = []
        public var both: Int { higherUS + higherUK + same }
    }

    public struct Fact: Identifiable, Hashable, Sendable {
        public var id: String { title }
        public var icon: String
        public var title: String
        public var value: String
        public var detail: String
        public var itemID: String?
    }

    public private(set) var filter: ChartFilter
    /// By place, then year.
    public private(set) var hits: [Hit] = []
    public private(set) var total = Tally()
    public private(set) var albumCount = 0
    public private(set) var artistCount = 0
    /// Every year from the first to the last, empty ones included.
    public private(set) var years: [Year] = []
    public private(set) var undated = 0
    public private(set) var bands: [Band] = []
    /// By songs. Charts are counted whatever the chart asked for, so there's something to switch to.
    public private(set) var charts: [Group] = []
    public private(set) var artists: [Group] = []
    public private(set) var albums: [Group] = []
    public private(set) var genres: [Group] = []
    public private(set) var decades: [Group] = []
    public private(set) var rivalry = Rivalry()
    public private(set) var facts: [Fact] = []

    public init(library: ChartLibrary, filter: ChartFilter = ChartFilter()) {
        self.filter = filter
        var byYear: [Int: Tally] = [:], byChart: [String: Tally] = [:], byGenre: [String: Group] = [:]
        var byArtist: [String: Group] = [:], byAlbum: [String: Group] = [:], byDecade: [Int: Tally] = [:]
        var decadeArtists: [Int: [String: Int]] = [:]
        var span: [String: (first: Int, last: Int)] = [:]
        var peaks = [Int](repeating: 0, count: 7)
        let ranges = [1...1, 2...5, 6...10, 11...20, 21...40, 41...100, 101...ChartFields.peaks.upperBound]
        var favorites: [(hit: Hit, gap: Int)] = []

        for song in library.songs where filter.takes(song) {
            let anywhere = filter.positions(song, anyChart: true)
            guard !anywhere.isEmpty else { continue }
            func peak(_ chart: String, _ positions: [ChartPosition]) -> Int? { positions.lazy.filter { $0.chart == chart }.map(\.peak).min() }
            for chart in Set(anywhere.map { $0.chart ?? "" }) {
                byChart[chart, default: Tally()].add(anywhere.lazy.filter { ($0.chart ?? "") == chart }.map(\.peak).min()!)
            }
            // The US against the UK takes songs with any place there: the height asked for is for either.
            let us = peak("US", song.positions), uk = peak("UK", song.positions)
            let matching = filter.positions(song)
            guard let best = matching.min(by: { ($0.peak, $0.year ?? .max) < ($1.peak, $1.year ?? .max) }) else { continue }
            let hit = Hit(song: song, best: best, us: us, uk: uk)
            hits.append(hit)
            total.add(best.peak)
            peaks[ranges.firstIndex { $0.contains(best.peak) } ?? 6] += 1

            switch (us, uk) {
            case (let us?, let uk?):
                if us < uk { rivalry.higherUS += 1 } else if uk < us { rivalry.higherUK += 1 } else { rivalry.same += 1 }
                if us == 1, uk == 1 { rivalry.bothOnes += 1 }
                if us != uk { favorites.append((hit, uk - us)) }
            case (_?, nil): rivalry.usOnly += 1
            case (nil, _?): rivalry.ukOnly += 1
            case (nil, nil): break
            }
            for g in song.genres { byGenre[g.lowercased(), default: Group(id: g.lowercased(), name: g, tally: Tally())].tally.add(best.peak) }
            let various = MusicCollectorNames.isVarious(song.artist) || song.artist.isEmpty
            if !various { byArtist[song.artistKey, default: Group(id: song.artistKey, name: song.artist, tally: Tally())].tally.add(best.peak) }
            for copy in song.copies where filter.medium == nil || copy.medium == filter.medium {
                byAlbum[copy.id, default: Group(id: copy.id, name: copy.album, detail: copy.artist, tally: Tally())].tally.add(best.peak)
            }
            guard let year = best.year else { undated += 1; continue }
            byYear[year, default: Tally()].add(best.peak)
            byDecade[year / 10 * 10, default: Tally()].add(best.peak)
            if !various {
                decadeArtists[year / 10 * 10, default: [:]][song.artistKey, default: 0] += 1
                let dated = matching.compactMap(\.year), s = span[song.artistKey] ?? (.max, .min)
                span[song.artistKey] = (min(s.first, dated.min() ?? year), max(s.last, dated.max() ?? year))
            }
        }

        hits.sort { ($0.best.peak, $0.best.year ?? .max, $0.song.title) < ($1.best.peak, $1.best.year ?? .max, $1.song.title) }
        func ranked(_ groups: some Sequence<Group>) -> [Group] {
            groups.sorted { a, b in
                if a.tally.songs != b.tally.songs { return a.tally.songs > b.tally.songs }
                if a.tally.ones != b.tally.ones { return a.tally.ones > b.tally.ones }
                if a.tally.topTen != b.tally.topTen { return a.tally.topTen > b.tally.topTen }
                return (a.name, a.id) < (b.name, b.id)
            }
        }
        artistCount = byArtist.count
        albumCount = byAlbum.count
        artists = ranked(byArtist.values)
        albums = ranked(byAlbum.values)
        genres = ranked(byGenre.values)
        charts = ranked(byChart.map { Group(id: $0.key, name: $0.key.isEmpty ? "Not named" : $0.key, tally: $0.value) })
        decades = byDecade.sorted { $0.key < $1.key }.map { decade, tally in
            let top = decadeArtists[decade]?.max { ($0.value, $1.key) < ($1.value, $0.key) }
            return Group(id: String(decade), name: "\(decade)s", detail: top.flatMap { byArtist[$0.key]?.name }, tally: tally)
        }
        if let first = byYear.keys.min(), let last = byYear.keys.max() { years = (first...last).map { Year(year: $0, tally: byYear[$0] ?? Tally()) } }
        bands = zip(ranges, peaks).map { Band(range: $0, count: $1) }.filter { $0.count > 0 || $0.range.upperBound <= 40 }
        if filter.height != .any { bands.removeAll { $0.range.lowerBound > filter.height.limit } }
        favorites.sort { ($1.gap, $0.hit.best.peak, $0.hit.song.title) < ($0.gap, $1.hit.best.peak, $1.hit.song.title) }
        rivalry.usFavorites = favorites.prefix(5).filter { $0.gap > 0 }.map(\.hit)
        rivalry.ukFavorites = favorites.reversed().prefix(5).filter { $0.gap < 0 }.map(\.hit)
        facts = makeFacts(span: span)
    }

    private func makeFacts(span: [String: (first: Int, last: Int)]) -> [Fact] {
        var facts: [Fact] = []
        func add(_ icon: String, _ title: String, _ hit: Hit?) {
            guard let hit, let year = hit.best.year else { return }
            let place = "#\(hit.best.peak)" + (hit.best.chart.map { " \($0)" } ?? "")
            facts.append(Fact(icon: icon, title: title, value: hit.song.title, detail: "\(hit.song.artist), \(place) in \(year)",
                              itemID: hit.song.copies.first?.id))
        }
        // `hits` is by place, so the first of a year is its highest.
        let dated = hits.filter { $0.best.year != nil }
        let first = dated.lazy.compactMap(\.best.year).min(), last = dated.lazy.compactMap(\.best.year).max()
        add("hourglass.bottomhalf.filled", "Oldest hit", dated.first { $0.best.year == first })
        if last != first { add("sparkles", "Newest hit", dated.first { $0.best.year == last }) }
        let mostOnes = years.map(\.tally.ones).max() ?? 0
        if mostOnes > 1, filter.height != .one, let y = years.first(where: { $0.tally.ones == mostOnes }) {
            facts.append(Fact(icon: "crown", title: "Year with most number ones", value: String(y.year), detail: "\(y.tally.ones) of \(y.tally.songs) songs reached #1"))
        }
        let longest = span.values.map { $0.last - $0.first }.max() ?? 0
        if longest > 0, let artist = artists.first(where: { a in span[a.id].map { $0.last - $0.first == longest } ?? false }), let run = span[artist.id] {
            facts.append(Fact(icon: "arrow.left.and.right", title: "Longest chart career", value: artist.name,
                              detail: "Hits from \(run.first) to \(run.last), \(longest) years"))
        }
        let copies = hits.map(\.song.copies.count).max() ?? 0
        if copies > 2, let most = hits.first(where: { $0.song.copies.count == copies }) {
            facts.append(Fact(icon: "square.stack.3d.up", title: "Hit you own most often", value: most.song.title,
                              detail: "\(most.song.artist), on \(most.song.copies.count) of your albums", itemID: most.song.copies.first?.id))
        }
        let twos = hits.filter { $0.best.peak == 2 }.count
        if twos > 1 { facts.append(Fact(icon: "2.circle", title: "So close", value: twos.formatted(), detail: "songs stopped at #2")) }
        if rivalry.bothOnes > 0 {
            facts.append(Fact(icon: "globe", title: "Number one on both sides", value: rivalry.bothOnes.formatted(),
                              detail: rivalry.bothOnes == 1 ? "song topped the US and the UK charts" : "songs topped the US and the UK charts"))
        }
        let albumOnes = albums.map(\.tally.ones).max() ?? 0
        if albumOnes > 1, let a = albums.first(where: { $0.tally.ones == albumOnes }) {
            facts.append(Fact(icon: "trophy", title: "Album with most number ones", value: a.name, detail: "\(a.detail ?? ""), \(a.tally.ones) of them", itemID: a.id))
        }
        return facts
    }

    // MARK: The list

    public enum Order: String, CaseIterable, Identifiable, Sendable {
        case place = "Highest Place", oldest = "Oldest First", newest = "Newest First", title = "Title", artist = "Artist"
        public var id: Self { self }
    }

    /// The songs with every word of `text` in the title, artist or an album, in `order`.
    public func list(_ text: String, order: Order) -> [Hit] {
        let words = TextNormalizer.normalize(text).split(separator: " ")
        let found = words.isEmpty ? hits : hits.filter { h in
            let names: [String] = [h.song.title, h.song.artist] + h.song.copies.map(\.album)
            let all = TextNormalizer.normalize(names.joined(separator: " "))
            return words.allSatisfy { all.contains($0) }
        }
        func by<K: Comparable>(_ key: (Hit) -> K) -> [Hit] {
            // `hits` is by place, and stays so among equals.
            let keys = found.map(key)
            return found.indices.sorted { (a: Int, b: Int) -> Bool in keys[a] == keys[b] ? a < b : keys[a] < keys[b] }.map { found[$0] }
        }
        switch order {
        case .place: return found
        case .oldest: return by { $0.best.year ?? .max }
        case .newest: return by { -($0.best.year ?? 0) }
        case .title: return by { TextNormalizer.normalize($0.song.title) }
        case .artist: return by { $0.song.artistKey }
        }
    }
}
