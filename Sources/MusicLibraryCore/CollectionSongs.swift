import Foundation

// What the user filed about the songs on a copy: where each one charted, and a note. It's kept per item in
// `collection_songs`, apart from the album info, whose track list is replaced whenever it's downloaded.

/// A song's best place on a chart: "#1 US 1965".
public struct ChartPosition: Hashable, Sendable {
    public var peak: Int
    /// "US", "UK", or another chart as typed; nil when the text didn't say.
    public var chart: String?
    public var year: Int?

    public init(peak: Int, chart: String? = nil, year: Int? = nil) { self.peak = peak; self.chart = chart; self.year = year }

    /// The positions in text like "1 USA - 10 UK 1965", "3 UK 1969 - 56 USA" or "7". A position without a year takes the
    /// next one's, else the one before. Nil when any of the text doesn't read as positions ("Grammy 1950").
    public static func parse(_ text: String) -> [ChartPosition]? {
        enum Token: Equatable { case number(String), word(String), dash, other }
        var tokens: [Token] = []
        for c in text.prefix(300) {
            if c.isWhitespace { tokens.append(.other) }
            else if ("0"..."9").contains(c) {
                if case .number(let n)? = tokens.last { tokens[tokens.count - 1] = .number(n + String(c)) } else { tokens.append(.number(String(c))) }
            } else if c.isLetter {
                if case .word(let w)? = tokens.last { tokens[tokens.count - 1] = .word(w + String(c)) } else { tokens.append(.word(String(c))) }
            } else { tokens.append("-–—".contains(c) ? .dash : .other) }
        }
        // Joining words say nothing ("3 USA 1982 y 97 en 1977").
        let filler: Set<String> = ["y", "and", "en", "in", "on", "the"]
        var i = 0
        func skip(dashes: Bool) {
            while i < tokens.count {
                switch tokens[i] {
                case .other: break
                case .dash where dashes: break
                case .word(let w) where filler.contains(w.lowercased()): break
                default: return
                }
                i += 1
            }
        }
        var found: [ChartPosition] = []
        while true {
            skip(dashes: true)
            guard i < tokens.count else { break }
            guard case .number(let digits) = tokens[i], digits.count <= 3, let peak = Int(digits), (1...300).contains(peak) else { return nil }
            i += 1
            skip(dashes: false)
            var words: [String] = []
            while i < tokens.count, case .word(let w) = tokens[i] { words.append(w); i += 1; skip(dashes: false) }
            var position = ChartPosition(peak: peak, chart: words.isEmpty ? nil : chartName(words.joined(separator: " ")))
            if i < tokens.count, case .number(let y) = tokens[i], y.count == 4, let year = Int(y), (1800...2100).contains(year) {
                position.year = year
                i += 1
                // "1969-70": the second half of a span of years, not another position.
                if i + 1 < tokens.count, tokens[i] == .dash, case .number(let half) = tokens[i + 1], half.count == 2,
                   Int(half) == (year + 1) % 100, tokens.dropFirst(i + 2).first(where: { $0 != .other }).map({ $0 == .dash }) ?? true { i += 2 }
            }
            found.append(position)
        }
        guard !found.isEmpty else { return nil }
        for k in found.indices where found[k].year == nil {
            found[k].year = found[(k + 1)...].lazy.compactMap(\.year).first ?? found[..<k].reversed().lazy.compactMap(\.year).first
        }
        return found
    }

    static func chartName(_ s: String) -> String {
        switch s.lowercased() {
        case "usa", "us", "uusa", "eeuu", "u s", "u s a": "US"
        case "uk", "gb", "u k": "UK"
        default: s.count <= 3 ? s.uppercased() : s.prefix(1).uppercased() + s.dropFirst()
        }
    }

