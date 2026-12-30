import Foundation
import Testing
@testable import MusicLibraryCore

/// Writes a Music Collector file the way the real one (version 340) is laid out, with made-up albums.
private struct MUCWriter {
    enum V { case int(Int), text(String), bool(Bool), double(Double), extended(Double), date(Double), none, list([V]) }
    struct Album {
        var title: String, artist = 1, format = 1, label = "", year = 0, genre = 1, recordLabel = 1
        var barcode = "", price = 0.0, notes = ""
        var rating = 0, month = 0, day = 0
        /// Each song's value of the user's own field (1-based into `values`), by its place on the first disc.
        var values: [Int: Int] = [:]
        var discs: [(title: String, tracks: [String], offsets: [Int], file: String)] = [("", ["One", "Two"], [], "")]
        var id = UUID()
    }

    static func data(_ v: V) -> Data {
        func le<T: FixedWidthInteger>(_ n: T) -> Data { withUnsafeBytes(of: n.littleEndian) { Data($0) } }
        switch v {
        case .int(let n):
            if let b = Int8(exactly: n) { return Data([2]) + le(b) }
            if let b = Int16(exactly: n) { return Data([3]) + le(b) }
            return Data([4]) + le(Int32(n))
        case .text(let s):
            let units = Array(s.utf16)
            return data(.int(units.count)) + units.reduce(into: Data()) { $0 += le($1) }
        case .bool(let b): return Data([b ? 9 : 8])
        case .double(let d): return Data([21]) + le(d.bitPattern)
        case .extended(let d):
            let e = d == 0 ? 0 : Int(d.exponent), m = d == 0 ? 0 : UInt64(scalbn(d.significand, 52)) << 11
            return Data([5]) + le(m) + le(UInt16(d == 0 ? 0 : e + 16383))
        case .date(let d): return Data([17]) + le(d.bitPattern)
        case .none: return Data([13])
        case .list(let l): return l.reduce(into: Data([1])) { $0 += data($1) } + Data([0])
        }
    }

    static func table(_ names: [String], length: Int, sort: [String]? = nil) -> V {
        .list(names.enumerated().flatMap { i, name -> [V] in
            var r = [V](repeating: .int(0), count: length)
            r[0] = .int(i + 1); r[4] = .bool(true); r[6] = .text(name)
            if let sort { r[9] = .text(sort[i]) }
            return r
        })
    }

    static let artists = ["ROLLING STONES, THE", "VA", "JOHN DENVER", "Čechomor", "ERIC BENET"]
    static let sorts = ["Rolling Stones, The", "", "Denver, John", "Čechomor", "ERIC BENET"]

    static let charts = ["1 USA - 10 UK 1965", "3 UK 1969 - 56 USA", "Grammy 1950", ".."]

    static func file(_ albums: [Album], version: Int = 340, values: [String] = charts) -> Data {
        var root: [V] = [.text("Collectorz.com"), .text("Music"), .int(version), .none]
        for section in 0..<30 {
            switch section {
            case 2: root.append(.list([.int(93), .text("Posicion en listas")]))
            case 22: root.append(table(["Jim Keltner drums"], length: 11))
            case 25: root.append(table(values, length: 16))
            case 4: root.append(table(["Decca"], length: 11))
            case 5: root.append(table(["Rock; Pop"], length: 9))
            case 10: root.append(table(["CD", "Vinyl", "Archivos"], length: 9))
            case 11: root.append(table(["1994", "1971"], length: 9))
            case 24: root.append(table(artists, length: 13, sort: sorts))
            default: root.append(.list([.int(section), .text("x")]))
            }
        }
        root.append(.list(albums.flatMap(record)))
        return root.reduce(into: Data()) { $0 += data($1) }
    }

