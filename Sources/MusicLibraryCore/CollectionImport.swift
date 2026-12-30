import Foundation

// Importing a collection filed in another program (Music Collector, `MusicCollectorFile`) as items of the physical
// collection. It only ever adds: what's already in the collection isn't changed, an album imported before is left out
// (items take their id from the album's), and a number already in use is never given to a second item.
//
// The label on the shelf is whatever the user typed ("CD 12", "LP 0361", "OR 1"), but this app has one series of numbers
// for CDs and one for records. `CollectionImporter.prefixes` lists the prefixes the file really has, and the user says how
// each is numbered: an offset added to its numbers, so "OR 1" can become Vinyl #10,001.
//
// Importing the same file again also fills in what an earlier version of this importer didn't read (`ImportFill`): only
// what's still blank on the items it added.
//
// The file's own details come first. Looking the albums up afterwards (`CollectionImportMatcher`) fills in the rest.

/// A prefix found on the labels ("LP" in "LP 0361"), for the medium its albums are.
public struct ImportPrefix: Identifiable, Hashable, Sendable {
    public var series: StickerSeries
    /// Uppercased; "" for labels that are only a number.
    public var prefix: String
    public var count: Int
    public var lowest: Int
    public var highest: Int
    /// One of its albums: "101 Strings Orchestra – Exitos de Burt Bacharach".
    public var example: String

    public var id: String { "\(series.rawValue) \(prefix)" }
}

/// How the import is done: what the user chose.
public struct ImportOptions: Hashable, Sendable {
    /// Added to a prefix's numbers, by `ImportPrefix.id`; nil imports its albums without a number.
    public var offsets: [String: Int?]
    /// The field holds the user's shelf labels. Off, it's kept as the catalog number it's named after.
    public var hasShelfLabels = true
    /// Entries for the discs of one set (same label, same title but for "CD 1", "Disc 2") become one item.
    public var combinesSets = true
    public var includesPrices = true

    public init(offsets: [String: Int?] = [:]) { self.offsets = offsets }
}

/// What looking an imported item up on the internet goes by, and how it went. Kept in `import_lookups` until it's done.
public struct ImportLookup: Codable, Hashable, Sendable {
    public enum State: String, Codable, Sendable { case waiting, found, notFound }
    /// How sure the match is: the very edition, or only the album (its edition stays unknown).
    public enum Certainty: String, Codable, Sendable { case edition, album }

    public var itemID: String
    /// The title and artist imported: the item keeps the user's own if they changed since.
    public var album: String
    public var artist: String
    public var medium: String
    public var barcode: String?
    /// Track starts, then the lead-out, of a CD read in a drive.
    public var offsets: [Int]?
    public var trackCount: Int?
    /// The item is one disc of a set filed under its own number.
    public var isPartOfSet = false
    public var state = State.waiting
    public var certainty: Certainty?
    public var hasCover = false
    public var checkedAt: Date?

    public var toc: CDTOC? {
        guard let offsets, let leadout = offsets.last else { return nil }
        return CDTOC(offsets: Array(offsets.dropLast()), leadout: leadout)
    }
}

/// Details in the file for an item imported before. Each is only taken where the item has none.
public struct ImportFill: Hashable, Sendable {
    public var itemID: String
    public var genres: [String] = []
    public var rating: Int?
    public var releasedOn: ReleaseDate?
    /// The whole notes, for an item that has only their beginning.
    public var notes: String?
    /// The songs as filed, for an item that has none.
    public var songs: [CollectionSong] = []

    public var isEmpty: Bool { genres.isEmpty && rating == nil && releasedOn == nil && notes == nil && songs.isEmpty }

    /// What of this `item` lacks.
    func missing(from item: CollectionItem, hasSongs: Bool) -> ImportFill {
        var fill = self
        if !item.genres.isEmpty { fill.genres = [] }
        if item.rating != nil { fill.rating = nil }
        // The date is of the year in the file: not for an item whose year was changed since.
        if item.releasedOn != nil || (item.year != nil && item.year != releasedOn?.year) { fill.releasedOn = nil }
        if let whole = notes, let have = item.notes {
            // Notes were cut at 10,000 characters before 1.44.
            if have.count >= whole.count || have.count < CollectionItem.maxNotesColumn - 100 || !whole.hasPrefix(have) { fill.notes = nil }
        }
        if hasSongs { fill.songs = [] }
        return fill
    }