    /// "#1 US · #10 UK (1965)", or "#1 US (1968) · #1 UK (1969)" when the years differ.
    public static func text(_ positions: [ChartPosition]) -> String {
        func one(_ p: ChartPosition) -> String { ["#\(p.peak)", p.chart].compactMap { $0 }.joined(separator: " ") }
        let years = Set(positions.map(\.year))
        if years.count == 1, let year = positions.first?.year {
            return positions.map(one).joined(separator: " · ") + " (\(year))"
        }
        return positions.map { one($0) + ($0.year.map { " (\($0))" } ?? "") }.joined(separator: " · ")
    }
}

/// A song on a copy as the user filed it.
public struct CollectionSong: Codable, Hashable, Sendable {
    public var disc: Int
    public var number: Int
    public var title: String
    public var artist: String?
    public var seconds: Int?
    /// Its chart positions, as typed: "1 USA - 10 UK 1965".
    public var chart: String?
    public var note: String?

    static let maxText = 1000

    public init(disc: Int, number: Int, title: String, artist: String? = nil, seconds: Int? = nil, chart: String? = nil, note: String? = nil) {
        self.disc = disc; self.number = number; self.title = title; self.artist = artist; self.seconds = seconds
        self.chart = chart; self.note = note
    }

    /// Text trimmed and cut, empty fields nil, numbers in range: as it's saved and read (rows are untrusted).
    func normalized() -> CollectionSong {
        func field(_ s: String?) -> String? { s.map { CollectionItem.clip($0, Self.maxText) }.flatMap { $0.isEmpty ? nil : $0 } }
        return CollectionSong(disc: min(max(disc, 1), 99), number: min(max(number, 1), 999), title: field(title) ?? "", artist: field(artist),
                              seconds: seconds.flatMap { (1...86_400).contains($0) ? $0 : nil }, chart: field(chart), note: field(note))
    }

    public var positions: [ChartPosition] { chart.flatMap(ChartPosition.parse) ?? [] }

    /// Its chart positions to show: tidied when they read as such, else as typed ("Grammy 1950").
    public var chartText: String? { chart.map { ChartPosition.parse($0).map(ChartPosition.text) ?? $0 } }

    public var entry: TracklistEntry {
        TracklistEntry(disc: disc, number: number, title: title, artist: artist ?? "", duration: seconds.map(Double.init))
    }

    // MARK: On a track list

    /// Who a track list says a song is by.
    static func artist(of row: AlbumTracklist.Row) -> String? {
        let name = switch row {
        case .owned(let t, let e): e.flatMap { $0.artist.isEmpty ? nil : $0.artist } ?? t.artist
        case .missing(let e): e.artist
        }
        return name.isEmpty ? nil : name
    }

    /// Who sings a song you have no file of, when it isn't the album's artist: what the track list says, else what's filed.
    public static func otherArtist(of entry: TracklistEntry, filed: CollectionSong? = nil, albumArtist: String) -> String? {
        let name = entry.artist.isEmpty ? filed?.artist ?? "" : entry.artist
        let key = TextNormalizer.normalize(name)
        return key.isEmpty || key == TextNormalizer.normalize(albumArtist) ? nil : name
    }

    /// The song to file for a row that has none yet.
    public init(row: AlbumTracklist.Row) {
        switch row {
        case .owned(let t, let e): self.init(disc: row.disc, number: e?.number ?? t.trackNo ?? 1, title: e?.title ?? t.title, artist: Self.artist(of: row))
        case .missing(let e): self.init(disc: e.disc, number: e.number, title: e.title, artist: Self.artist(of: row))
        }
    }