    private static func record(_ a: Album) -> [V] {
        var r = [V](repeating: .int(0), count: 80)
        r[9] = .int(a.month); r[10] = .int(a.day); r[22] = .int(a.rating)
        r[2] = .text("{\(a.id.uuidString)}"); r[6] = .text(a.title); r[8] = .int(a.year)
        r[14] = .list([.int(a.artist)]); r[15] = .list([.int(a.genre)]); r[21] = .text(a.notes)
        r[24] = .int(a.recordLabel); r[25] = .text(a.label); r[35] = .int(a.format)
        r[38] = .int(1); r[39] = .int(3); r[40] = .int(9)
        r[41] = .extended(a.price); r[53] = .text(a.barcode); r[74] = .date(40_000.5)
        r[62] = .list(a.discs.flatMap { disc -> [V] in
            var d = [V](repeating: .int(0), count: 51)
            d[6] = .text(disc.title)
            d[46] = .text(disc.offsets.map(String.init).joined(separator: " "))
            d[41] = .list(disc.tracks.enumerated().flatMap { n, title -> [V] in
                var t = [V](repeating: .int(0), count: 47)
                t[7] = .text(title); t[15] = .list([.int(a.artist)]); t[39] = .text(disc.file); t[43] = .int(200 + n); t[45] = .int(n + 1)
                if let v = a.values[n] { t[32] = .list([.int(v)]); t[29] = .list([.int(3)]); t[31] = .list([.int(1)]); t[22] = .text("Live") }
                return t
            })
            return d
        })
        return r
    }
}

private func parse(_ albums: [MUCWriter.Album]) throws -> MusicCollectorFile { try MusicCollectorFile.read(MUCWriter.file(albums)) }

private func edition(_ id: Int = 1, _ title: String, _ artist: String, medium: CollectionMedium? = .cd, tracks: Int = 2, barcode: String = "",
                     label: String = "", date: String = "", catalog: String = "") -> CollectionEdition {
    let uuid = String(format: "00000000-0000-4000-8000-%012d", id)
    return CollectionEdition(id: uuid, title: title, artist: artist, date: date, country: "GB", recordLabel: label, catalogNumber: catalog,
                             barcode: barcode, formatDetail: "", discCount: 1, trackCount: tracks,
                             releaseGroupId: String(format: "00000000-0000-4000-9000-%012d", id), medium: medium)
}

private let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3])

@Suite struct MusicCollectorFileTests {
    @Test func readsAlbums() throws {
        let toc = [150, 15_000, 30_000]
        let file = try parse([
            .init(title: "Sticky Fingers", format: 2, label: "LP 0361", year: 2, price: 11.98, notes: "Zip\\ncover"),
            .init(title: "Čtyři", artist: 4, label: "CD 12", year: 1, barcode: "12345", discs: [("", ["Ďábel", "\n line"], toc, "")]),
            .init(title: "Files", format: 3, discs: [("", ["One"], [], "C:\\Music\\one.mp3")]),
        ])
        #expect(file.version == 340)
        #expect(file.albums.map(\.title) == ["Sticky Fingers", "Čtyři", "Files"])
        let a = file.albums[0], b = file.albums[1]
        #expect(a.artists == ["Rolling Stones, The"] && a.year == 1971 && a.recordLabel == "Decca" && a.format == "Vinyl")
        #expect(a.catalogNumber == "LP 0361" && a.price == Decimal(string: "11.98") && a.notes == "Zip\ncover")
        #expect(a.purchasedOn == PurchaseDay(year: 1994, month: 3, day: 9))
        #expect(a.discs[0].tracks.map(\.title) == ["One", "Two"] && a.discs[0].tracks[0].seconds == 200 && a.discs[0].toc == nil)
        #expect(b.artists == ["Čechomor"] && b.discs[0].tracks[0].title == "Ďábel")
        #expect(b.discs[0].toc?.leadout == 30_000 && b.discs[0].toc?.tracks.count == 2)
        #expect(!a.hasFiles && file.albums[2].hasFiles)
    }

    @Test func refusesOtherFiles() {
        #expect(throws: MusicCollectorError.notMusicCollector) { try MusicCollectorFile.read(Data()) }
        #expect(throws: MusicCollectorError.notMusicCollector) { try MusicCollectorFile.read(Data("SQLite format 3".utf8)) }
        var other: Data = MUCWriter.data(.text("Collectorz.com")) + MUCWriter.data(.text("Music")) + MUCWriter.data(.int(900))
        for _ in 0..<40 { other += MUCWriter.data(.list([.int(1), .int(2)])) }
        #expect(throws: MusicCollectorError.unsupported(version: 900)) { try MusicCollectorFile.read(other) }
    }