    func applied(to item: CollectionItem) -> CollectionItem {
        var item = item
        if !genres.isEmpty { item.genres = genres }
        if let rating { item.rating = rating }
        if let releasedOn { item.releasedOn = releasedOn }
        if let notes { item.notes = notes }
        return item
    }
}

/// An import worked out but not saved: what the import sheet shows.
public struct ImportPlan: Sendable {
    public var items: [CollectionItem] = []
    public var lookups: [ImportLookup] = []
    /// The songs as filed, by item id.
    public var songs: [String: [CollectionSong]] = [:]
    /// What the file has that items imported before lack.
    public var fills: [ImportFill] = []
    /// Track lists and genres from the file, by album key.
    public var infos: [String: AlbumInfo] = [:]
    /// Albums that aren't CDs or records, by their format's name there.
    public var skipped: [(format: String, count: Int)] = []
    /// Already imported before.
    public var alreadyImported = 0
    /// Entries that became part of another one's item (`ImportOptions.combinesSets`).
    public var combined = 0
    /// Numbers two different prefixes would share: the offsets have to change.
    public var clashes: [Sticker] = []
    /// Numbers several of the file's own albums have under the same prefix. They're imported as they are.
    public var repeated: [Sticker] = []
    /// Items left without a number because one in the collection has it; it's in their notes.
    public var taken = 0

    public func count(_ medium: CollectionMedium) -> Int { items.filter { $0.medium == medium }.count }

    /// Songs with chart positions that saving this adds.
    public var chartedSongs: Int {
        songs.values.reduce(0) { $0 + $1.filter { $0.chart != nil }.count } + fills.reduce(0) { $0 + $1.songs.filter { $0.chart != nil }.count }
    }

    public var isEmpty: Bool { items.isEmpty && fills.isEmpty }
}

public enum CollectionImporter {
    /// The distance between suggested offsets.
    public static let offsetStep = 10_000
    /// More prefixes than a shelf has: the field holds real catalog numbers ("CK 64935"), not labels.
    static let maxPrefixes = 12

    // MARK: Labels

    struct Label: Hashable {
        var prefix: String
        var number: Int
        var text: String
    }

