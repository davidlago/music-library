import Foundation

// Typing in where songs charted: a song's positions as fields (US, UK, year, the rest), and an album's songs as rows to
// fill in. What's saved stays the text `ChartPosition.parse` reads ("1 US - 10 UK 1965").

/// A song's chart positions as the editor's fields, all as typed.
public struct ChartFields: Hashable, Sendable {
    /// The best place on the US and the UK chart.
    public var us = ""
    public var uk = ""
    /// When, for the US and UK places (and others without a year of their own).
    public var year = ""
    /// Places on other charts or in other years, as text ("1 Country 1978"), or text that isn't positions at all.
    public var other = ""

    public static let peaks = 1...300, years = 1890...2100

    public init(us: String = "", uk: String = "", year: String = "", other: String = "") {
        self.us = us; self.uk = uk; self.year = year; self.other = other
    }

    /// Splits filed text up. Nothing is lost: what the fields can't hold is in `other`.
    public init(_ chart: String?) {
        guard let chart, !chart.isEmpty else { return }
        guard var left = ChartPosition.parse(chart) else { other = chart; return }
        func take(_ name: String, year: Int??) -> ChartPosition? {
            guard let i = left.firstIndex(where: { $0.chart == name && (year == nil || year! == $0.year) }) else { return nil }
            return left.remove(at: i)
        }
        let first = take("US", year: nil)
        let second = take("UK", year: first.map(\.year))
        us = first.map { String($0.peak) } ?? ""
        uk = second.map { String($0.peak) } ?? ""
        year = ((first ?? second)?.year).map(String.init) ?? ""
        other = left.map(\.filed).joined(separator: " - ")
    }

    /// What to file: nil when there's nothing.
    public var text: String? {
        let us = Self.trim(us), uk = Self.trim(uk), year = Self.trim(year), other = Self.trim(other)
        var own = [us.isEmpty ? nil : "\(us) US", uk.isEmpty ? nil : "\(uk) UK"].compactMap { $0 }.joined(separator: " - ")
        if !own.isEmpty, !year.isEmpty { own += " \(year)" }
        var rest = other
        // A year typed for another chart alone.
        if own.isEmpty, !year.isEmpty, let p = ChartPosition.parse(other), p.allSatisfy({ $0.year == nil }) { rest += " \(year)" }
        let all = [own, rest].filter { !$0.isEmpty }.joined(separator: " - ")
        return all.isEmpty ? nil : all
    }

    /// What's wrong with the fields, in words; nil when they can be saved.
    public var problem: String? {
        let us = Self.trim(us), uk = Self.trim(uk), year = Self.trim(year), other = Self.trim(other)
        for (name, peak) in [("US", us), ("UK", uk)] where !peak.isEmpty && !(Self.number(peak).map(Self.peaks.contains) ?? false) {
            return "The \(name) place is a number from 1 to \(Self.peaks.upperBound)."
        }
        if !year.isEmpty, year.count != 4 || !(Self.number(year).map(Self.years.contains) ?? false) { return "The year has four digits, like 1965." }
        if other.isEmpty { return !year.isEmpty && us.isEmpty && uk.isEmpty ? "Add the place it reached in \(year)." : nil }
        if !(us + uk + year).isEmpty, ChartPosition.parse(other) == nil {
            return "Other charts are a place, a chart and a year, like 1 Country 1978. Anything else goes in the note."
        }
        return nil
    }

    private static func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
    private static func number(_ s: String) -> Int? { s.allSatisfy { ("0"..."9").contains($0) } ? Int(s) : nil }
}

extension ChartPosition {
    /// As it's typed: "1 Country 1978".
    var filed: String { [String(peak), chart, year.map(String.init)].compactMap { $0 }.joined(separator: " ") }
}

/// An album's songs to fill in: its track list with what's filed for each, then songs filed under other titles, and songs
/// the user adds. `songs` is what to save.
public struct SongSheet: Equatable, Sendable {
    public struct Row: Identifiable, Equatable, Sendable {
        public let id: Int
        public var disc: Int
        public var number: Int
        /// "A1" on a record, else the number.
        public var position: String
        public var title: String
        /// The title is the user's: not one from the release's track list.
        public var isOwn: Bool
        public var fields = ChartFields()
        public var note = ""
        /// Who sings it, from the track list: a song filed from here keeps it (it tells a compilation's songs apart).
        var artist: String?
        /// Its place in what was filed.
        var filed: Int?
        var start: Start?
        struct Start: Equatable, Sendable { var title: String; var fields: ChartFields; var note: String }
    }

    public private(set) var rows: [Row] = []
    private let filed: [CollectionSong]
    private var removed: Set<Int> = []
    private var nextID = 0