    /// Whatever the bytes are, reading ends in albums or an error, never a crash.
    @Test func survivesDamage() {
        let whole = MUCWriter.file([.init(title: "A", label: "CD 1"), .init(title: "B", format: 2, label: "LP 1")])
        for end in stride(from: 0, to: whole.count - 1, by: 7) { _ = try? MusicCollectorFile.read(whole.prefix(end)) }
        var random = SystemRandomNumberGenerator()
        for _ in 0..<400 {
            var bad = whole
            for _ in 0..<3 { bad[Int.random(in: 0..<bad.count, using: &random)] = UInt8.random(in: 0...255, using: &random) }
            _ = try? MusicCollectorFile.read(bad)
        }
        let deep = MUCWriter.data(.text("Collectorz.com")) + MUCWriter.data(.text("Music")) + MUCWriter.data(.int(340)) + Data(repeating: 1, count: 500_000)
        #expect(throws: (any Error).self) { try MusicCollectorFile.read(deep) }
    }
}

@Suite struct CollectionImportPlanTests {
    @Test func readsLabels() {
        #expect(CollectionImporter.label("LP 0361") == .init(prefix: "LP", number: 361, text: "LP 0361"))
        #expect(CollectionImporter.label("cd#12")?.prefix == "CD" && CollectionImporter.label("12")?.prefix == "")
        #expect(CollectionImporter.label("LP ") == nil && CollectionImporter.label("OR 0") == nil && CollectionImporter.label("") == nil)
    }

    /// The prefixes come from the file, and the user's offsets decide the numbers.
    @Test func offsetsPerPrefix() throws {
        var albums = (1...40).map { MUCWriter.Album(title: "LP \($0)", format: 2, label: "LP \($0)") }
        albums += [.init(title: "Orchestra", format: 2, label: "OR 0001"), .init(title: "Hits", artist: 2, format: 2, label: "VA 0001"),
                   .init(title: "Disc", label: "CD 1"), .init(title: "Misfiled", format: 1, label: "LP 41"),
                   .init(title: "No format", format: 0, label: "LP 42"), .init(title: "Unlabeled", format: 2, label: "LP "),
                   .init(title: "Files", format: 3)]
        let file = try parse(albums)
        let prefixes = CollectionImporter.prefixes(file)
        #expect(prefixes.map(\.id) == ["cd CD", "vinyl LP", "vinyl OR", "vinyl VA"])
        #expect(prefixes[1].count == 42 && prefixes[1].lowest == 1 && prefixes[1].highest == 42)
        var options = CollectionImporter.suggestedOptions(for: prefixes)
        #expect(options.offsets == ["cd CD": 0, "vinyl LP": 0, "vinyl OR": 10_000, "vinyl VA": 20_000])

        func number(_ title: String, _ plan: ImportPlan) -> Int? { plan.items.first { $0.album == title }?.stickerNumber }
        let plan = CollectionImporter.plan(file, options: options, existing: [])
        #expect(number("Orchestra", plan) == 10_001 && number("Hits", plan) == 20_001 && number("LP 7", plan) == 7 && number("Disc", plan) == 1)
        #expect(number("Unlabeled", plan) == nil && plan.count(.vinyl) == 45 && plan.count(.cd) == 1 && plan.clashes.isEmpty)
        #expect(plan.items.first { $0.album == "Hits" }?.artist == "Various Artists")
        #expect(plan.skipped.map(\.format) == ["Archivos"])

        options.offsets["vinyl OR"] = .some(500)
        options.offsets["vinyl VA"] = .some(nil)
        let mine = CollectionImporter.plan(file, options: options, existing: [])
        #expect(number("Orchestra", mine) == 501 && number("Hits", mine) == nil)
        options.offsets["vinyl OR"] = .some(0)
        #expect(CollectionImporter.plan(file, options: options, existing: []).clashes == [Sticker(series: .vinyl, number: 1)])
        options.hasShelfLabels = false
        let plain = CollectionImporter.plan(file, options: options, existing: [])
        #expect(plain.items.allSatisfy { $0.stickerNumber == nil } && plain.items.first { $0.album == "Orchestra" }?.catalogNumber == "OR 0001")
    }