    /// "LP 0361" → LP, 361; "CD#12"; "12". Nil without a number at the end, or one too large.
    static func label(_ text: String) -> Label? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = String(t.reversed().prefix { ("0"..."9").contains($0) }.reversed())
        guard (1...7).contains(digits.count), let n = Int(digits), n > 0 else { return nil }
        let prefix = t.dropLast(digits.count).trimmingCharacters(in: CharacterSet(charactersIn: " #.-–_:/").union(.whitespaces))
        guard prefix.count <= 20 else { return nil }
        return Label(prefix: prefix.uppercased(), number: n, text: t)
    }

    /// The medium a format's name says; nil when it doesn't (the user names the formats).
    static func medium(ofFormat name: String) -> CollectionMedium? {
        let n = " " + TextNormalizer.normalize(name) + " "
        if n.contains("vinyl") || n.contains("vinilo") || n.contains(" lp ") || n.contains("record ") && !n.contains("recording")
            || ["12\"", "10\"", "7\""].contains(where: name.contains) { return .vinyl }
        if n.contains(" cd ") || n.contains("sacd") || n.contains("compact disc") || n.contains(" cd r ") { return .cd }
        return nil
    }

    private struct Entry {
        var album: MusicCollectorAlbum
        var medium: CollectionMedium
        var label: Label?
    }

    /// The file's CDs and records. A label's prefix settles what its format doesn't: an album with no format, or filed
    /// as a CD, whose label starts as nearly all the records' do is a record.
    private static func entries(_ file: MusicCollectorFile, labels: Bool) -> (entries: [Entry], skipped: [String: Int]) {
        var votes: [String: [CollectionMedium: Int]] = [:]
        let parsed = file.albums.map { (album: $0, medium: medium(ofFormat: $0.format), label: labels ? label($0.catalogNumber) : nil) }
        for p in parsed {
            if let medium = p.medium, let prefix = p.label?.prefix, !prefix.isEmpty { votes[prefix, default: [:]][medium, default: 0] += 1 }
        }
        let settled = votes.compactMapValues { counts -> CollectionMedium? in
            let total = counts.values.reduce(0, +)
            return counts.first { Double($0.value) >= 0.95 * Double(total) }?.key
        }
        var entries: [Entry] = [], skipped: [String: Int] = [:]
        for p in parsed {
            guard let medium = p.label.flatMap({ settled[$0.prefix] }) ?? p.medium,
                  !p.album.title.isEmpty || !p.album.artists.isEmpty else {
                skipped[p.album.format.isEmpty ? "No format" : p.album.format, default: 0] += 1
                continue
            }
            entries.append(Entry(album: p.album, medium: medium, label: p.label))
        }
        return (entries, skipped)
    }

    /// Every prefix on the file's labels, CDs first, most used first.
    public static func prefixes(_ file: MusicCollectorFile) -> [ImportPrefix] {
        var found: [String: ImportPrefix] = [:]
        for e in entries(file, labels: true).entries {
            guard let label = e.label, let series = e.medium.series else { continue }
            var p = found["\(series.rawValue) \(label.prefix)"]
                ?? ImportPrefix(series: series, prefix: label.prefix, count: 0, lowest: label.number, highest: label.number,
                                example: [MusicCollectorNames.credit(e.album.artists), e.album.title].filter { !$0.isEmpty }.joined(separator: " – "))
            p.count += 1
            p.lowest = min(p.lowest, label.number)
            p.highest = max(p.highest, label.number)
            found[p.id] = p
        }
        return found.values.sorted { ($0.series, -$0.count, $0.prefix) < ($1.series, -$1.count, $1.prefix) }
    }

    /// Where to start from: each series' most used prefix keeps its numbers, and the next ones start at 10,000, 20,000…
    /// (further along when a prefix has more numbers than that).
    public static func suggestedOptions(for prefixes: [ImportPrefix]) -> ImportOptions {
        var options = ImportOptions()
        options.hasShelfLabels = !prefixes.isEmpty && prefixes.count <= maxPrefixes
        for series in StickerSeries.allCases {
            var next = 0
            for p in prefixes where p.series == series {
                options.offsets[p.id] = next + p.highest <= Sticker.maxNumber ? .some(next) : .some(nil)
                next += (p.highest / offsetStep + 1) * offsetStep
            }
        }
        return options
    }

    // MARK: Sets

    /// The title without the disc it names at the end ("(CD 1)", "- Disc 2", "Cd-1", "[cd2 Of 2]", "(1)", "(Bonus Cd)"),
    /// and the disc's number (99 for a bonus disc).
    static func splitDisc(_ title: String) -> (title: String, disc: Int?) {
        let patterns = [#"[\s\-–,:]*[\(\[]?\s*\b(?:cd|disc|disk|disco)\s*[-#.]?\s*(\d{1,2})\b.*$"#, #"\s*[\(\[](\d)[\)\]]\s*$"#,
                        #"\s*[\(\[]\s*bonus\s+(?:cd|disc|disk)\s*[\)\]]\s*$"#]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let m = regex.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)),
                  let whole = Range(m.range, in: title), whole.lowerBound > title.startIndex else { continue }
            let disc = m.numberOfRanges > 1 ? Range(m.range(at: 1), in: title).flatMap { Int(title[$0]) } : 99
            return (String(title[..<whole.lowerBound]).trimmingCharacters(in: .whitespaces), disc)
        }
        return (title, nil)
    }

    private static func trackTitles(_ a: MusicCollectorAlbum) -> [String] {
        a.discs.flatMap(\.tracks).map { TextNormalizer.normalize($0.title) }
    }

    /// Entries grouped into items: the discs of a set filed one by one under the same label together, in disc order.
    /// Two entries with the same songs are two copies, and stay apart.
    private static func grouped(_ entries: [Entry], combining: Bool) -> [[Entry]] {
        guard combining else { return entries.map { [$0] } }
        var order: [String] = [], groups: [String: [Entry]] = [:]
        for (i, e) in entries.enumerated() {
            var key = "\(i)"
            if let label = e.label {
                let base = TextNormalizer.normalize(splitDisc(e.album.title).title)
                key = [e.medium.rawValue, label.prefix, "\(label.number)", MusicCollectorNames.credit(e.album.artists).lowercased(), base]
                    .joined(separator: "\u{1}")
                if let same = groups[key], same.contains(where: { trackTitles($0.album) == trackTitles(e.album) }) { key += "\u{1}\(i)" }
            }
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(e)
        }
        return order.compactMap { key in
            groups[key]?.enumerated().sorted {
                (splitDisc($0.element.album.title).disc ?? 98, $0.offset) < (splitDisc($1.element.album.title).disc ?? 98, $1.offset)
            }.map(\.element)
        }
    }

    // MARK: Plan

    public static func plan(_ file: MusicCollectorFile, options: ImportOptions, existing: [CollectionItem],
                            existingSongs: Set<String> = [], now: Date = Date()) -> ImportPlan {
        var plan = ImportPlan()
        let (entries, skipped) = entries(file, labels: options.hasShelfLabels)
        plan.skipped = skipped.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map { ($0.key, $0.value) }
        let byID = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), used = Set(existing.compactMap(\.sticker))
        var owners: [Sticker: Set<String>] = [:], counts: [Sticker: Int] = [:]
        for group in grouped(entries, combining: options.combinesSets) {
            guard let first = group.first else { continue }
            let id = itemID(first.album)
            let discs = group.flatMap { $0.album.discs.filter { !$0.tracks.isEmpty } }
            var item = item(id: id, group: group, options: options, now: now)
            if let known = byID[id] ?? group.lazy.compactMap({ byID[itemID($0.album)] }).first {
                plan.alreadyImported += 1
                let fill = ImportFill(itemID: known.id, genres: item.genres, rating: item.rating, releasedOn: item.releasedOn, notes: item.notes,
                                      songs: songs(discs)).missing(from: known, hasSongs: existingSongs.contains(known.id))
                if known.isEditable, !fill.isEmpty { plan.fills.append(fill) }
                continue
            }
            plan.combined += group.count - 1
            plan.songs[id] = songs(discs)
            if let label = first.label, let series = item.medium.series {
                let prefixID = "\(series.rawValue) \(label.prefix)"
                if let offset = options.offsets[prefixID] ?? .some(0), let sticker = Sticker(series: series, number: label.number + offset) {
                    if used.contains(sticker) {
                        plan.taken += 1
                        item.notes = [item.notes, "Label in Music Collector: \(label.text)"].compactMap { $0 }.joined(separator: "\n")
                    } else {
                        item.stickerNumber = sticker.number
                        owners[sticker, default: []].insert(prefixID)
                        counts[sticker, default: 0] += 1
                    }
                }
            }
            if plan.infos[item.albumKey] == nil { plan.infos[item.albumKey] = info(for: item, discs: discs, genres: group.flatMap(\.album.genres)) }
            plan.lookups.append(ImportLookup(
                itemID: id, album: item.album, artist: item.artist, medium: item.medium.rawValue, barcode: item.barcode,
                offsets: discs.count == 1 && discs[0].toc != nil ? discs[0].offsets : nil, trackCount: item.trackCount,
                isPartOfSet: group.count == 1 && splitDisc(first.album.title).disc != nil))
            plan.items.append(item)
        }
        plan.clashes = owners.filter { $0.value.count > 1 }.keys.sorted()
        plan.repeated = counts.filter { $0.value > 1 && owners[$0.key]?.count == 1 }.keys.sorted()
        return plan
    }

    static func itemID(_ album: MusicCollectorAlbum) -> String { "clz-" + album.id }

    private static func item(id: String, group: [Entry], options: ImportOptions, now: Date) -> CollectionItem {
        let first = group[0].album, albums = group.map(\.album)
        let title = group.count > 1 ? splitDisc(first.title).title : first.title
        var item = CollectionItem(id: id, medium: group[0].medium, album: CollectionItem.clip(title, CollectionItem.maxTitle),
                                  artist: CollectionItem.clip(MusicCollectorNames.credit(first.artists), CollectionItem.maxTitle),
                                  now: albums.compactMap(\.addedAt).min().map { min($0, now) } ?? now)
        item.updatedAt = now
        item.year = albums.lazy.compactMap(\.year).first
        item.releasedOn = albums.lazy.compactMap(\.releasedOn).first { $0.year == item.year }
        item.rating = albums.lazy.compactMap(\.rating).first
        item.genres = genres(albums.flatMap(\.genres))
        item.recordLabel = albums.lazy.compactMap { CollectionDraft.field($0.recordLabel) }.first
        if !options.hasShelfLabels { item.catalogNumber = CollectionDraft.field(first.catalogNumber) }
        item.barcode = albums.lazy.compactMap { barcode($0.barcode) }.first
        let discs = albums.flatMap(\.discs).filter { !$0.tracks.isEmpty }
        item.discCount = (1...99).contains(discs.count) ? discs.count : nil
        let tracks = discs.reduce(0) { $0 + $1.tracks.count }
        item.trackCount = (1...999).contains(tracks) ? tracks : nil
        item.purchasedOn = albums.lazy.compactMap(\.purchasedOn).first
        if options.includesPrices {
            let prices = albums.compactMap(\.price)
            item.price = prices.isEmpty ? nil : prices.reduce(0, +)
        }
        let notes = CreditDerivation.dedupe(albums.map { $0.notes.trimmingCharacters(in: .whitespacesAndNewlines) }).joined(separator: "\n\n")
        item.notes = notes.isEmpty ? nil : notes
        return item.normalized()
    }

    /// Genres typed together in one ("Rock; Pop") count as each.
    private static func genres(_ names: [String]) -> [String] { CollectionGenres.normalized(names.flatMap(CollectionGenres.parse)) }

    /// The songs of an item's discs, in order.
    private static func songs(_ discs: [MusicCollectorAlbum.Disc]) -> [CollectionSong] {
        discs.prefix(99).enumerated().flatMap { d, disc in
            disc.tracks.prefix(999).enumerated().map { n, t in
                CollectionSong(disc: d + 1, number: n + 1, title: t.title, artist: t.artists.isEmpty ? nil : MusicCollectorNames.credit(t.artists),
                               seconds: t.seconds, chart: t.chart, note: t.note).normalized()
            }
        }
    }

    /// The barcode's digits. A 12-digit one often lost its leading zero to a spreadsheet or a scanner: it's put back when
    /// the check digit says so.
    static func barcode(_ s: String) -> String? {
        guard let digits = CollectionDraft.barcode(s) else { return nil }
        return digits.count == 11 && hasValidCheckDigit("0" + digits) ? "0" + digits : digits
    }

    static func hasValidCheckDigit(_ digits: String) -> Bool {
        let values = digits.compactMap(\.wholeNumberValue)
        guard values.count == digits.count, values.count >= 8, let check = values.last else { return false }
        let sum = values.dropLast().reversed().enumerated().reduce(0) { $0 + $1.element * ($1.offset % 2 == 0 ? 3 : 1) }
        return (10 - sum % 10) % 10 == check
    }

    /// The file's track list and genres. Its date is long past, so the album's info is still downloaded; the track list
    /// stays when the download has none (`AlbumInfo.keepingTracks`).
    private static func info(for item: CollectionItem, discs: [MusicCollectorAlbum.Disc], genres: [String]) -> AlbumInfo {
        var info = AlbumInfo(title: item.album)
        info.fetchedAt = Date(timeIntervalSince1970: 0)
        info.genres = Array(Self.genres(genres).prefix(6))
        for (d, disc) in discs.prefix(99).enumerated() {
            for (n, t) in disc.tracks.prefix(999).enumerated() {
                let artist = t.artists.isEmpty ? "" : MusicCollectorNames.credit(t.artists)
                info.tracklist.append(TracklistEntry(disc: d + 1, number: n + 1, title: CollectionItem.clip(t.title, CollectionItem.maxTitle),
                                                     artist: artist, duration: t.seconds.map(Double.init)))
            }
        }
        return info
    }
}