    /// `tracks`: the album's rows, empty when it has no track list (what's filed is the list then).
    public init(tracks: [AlbumTracklist.Row], filed: [CollectionSong]) {
        self.filed = filed
        guard !tracks.isEmpty else {
            for i in filed.indices { append(disc: filed[i].disc, number: filed[i].number, position: nil, title: filed[i].title, isOwn: true, filed: i) }
            return
        }
        let (byRow, rest) = CollectionSong.lineUp(filed, with: tracks)
        var used = Set<Int>()
        func index(_ song: CollectionSong) -> Int? {
            let i = filed.indices.first { !used.contains($0) && filed[$0] == song }
            if let i { used.insert(i) }
            return i
        }
        for row in tracks {
            let (title, number, position): (String, Int, String?) = switch row {
            case .owned(let t, let e): (e?.title ?? t.title, e?.number ?? t.trackNo ?? 1, e?.displayPosition)
            case .missing(let e): (e.title, e.number, e.displayPosition)
            }
            append(disc: row.disc, number: number, position: position, title: title, isOwn: false, filed: byRow[row.id].flatMap(index))
            rows[rows.count - 1].artist = CollectionSong.artist(of: row)
        }
        for song in rest where song.chart != nil || song.note != nil {
            append(disc: song.disc, number: song.number, position: nil, title: song.title, isOwn: true, filed: index(song))
        }
    }

    private mutating func append(disc: Int, number: Int, position: String?, title: String, isOwn: Bool, filed index: Int?) {
        var row = Row(id: nextID, disc: disc, number: number, position: position ?? String(number), title: title, isOwn: isOwn, filed: index)
        if let index { row.fields = ChartFields(filed[index].chart); row.note = filed[index].note ?? "" }
        row.start = Row.Start(title: title, fields: row.fields, note: row.note)
        nextID += 1
        rows.append(row)
    }

    /// A blank song after the last one, for the user to name.
    @discardableResult
    public mutating func addSong() -> Int {
        let disc = rows.map(\.disc).max() ?? 1
        let number = min((rows.filter { $0.disc == disc }.map(\.number).max() ?? 0) + 1, 999)
        append(disc: disc, number: number, position: nil, title: "", isOwn: true, filed: nil)
        return rows[rows.count - 1].id
    }

    /// Takes a song of the user's off the list.
    public mutating func remove(_ id: Row.ID) {
        guard let i = rows.firstIndex(where: { $0.id == id && $0.isOwn }) else { return }
        if let f = rows[i].filed { removed.insert(f) }
        rows.remove(at: i)
    }

    public subscript(id: Row.ID) -> Row? {
        get { rows.first { $0.id == id } }
        set { if let newValue, let i = rows.firstIndex(where: { $0.id == id }) { rows[i] = newValue } }
    }

    /// The songs to file: those that were, with the changes, and the ones filled in now. Fields that weren't touched keep
    /// the text they were filed with.
    public var songs: [CollectionSong] {
        var songs: [CollectionSong?] = filed
        for i in removed { songs[i] = nil }
        func text(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
        for row in rows where row.title != row.start?.title || row.fields != row.start?.fields || row.note != row.start?.note {
            let title = text(row.title)
            var song = row.filed.flatMap { songs[$0] } ?? CollectionSong(disc: row.disc, number: row.number, title: title, artist: row.artist)
            if row.isOwn, !title.isEmpty { song.title = title }
            if row.fields != row.start?.fields { song.chart = row.fields.text }
            if row.note != row.start?.note { song.note = text(row.note).isEmpty ? nil : text(row.note) }
            if let f = row.filed { songs[f] = song; continue }
            guard !title.isEmpty, row.isOwn || song.chart != nil || song.note != nil else { continue }
            songs.append(song)
        }
        return songs.compactMap { $0?.normalized() }
    }

    public var hasChanges: Bool { songs != filed.map { $0.normalized() } }

    /// The first row that can't be saved, and why.
    public var problem: (row: Row.ID, text: String)? {
        for row in rows {
            // What was filed that way can stay.
            if row.fields != row.start?.fields, let problem = row.fields.problem { return (row.id, problem) }
            if row.isOwn, row.title.allSatisfy(\.isWhitespace), row.fields.text != nil || !row.note.allSatisfy(\.isWhitespace) {
                return (row.id, "Name the song.")
            }
        }
        return nil
    }

    /// How many songs have a chart position.
    public var chartedCount: Int { rows.filter { $0.fields.text != nil }.count }

    public static func == (a: SongSheet, b: SongSheet) -> Bool { a.rows == b.rows && a.removed == b.removed && a.filed == b.filed }
}