    /// Real catalog numbers have a prefix each: the field isn't taken for shelf labels.
    @Test func manyPrefixesAreCatalogNumbers() throws {
        let file = try parse((0..<20).map { .init(title: "A\($0)", label: "\(Character(UnicodeScalar(65 + $0)!))K 649") })
        #expect(CollectionImporter.suggestedOptions(for: CollectionImporter.prefixes(file)).hasShelfLabels == false)
    }

    @Test func joinsSets() throws {
        let file = try parse([
            .init(title: "Gold - CD 2", label: "CD 5", price: 5, discs: [("", ["c"], [], "")]),
            .init(title: "Gold - CD 1", label: "CD 5", barcode: "731452114723", price: 6, discs: [("", ["a", "b"], [], "")]),
            // Two albums with one number stay two, and so do two copies of one album.
            .init(title: "Hurricane", artist: 5, label: "CD 6"), .init(title: "Room", artist: 3, label: "CD 6"),
            .init(title: "Twice", label: "CD 7"), .init(title: "Twice", label: "CD 7"),
        ])
        let options = CollectionImporter.suggestedOptions(for: CollectionImporter.prefixes(file))
        let plan = CollectionImporter.plan(file, options: options, existing: [])
        #expect(plan.items.map(\.album) == ["Gold", "Hurricane", "Room", "Twice", "Twice"] && plan.combined == 1)
        let gold = plan.items[0]
        #expect(gold.discCount == 2 && gold.trackCount == 3 && gold.price == 11 && gold.barcode == "731452114723")
        #expect(plan.infos[gold.albumKey]?.tracklist.map(\.title) == ["a", "b", "c"])
        #expect(plan.infos[gold.albumKey]?.tracklist.map(\.disc) == [1, 1, 2])
        #expect(plan.repeated.map(\.number) == [6, 7])
        #expect(Set(plan.items.map(\.id)).count == 5)
        var apart = options
        apart.combinesSets = false
        apart.includesPrices = false
        let each = CollectionImporter.plan(file, options: apart, existing: [])
        #expect(each.items.count == 6 && each.items.allSatisfy { $0.price == nil })
    }