extension AlbumInfo {
    /// This info, just downloaded, with the track list and genres known before (from an imported file) where it has none.
    public func keepingTracks(of old: AlbumInfo?) -> AlbumInfo {
        guard let old else { return self }
        var info = self
        if info.tracklist.isEmpty { info.tracklist = old.tracklist }
        if info.genres.isEmpty { info.genres = old.genres }
        return info
    }
}

// MARK: Database

extension Database {
    /// Saves an import in one transaction: items that aren't there yet, their songs and track lists where the album has no
    /// info, what's left to look up, and what the file has that items imported before lack (`ImportPlan.fills`, checked
    /// again against the items as they are now). Nothing filled in already changes. Returns how many items were added.
    @discardableResult
    public func saveImport(_ plan: ImportPlan) throws -> Int {
        try transaction {
            // Made here, not on open: a library nothing was imported into doesn't get it.
            try exec("CREATE TABLE IF NOT EXISTS import_lookups(item_id TEXT PRIMARY KEY, data TEXT NOT NULL)")
            let present = Dictionary(try collectionItems().items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let new = plan.items.filter { present[$0.id] == nil }
            for item in new {
                try writeCollectionItem(item)
                if let songs = plan.songs[item.id], !songs.isEmpty { try saveCollectionSongs(songs, itemID: item.id) }
            }
            let withSongs = try collectionSongIDs()
            for fill in plan.fills {
                guard let item = present[fill.itemID], item.isEditable else { continue }
                let fill = fill.missing(from: item, hasSongs: withSongs.contains(item.id))
                // Not an edit of the user's: `updatedAt` stays, as for the linker's changes.
                let filled = fill.applied(to: item)
                if filled != item { try writeCollectionItem(filled) }
                if !fill.songs.isEmpty { try saveCollectionSongs(fill.songs, itemID: item.id) }
            }
            let ids = Set(new.map(\.id)), keys = Set(new.map(\.albumKey))
            let known = Set(try query("SELECT key FROM album_info") { $0.string(0) ?? "" })
            for key in keys.subtracting(known) { if let info = plan.infos[key] { try saveAlbumInfo(key: key, info) } }
            try saveImportLookups(plan.lookups.filter { ids.contains($0.itemID) })
            try projectLegacyOwnership(keys: keys)
            return new.count
        }
    }

    /// Every imported item's lookup (untrusted: what doesn't decode is left out); none in a library without an import.
    public func importLookups() throws -> [ImportLookup] {
        guard try !columns(of: "import_lookups").isEmpty else { return [] }
        return try query("SELECT data FROM import_lookups ORDER BY rowid") { r in
            r.string(0).flatMap { try? JSONDecoder().decode(ImportLookup.self, from: Data($0.utf8)) }
        }.compactMap { $0 }
    }

    func saveImportLookups(_ lookups: [ImportLookup]) throws {
        for l in lookups {
            try exec("INSERT INTO import_lookups(item_id,data) VALUES(?,?) ON CONFLICT(item_id) DO UPDATE SET data=excluded.data",
                     [.text(l.itemID), .text(String(decoding: try JSONEncoder().encode(l), as: UTF8.self))])
        }
    }

    /// Has the albums nothing was found for looked up again.
    public func retryImportLookups() throws {
        try saveImportLookups(try importLookups().filter { $0.state == .notFound }.map { var l = $0; l.state = .waiting; return l })
    }

    /// Fills imported items in with what was found, each as it is now: only blank fields, the title and artist only while
    /// they're the imported ones, and a cover only when it has none. Returns the items as saved, for those that changed.
    @discardableResult
    public func applyImportMatches(_ matches: [ImportMatch], root: URL, at date: Date = Date()) throws -> [CollectionItem] {
        var written: [URL] = []
        do {
            return try transaction {
                let current = Dictionary(try collectionItems().items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                var changed: [CollectionItem] = [], keys = Set<String>()
                for match in matches {
                    // Removed meanwhile: nothing to look up any more.
                    guard let item = current[match.lookup.itemID], item.isEditable else {
                        try exec("DELETE FROM import_lookups WHERE item_id=?", [.text(match.lookup.itemID)])
                        continue
                    }
                    var filled = match.applied(to: item)
                    if filled.coverFile == nil, let cover = match.cover, ImageBytes.isJPEG(cover) {
                        let file = try CollectionCovers.write(cover, itemID: item.id, root: root)
                        if let url = CollectionCovers.url(file, root: root) { written.append(url) }
                        filled.coverFile = file
                    }
                    if filled != item {
                        filled.updatedAt = date
                        try writeCollectionItem(filled)
                        keys.formUnion([item.albumKey, filled.albumKey])
                        if item.albumKey != filled.albumKey { try moveImportedInfo(from: item.albumKey, to: filled.albumKey) }
                        changed.append(filled)
                    }
                    try saveImportLookups([match.lookup])
                }
                try projectLegacyOwnership(keys: keys)
                return changed
            }
        } catch {
            for url in written { try? FileManager.default.removeItem(at: url) }
            throw error
        }
    }

    /// The info of an album renamed by a match goes with it, unless the new name has its own or others still use the old.
    func moveImportedInfo(from old: String, to new: String) throws {
        let taken = try !query("SELECT 1 FROM album_info WHERE key=?", [.text(new)]) { _ in () }.isEmpty
        let shared = try !query("SELECT 1 FROM collection_items WHERE album_key=? LIMIT 1", [.text(old)]) { _ in () }.isEmpty
        if !taken { try exec("INSERT INTO album_info(key,json,fetched_at) SELECT ?,json,fetched_at FROM album_info WHERE key=?", [.text(new), .text(old)]) }
        if !shared { try exec("DELETE FROM album_info WHERE key=? AND fetched_at=0", [.text(old)]) }
    }
}

enum ImageBytes {
    static func isJPEG(_ d: Data) -> Bool { d.starts(with: [0xFF, 0xD8, 0xFF]) }
}