    /// Which filed song each row of a track list is, and the songs that aren't on it. The list usually comes from
    /// MusicBrainz or Discogs, in other words or another order, so a song goes by its title: the same one, first at the same
    /// place and then anywhere; else one spelled nearly the same at the same place. Never by its place alone.
    public static func lineUp(_ songs: [CollectionSong], with rows: [AlbumTracklist.Row]) -> (byRow: [String: CollectionSong], rest: [CollectionSong]) {
        struct Slot { var id: String; var disc: Int; var number: Int?; var full: String; var short: String }
        let slots = rows.map { row -> Slot in
            let (title, number): (String, Int?) = switch row {
            case .owned(let t, let e): (e?.title ?? t.title, e?.number ?? t.trackNo)
            case .missing(let e): (e.title, e.number)
            }
            return Slot(id: row.id, disc: row.disc, number: number, full: TextNormalizer.normalize(title), short: shortTitle(title))
        }
        var byRow: [String: CollectionSong] = [:]
        var left = songs.map { (song: $0, full: TextNormalizer.normalize($0.title), short: shortTitle($0.title)) }
        func take(_ matches: (Slot, (song: CollectionSong, full: String, short: String)) -> Bool) {
            for slot in slots where byRow[slot.id] == nil {
                guard let i = left.firstIndex(where: { matches(slot, $0) }) else { continue }
                byRow[slot.id] = left.remove(at: i).song
            }
        }
        func samePlace(_ s: Slot, _ song: CollectionSong) -> Bool { s.disc == song.disc && s.number == song.number }
        take { samePlace($0, $1.song) && !$0.full.isEmpty && $0.full == $1.full }
        take { !$0.full.isEmpty && $0.full == $1.full }
        take { samePlace($0, $1.song) && !$0.short.isEmpty && $0.short == $1.short }
        take { !$0.short.isEmpty && $0.short == $1.short }
        take { samePlace($0, $1.song) && isClose($0.short, $1.short) }
        take { isClose($0.short, $1.short) && min($0.short.count, $1.short.count) >= 8 }
        return (byRow, left.map(\.song))
    }

    /// The title without what's in brackets, or after "feat.": "Barbara Ann (Live)" is "barbara ann".
    static func shortTitle(_ title: String) -> String {
        var out = "", depth = 0
        for c in title {
            if "([".contains(c) { depth += 1 } else if ")]".contains(c) { depth = max(0, depth - 1) } else if depth == 0 { out.append(c) }
        }
        var words = TextNormalizer.normalize(out).split(separator: " ")
        if let feat = words.firstIndex(where: { ["feat", "ft", "featuring"].contains($0) }), feat > 0 { words = Array(words[..<feat]) }
        let short = words.joined(separator: " ")
        return short.isEmpty ? TextNormalizer.normalize(title) : short
    }

    /// A slip or two apart ("Put Your Hnad In The Hand"), more in a long title; titles with other numbers ("Part 1",
    /// "Part 2") never are.
    static func isClose(_ a: String, _ b: String) -> Bool {
        let limit = min(a.count, b.count) / 5
        guard limit > 0, a.filter(\.isNumber) == b.filter(\.isNumber) else { return false }
        return SearchIndex.editDistance(Array(a.utf8), Array(b.utf8), limit: limit) <= limit
    }
}

/// When a release came out, as much of it as is known: "1994", "1994-09" or "1994-09-20".
public struct ReleaseDate: Hashable, Sendable {
    public var year: Int
    public var month: Int?
    public var day: Int?

    public init?(year: Int, month: Int? = nil, day: Int? = nil) {
        guard (1000...9999).contains(year), month.map({ (1...12).contains($0) }) ?? (day == nil) else { return nil }
        if let month, let day {
            guard DateComponents(calendar: Calendar(identifier: .gregorian), year: year, month: month, day: day).isValidDate else { return nil }
        }
        self.year = year; self.month = month; self.day = day
    }

    public init?(string: String) {
        let parts = string.trimmingCharacters(in: .whitespaces).split(separator: "-", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { p in p.allSatisfy { ("0"..."9").contains($0) } ? Int(p) : nil }
        guard (1...3).contains(parts.count), numbers.count == parts.count, parts[0].count == 4, parts.dropFirst().allSatisfy({ (1...2).contains($0.count) })
        else { return nil }
        self.init(year: numbers[0], month: numbers.count > 1 ? numbers[1] : nil, day: numbers.count > 2 ? numbers[2] : nil)
    }

    public var string: String {
        ([String(format: "%04d", year)] + [month, day].compactMap { $0 }.map { String(format: "%02d", $0) }).joined(separator: "-")
    }

    /// "September 20, 1994", "September 1994", "1994".
    public var text: String {
        guard let month, let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day ?? 1, hour: 12)) else {
            return String(year)
        }
        return day == nil ? date.formatted(.dateTime.month(.wide).year()) : date.formatted(date: .long, time: .omitted)
    }
}