    @Test func discSuffixes() {
        let titles = ["Gold (CD 1)": 1, "Gold - CD 2": 2, "Gold Cd-1": 1, "Gold [cd2 Of 2]": 2, "Gold (Disco 2)": 2, "Gold (1)": 1, "Gold (Bonus Cd)": 99]
        for (title, disc) in titles { #expect(CollectionImporter.splitDisc(title) == ("Gold", disc), "\(title)") }
        for title in ["1989", "Gold", "CD 1", "Discovery", "Led Zeppelin 2"] { #expect(CollectionImporter.splitDisc(title).disc == nil, "\(title)") }
    }

    @Test func names() {
        #expect(MusicCollectorNames.credit(["PANCHOS, LOS"]) == "LOS PANCHOS")
        #expect(MusicCollectorNames.credit(["Earth, Wind & Fire"]) == "Earth, Wind & Fire")
        #expect(MusicCollectorNames.credit(["va"]) == "Various Artists")
        #expect(CollectionImporter.barcode("31452114723") == "31452114723" && CollectionImporter.barcode("78221876728") == "078221876728")
    }
}

@Suite struct CollectionImportStoreTests {
    private func library() throws -> (URL, Database) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("import-\(UUID().uuidString)", isDirectory: true)
        return (root, try LibraryLocation.openDatabase(root: root))
    }

    private func plan(_ file: MusicCollectorFile, _ db: Database) throws -> ImportPlan {
        CollectionImporter.plan(file, options: CollectionImporter.suggestedOptions(for: CollectionImporter.prefixes(file)), existing: try db.collectionItems().items)
    }

    /// An import only adds: what's in the collection keeps every value and its number, and importing again changes nothing.
    @Test func onlyAdds() throws {
        let (root, db) = try library()
        defer { try? FileManager.default.removeItem(at: root) }
        var mine = CollectionItem(medium: .cd, album: "Mine", artist: "Me")
        mine.stickerNumber = 1
        mine.notes = "Signed"
        try db.saveCollectionItem(mine)
        let before = try db.collectionItems().items
        let file = try parse([.init(title: "Theirs", label: "CD 1", notes: "Old"), .init(title: "Next", label: "CD 2")])
        let first = try plan(file, db)
        #expect(first.taken == 1 && first.items[0].stickerNumber == nil && first.items[0].notes == "Old\nLabel in Music Collector: CD 1")
        #expect(try db.saveImport(first) == 2)
        #expect(try db.collectionItems().items.filter { $0.id == mine.id } == before)

        var edited = try #require(try db.collectionItems().items.first { $0.album == "Next" })
        edited.album = "Next, Corrected"
        try db.saveCollectionItem(edited)
        let again = try plan(file, db)
        #expect(again.items.isEmpty && again.alreadyImported == 2)
        #expect(try db.saveImport(first) == 0)
        #expect(try db.collectionItems().items.contains { $0.album == "Next, Corrected" })
        #expect(try db.importLookups().count == 2)
    }

    @Test func matchesFillBlanksOnly() throws {
        let (root, db) = try library()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try parse([.init(title: "STICKY FINGERS", label: "CD 1", year: 2), .init(title: "Some Girls", label: "CD 2"), .init(title: "Gone", label: "CD 3")])
        try db.saveImport(try plan(file, db))
        let lookups = try db.importLookups()
        var renamed = try #require(try db.collectionItems().items.first { $0.album == "Some Girls" })
        renamed.album = "My Name for It"
        try db.saveCollectionItem(renamed)
        try db.deleteCollectionItem(id: lookups[2].itemID)
        let matches = lookups.enumerated().map { i, l -> ImportMatch in
            var l = l
            l.state = .found
            l.certainty = i == 0 ? .edition : .album
            return ImportMatch(lookup: l, edition: edition(i + 1, i == 0 ? "Sticky Fingers" : "Some Girls", "The Rolling Stones",
                                                           barcode: "731452114723", label: "Virgin", date: "1999"), cover: jpeg)
        }
        let changed = try db.applyImportMatches(matches, root: root)
        let sticky = try #require(changed.first { $0.stickerNumber == 1 }), girls = try #require(changed.first { $0.stickerNumber == 2 })
        #expect(changed.count == 2)
        #expect(sticky.album == "Sticky Fingers" && sticky.artist == "The Rolling Stones" && sticky.releaseID != nil)
        // Their own year and record label win; the barcode was blank.
        #expect(sticky.year == 1971 && sticky.recordLabel == "Decca" && sticky.barcode == "731452114723")
        #expect(sticky.albumKey == SearchIndex.albumKey(album: "Sticky Fingers", artist: "The Rolling Stones"))
        #expect(try db.albumInfos()[sticky.albumKey]?.tracklist.count == 2)
        // Only the album is sure: no edition details, and a title changed meanwhile stays.
        #expect(girls.album == "My Name for It" && girls.releaseID == nil && girls.releaseGroupID != nil && girls.barcode == nil)
        #expect(try changed.allSatisfy { try Data(contentsOf: #require(CollectionCovers.url($0.coverFile ?? "", root: root))) == jpeg })
        #expect(try db.importLookups().map(\.state) == [.found, .found])
    }

    @Test func phoneCopyHasNoLookups() throws {
        let (root, db) = try library()
        defer { try? FileManager.default.removeItem(at: root) }
        let copy = root.appendingPathComponent("copy.sqlite")
        try db.writeSyncSnapshot(to: copy, scratch: root)
        #expect(try Database(snapshotAt: copy.path).columns(of: "import_lookups").isEmpty && db.importLookups().isEmpty)
        try db.saveImport(try plan(try parse([.init(title: "A", label: "CD 1")]), db))
        try db.writeSyncSnapshot(to: copy, scratch: root)
        let phone = try Database(snapshotAt: copy.path)
        #expect(try phone.columns(of: "import_lookups").isEmpty && phone.collectionItems().items.count == 1)
        #expect(try db.importLookups().count == 1)
    }

    @Test func artistNamesFollowTheirOtherAlbums() throws {
        let (root, db) = try library()
        defer { try? FileManager.default.removeItem(at: root) }
        try db.saveImport(try plan(try parse([.init(title: "Known", artist: 5, label: "CD 1"), .init(title: "Unknown", artist: 5, label: "CD 2")]), db))
        let l = try db.importLookups()
        var found = l[0]; found.state = .found; found.certainty = .edition
        var not = l[1]; not.state = .notFound
        try db.applyImportMatches([ImportMatch(lookup: found, edition: edition(1, "Known", "Eric Benét")), ImportMatch(lookup: not)], root: root)
        #expect(try db.adoptImportedArtistNames() == 1)
        #expect(try db.collectionItems().items.map(\.artist) == ["Eric Benét", "Eric Benét"])
        #expect(Set(try db.albumInfos().keys) == Set(try db.collectionItems().items.map(\.albumKey)))
    }

    @Test func infoKeepsImportedTracks() {
        var old = AlbumInfo(title: "A"), new = AlbumInfo(title: "A")
        old.tracklist = [TracklistEntry(disc: 1, number: 1, title: "One")]
        old.genres = ["Bolero"]
        #expect(new.keepingTracks(of: old).tracklist == old.tracklist && new.keepingTracks(of: old).genres == ["Bolero"])
        new.tracklist = [TracklistEntry(disc: 1, number: 1, title: "Better")]
        #expect(new.keepingTracks(of: old).tracklist[0].title == "Better" && new.keepingTracks(of: nil) == new)
    }
}

@Suite struct CollectionImportMatcherTests {
    private actor Log {
        var queries: [String] = [], matches: [ImportMatch] = [], failures = 0
        func add(_ q: String) { queries.append(q) }
        func add(_ m: [ImportMatch]) { matches += m }
        func fail() -> Int { failures += 1; return failures }
    }

    private func work(_ albums: [MUCWriter.Album]) throws -> ImportPlan {
        let file = try parse(albums)
        return CollectionImporter.plan(file, options: CollectionImporter.suggestedOptions(for: CollectionImporter.prefixes(file)), existing: [])
    }

    private func run(_ plan: ImportPlan, retries: [TimeInterval] = [], disc: @escaping @Sendable (CDTOC) async throws -> [DiscRelease] = { _ in [] },
                     search: @escaping @Sendable (String) async throws -> [CollectionEdition]) async throws -> Log {
        let log = Log()
        let sources = CollectionImportMatcher.Sources(search: { q, _, _ in await log.add(q); return try await search(q) }, disc: disc, cover: { _, _ in jpeg })
        try await CollectionImportMatcher(sources: sources, retries: retries).run(plan.lookups, items: plan.items) { await log.add($0) }
        return log
    }

    @Test func barcodesTogetherThenNames() async throws {
        let plan = try work([
            .init(title: "Sticky Fingers", label: "CD 1", barcode: "78221876728"),
            .init(title: "Some Girls", label: "CD 2", barcode: "731452114723"),
            .init(title: "Greatest Hits Volume 2", artist: 3, format: 2, label: "LP 1"),
            .init(title: "Nowhere", label: "CD 3"),
        ])
        let log = try await run(plan) { q in
            if q.hasPrefix("barcode:") {
                // The second code is some other album's: a misprint isn't a match.
                return [edition(1, "Sticky Fingers", "The Rolling Stones", barcode: "0078221876728"), edition(2, "Polka Party", "Someone", barcode: "731452114723")]
            }
            return q.lowercased().contains("greatest") ? [edition(3, "John Denver’s Greatest Hits, Volume 2", "John Denver", medium: .vinyl, label: "Decca", date: "1994")] : []
        }
        let states = Dictionary(uniqueKeysWithValues: await log.matches.map { ($0.lookup.album, $0) })
        #expect(states.count == 4)
        #expect(states["Sticky Fingers"]?.lookup.certainty == .edition && states["Sticky Fingers"]?.cover == jpeg)
        #expect(states["Some Girls"]?.lookup.state == .notFound && states["Nowhere"]?.lookup.state == .notFound)
        #expect(states["Greatest Hits Volume 2"]?.lookup.state == .found)
        let queries = await log.queries
        #expect(queries.filter { $0.hasPrefix("barcode:") }.count == 1 && queries[0].contains("078221876728") && queries[0].contains(" 78221876728"))
    }