/// The user's own genres for a copy.
public enum CollectionGenres {
    static let maxCount = 20, maxLength = 100

    /// Split at ";" and ",", trimmed, without repeats.
    public static func parse(_ text: String) -> [String] { normalized(text.split(whereSeparator: { ";,\n".contains($0) }).map(String.init)) }

    /// The user's own genres, then the others.
    public static func merged(_ own: [String], _ others: [String]) -> [String] { normalized(own + others) }

    static func normalized(_ genres: [String]) -> [String] {
        var seen = Set<String>()
        return Array(genres.map { CollectionItem.clip($0, maxLength) }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }.prefix(maxCount))
    }

    static func encode(_ genres: [String]) -> String? {
        genres.isEmpty ? nil : (try? JSONEncoder().encode(genres)).map { String(decoding: $0, as: UTF8.self) }
    }

    static func decode(_ json: String?) -> [String] {
        json.flatMap { try? JSONDecoder().decode([String].self, from: Data($0.utf8)) }.map(normalized) ?? []
    }
}

// MARK: Database

extension Database {
    /// The songs filed for each item, by its id (untrusted: what doesn't decode is left out).
    public func collectionSongs() throws -> [String: [CollectionSong]] {
        guard try !columns(of: "collection_songs").isEmpty else { return [:] }
        let decoder = JSONDecoder()
        let rows = try query("SELECT item_id, data FROM collection_songs") { r -> (String, [CollectionSong])? in
            guard let id = r.string(0), let data = r.string(1), let songs = try? decoder.decode([CollectionSong].self, from: Data(data.utf8)) else { return nil }
            return (id, songs.map { $0.normalized() })
        }
        return Dictionary(rows.compactMap { $0 }, uniquingKeysWith: { a, _ in a })
    }

    /// The songs filed for one item.
    public func collectionSongs(itemID: String) throws -> [CollectionSong] {
        guard try !columns(of: "collection_songs").isEmpty else { return [] }
        return try query("SELECT data FROM collection_songs WHERE item_id=?", [.text(itemID)]) { r in
            r.string(0).flatMap { try? JSONDecoder().decode([CollectionSong].self, from: Data($0.utf8)) }?.map { $0.normalized() }
        }.compactMap { $0 }.first ?? []
    }

    /// The items with songs filed.
    public func collectionSongIDs() throws -> Set<String> {
        guard try !columns(of: "collection_songs").isEmpty else { return [] }
        return Set(try query("SELECT item_id FROM collection_songs") { $0.string(0) ?? "" })
    }

    /// Replaces the songs filed for an item (none: forgets them). The table is made by the first save, not on open: a
    /// library with nothing filed doesn't get it, and older versions leave it alone.
    public func saveCollectionSongs(_ songs: [CollectionSong], itemID: String) throws {
        guard !songs.isEmpty else {
            guard try !columns(of: "collection_songs").isEmpty else { return }
            try exec("DELETE FROM collection_songs WHERE item_id=?", [.text(itemID)])
            return
        }
        try exec("CREATE TABLE IF NOT EXISTS collection_songs(item_id TEXT PRIMARY KEY, data TEXT NOT NULL)")
        let data = try JSONEncoder().encode(songs.map { $0.normalized() })
        try exec("INSERT INTO collection_songs(item_id,data) VALUES(?,?) ON CONFLICT(item_id) DO UPDATE SET data=excluded.data",
                 [.text(itemID), .text(String(decoding: data, as: UTF8.self))])
    }
}