    @Test func discsByTheirTracks() async throws {
        let plan = try work([.init(title: "Tattoo You", label: "CD 1", discs: [("", ["a", "b"], [150, 9_000, 20_000], "")])])
        let log = try await run(plan, disc: { toc in
            #expect(toc.leadout == 20_000)
            return [DiscRelease(id: "00000000-0000-4000-8000-000000000009", title: "Tattoo You", artist: "The Rolling Stones", date: "",
                                country: "", label: "", catalogNumber: "", barcode: "", format: "CD", mediumPosition: 1, mediumCount: 1,
                                releaseGroupId: nil, exactMatch: true)]
        }) { _ in [] }
        #expect(await log.matches.first?.lookup.certainty == .edition)
    }

    /// Another volume, another artist, or a common title by various artists isn't the album.
    @Test func refusesLookalikes() {
        func score(_ title: String, _ artist: String, _ e: CollectionEdition, tracks: Int = 2) -> Bool {
            var l = ImportLookup(itemID: "x", album: title, artist: artist, medium: "cd")
            l.trackCount = tracks
            return ImportScore.best([e], for: CollectionItem(medium: .cd, album: title, artist: artist), lookup: l, by: .search) != nil
        }
        #expect(!score("Greatest Hits Volume 1", "Queen", edition(1, "Greatest Hits Volume 2", "Queen")))
        #expect(!score("Help!", "The Beatles", edition(1, "Help!", "Bananarama")))
        #expect(!score("Love Songs", "Various Artists", edition(1, "Love Songs", "Various Artists", tracks: 20)))
        #expect(!score("Help!", "The Beatles", edition(1, "Help!", "The Beatles", medium: .vinyl)))
        #expect(!score("White Christmas", "FRANK SINATRA & BING CROSBY", edition(1, "White Christmas", "Bing Crosby", tracks: 12)))
        #expect(score("Help!", "BEATLES", edition(1, "Help!", "The Beatles")))
        #expect(score("Love Symphonies", "RAYMOND LEFEVRE & HIS ORCHESTRA", edition(1, "Love Symphonies", "Raymond Lefèvre", tracks: 12)))
        // Matched on one of its artists, it keeps both.
        let duo = CollectionItem(medium: .cd, album: "White Christmas", artist: "FRANK SINATRA & BING CROSBY")
        var l = ImportLookup(itemID: duo.id, album: duo.album, artist: duo.artist, medium: "cd")
        l.certainty = .album
        #expect(ImportMatch(lookup: l, edition: edition(1, "White Christmas", "Bing Crosby")).applied(to: duo).artist == duo.artist)
    }

    /// A busy server is asked again; a request refused for good doesn't stop the rest; an unreachable one does.
    @Test func ridesOutFailures() async throws {
        let plan = try work([.init(title: "Some Girls", label: "CD 1")])
        let log = Log()
        let busy = try await run(plan, retries: [0, 0]) { q in
            if await log.fail() <= 2 { throw NetworkError.http(503, "") }
            return [edition(1, "Some Girls", "The Rolling Stones")]
        }
        #expect(await busy.matches.map(\.lookup.state) == [.found])
        let refused = try await run(plan) { _ in throw NetworkError.http(400, "") }
        #expect(await refused.matches.map(\.lookup.state) == [.notFound])
        await #expect(throws: (any Error).self) { _ = try await run(plan, retries: [0]) { _ in throw NetworkError.http(503, "") } }
    }
}

@Suite struct AppCopyTests {
    /// The app keeps its own places, and a copy shares none of them.
    @Test func sharesNothing() {
        #expect(AppCopy.name == nil && AppCopy.folderName(nil) == "MusicLibrary" && AppCopy.libraryFolderName(nil) == "MusicLibrary")
        #expect(AppCopy.keychainService(nil) == "local.musiclibrary" && KeychainStore.app.service == "local.musiclibrary")
        let name = AppCopy.validated("Dads Collection")
        #expect(name == "Dads Collection" && AppCopy.libraryFolderName(name) == "Dads Collection")
        #expect(AppCopy.folderName(name) != "MusicLibrary" && AppCopy.keychainService(name) == "local.musiclibrary.copy.dads-collection")
        for bad in ["", "../MusicLibrary", "MusicLibrary", "a/b", String(repeating: "a", count: 41)] { #expect(AppCopy.validated(bad) == nil) }
    }
}

@Suite struct CollectionImportFillTests {
    private func file(_ long: String = "") throws -> MusicCollectorFile {
        try parse([
            .init(title: "Help", format: 2, label: "LP 1", year: 2, notes: long, rating: 8, month: 8, day: 6, values: [0: 1, 1: 3],
                  id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!),
            .init(title: "Plain", label: "CD 1", values: [0: 4], id: UUID(uuidString: "00000000-0000-4000-8000-000000000002")!),
        ])
    }

    @Test func readsSongsAndDetails() throws {
        let a = try file().albums[0]
        #expect(a.rating == 8 && a.releasedOn?.string == "1971-08-06" && a.discs[0].tracks.map(\.chart) == ["1 USA - 10 UK 1965", "Grammy 1950"])
        #expect(a.discs[0].tracks[0].note == "Live\nWritten by John Denver\nWith Jim Keltner drums")
        #expect(try file().albums[1].discs[0].tracks[0].chart == "")
        // The field is the user's own: with something else in it, it's a note under its name.
        let other = try MusicCollectorFile.read(MUCWriter.file([.init(title: "A", values: [0: 1])], values: ["Favourite", "Skip"]))
        #expect(other.albums[0].discs[0].tracks[0].chart == "" && other.albums[0].discs[0].tracks[0].note.contains("Posicion en listas: Favourite"))
    }

    /// Importing the file again gives items from an earlier version of the importer what they lack, and nothing else.
    @Test func fillsInOnlyWhatsBlank() throws {
        let db = try Database(path: FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).sqlite").path)
        let long = String(repeating: "word ", count: 4_000) + "end"
        let file = try file(long)
        let options = CollectionImporter.suggestedOptions(for: CollectionImporter.prefixes(file))
        try db.saveImport(CollectionImporter.plan(file, options: options, existing: []))
        #expect(try db.collectionSongs().count == 2 && db.collectionItems().items.first { $0.album == "Help" }?.notes == long)

        // As an earlier version left them, looked up and edited since.
        try db.exec("DELETE FROM collection_songs")
        try db.exec("UPDATE collection_items SET notes_more=NULL, genres=NULL, rating=NULL, release_date=NULL")
        var help = try #require(try db.collectionItems().items.first { $0.album == "Help" })
        help.album = "Help!"; help.releaseID = "00000000-0000-4000-8000-000000000009"; help.rating = 3; help.price = 7; help.stickerNumber = 77
        try db.saveCollectionItem(help, at: Date(timeIntervalSince1970: 1_000_000))
        try db.saveImportLookups(try db.importLookups().map { var l = $0; l.state = .found; return l })

        func again() throws -> ImportPlan {
            CollectionImporter.plan(file, options: options, existing: try db.collectionItems().items, existingSongs: try db.collectionSongIDs())
        }
        let plan = try again()
        #expect(plan.items.isEmpty && plan.alreadyImported == 2 && plan.fills.count == 2 && plan.chartedSongs == 2 && !plan.isEmpty)
        #expect(try db.saveImport(plan) == 0)
        let after = try #require(try db.collectionItems().items.first { $0.id == help.id })
        #expect(after.genres == ["Rock", "Pop"] && after.releasedOn?.string == "1971-08-06" && after.notes == long)
        #expect(after.album == "Help!" && after.releaseID == help.releaseID && after.rating == 3 && after.price == 7 && after.stickerNumber == 77)
        #expect(after.updatedAt == Date(timeIntervalSince1970: 1_000_000))
        #expect(try db.collectionSongs()[help.id]?.first?.chart == "1 USA - 10 UK 1965")
        #expect(try db.importLookups().allSatisfy { $0.state == .found } && again().isEmpty)

        // Songs changed since stay, and so do notes that were rewritten.
        var songs = try db.collectionSongs(itemID: help.id)
        songs[0].chart = "2 USA 1965"
        try db.saveCollectionSongs(songs, itemID: help.id)
        try db.exec("UPDATE collection_items SET notes='Mine', notes_more=NULL")
        try db.saveImport(plan)
        #expect(try db.collectionSongs(itemID: help.id)[0].chart == "2 USA 1965" && db.collectionItems().items.allSatisfy { $0.notes == "Mine" })
    }
}
