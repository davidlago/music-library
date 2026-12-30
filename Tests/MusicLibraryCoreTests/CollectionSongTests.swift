import Foundation
import Testing
@testable import MusicLibraryCore

@Suite struct ChartPositionTests {
    @Test(arguments: [
        ("1 USA 1965", "#1 US (1965)"),
        ("1 USA - 45 UK 1963", "#1 US · #45 UK (1963)"),
        ("3 UK 1969 - 56 USA", "#3 UK · #56 US (1969)"),
        ("1 USA 1968  - 1 UK 1969", "#1 US (1968) · #1 UK (1969)"),
        ("1 USA - 15UK 1962 ", "#1 US · #15 UK (1962)"),
        ("2 USA 1960 / 3 uk 1961", "#2 US (1960) · #3 UK (1961)"),
        ("1 Country 1978", "#1 Country (1978)"),
        ("3 USA 1982 y 97 en 1977", "#3 US (1982) · #97 (1977)"),
        ("63 USA 1966)", "#63 US (1966)"),
        ("5 UK 1969-70 - 3 USA 1970", "#5 UK (1969) · #3 US (1970)"),
        ("2 UK 1969-70", "#2 UK (1969)"),
        ("5 UK 1969-12 USA 1970", "#5 UK (1969) · #12 US (1970)"),
        ("7", "#7"),
    ])
    func reads(_ text: String, _ shown: String) { #expect(ChartPosition.parse(text).map(ChartPosition.text) == shown) }

    @Test(arguments: ["", "..", "K", "Grammy 1950", "3 USA 1991- UK 1991", "1965", "0 USA 1965", "999 USA", "USA 1"])
    func leavesTheRestAsTyped(_ text: String) { #expect(ChartPosition.parse(text) == nil) }

    @Test func showsWhatItCantRead() {
        #expect(CollectionSong(disc: 1, number: 1, title: "A", chart: "Grammy 1950").chartText == "Grammy 1950")
        #expect(CollectionSong(disc: 1, number: 1, title: "A").chartText == nil)
    }
}

@Suite struct CollectionSongLineUpTests {
    private func rows(_ titles: [String]) -> [AlbumTracklist.Row] {
        titles.enumerated().map { .missing(TracklistEntry(disc: 1, number: $0.offset + 1, title: $0.element)) }
    }
    private func songs(_ titles: [String]) -> [CollectionSong] {
        titles.enumerated().map { CollectionSong(disc: 1, number: $0.offset + 1, title: $0.element, chart: "\($0.offset + 1) USA 1970") }
    }

    /// By title, wherever it is; misspelled only at the same place; and never by place alone.
    @Test func goesByTitle() {
        let list = rows(["Yesterday", "Put Your Hand in the Hand", "Barbara Ann (live)", "Something New", "Help!"])
        let (byRow, rest) = CollectionSong.lineUp(songs(["Help", "Put Your Hnad In The Hand", "Barbara-Ann", "Other Song", "Yesterday"]), with: list)
        #expect(byRow["m1-1"]?.number == 5 && byRow["m1-5"]?.number == 1)
        #expect(byRow["m1-2"]?.number == 2 && byRow["m1-3"]?.number == 3)
        #expect(byRow["m1-4"] == nil && rest.map(\.title) == ["Other Song"])
    }

    @Test func keepsPartsAndRepeatsApart() {
        let (parts, left) = CollectionSong.lineUp(songs(["Another Brick In The Wall Part 2"]), with: rows(["Another Brick In The Wall Part 1"]))
        #expect(parts.isEmpty && left.count == 1)
        let (twice, none) = CollectionSong.lineUp(songs(["Reprise", "Reprise"]), with: rows(["Reprise", "Reprise"]))
        #expect(twice["m1-1"]?.number == 1 && twice["m1-2"]?.number == 2 && none.isEmpty)
    }
}

@Suite struct ReleaseDateTests {
    @Test func readsAndWrites() {
        for s in ["1994", "1994-09", "1994-09-20"] { #expect(ReleaseDate(string: s)?.string == s) }
        #expect(ReleaseDate(string: "1994-9-2")?.string == "1994-09-02")
        for s in ["", "94", "1994-13", "1994-02-30", "1994-09-20-1", "1994-", "1994-00", "x"] { #expect(ReleaseDate(string: s) == nil) }
        #expect(ReleaseDate(year: 1994, day: 3) == nil)
    }
}

@Suite struct CollectionDetailsStoreTests {
    private func database() throws -> Database { try Database(path: FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).sqlite").path) }

    @Test func savesTheNewFields() throws {
        let db = try database()
        var item = CollectionItem(medium: .vinyl, album: "Bad", artist: "Michael Jackson")
        item.year = 1987
        item.releasedOn = ReleaseDate(year: 1987, month: 8, day: 31)
        item.genres = [" Pop ", "Funk", "pop", ""]
        item.rating = 9
        try db.saveCollectionItem(item)
        var read = try #require(try db.collectionItems().items.first)
        #expect(read.genres == ["Pop", "Funk"] && read.rating == 9 && read.releasedOn?.string == "1987-08-31")
        read.rating = 11
        read.year = 1990
        try db.saveCollectionItem(read)
        let changed = try #require(try db.collectionItems().items.first)
        #expect(changed.rating == nil && changed.releasedOn == nil && changed.year == 1990)
        // Whatever is in the columns, the item still reads.
        try db.exec("UPDATE collection_items SET genres='{', rating=99, release_date='soon'")
        let odd = try #require(try db.collectionItems().items.first)
        #expect(odd.genres.isEmpty && odd.rating == nil && odd.releasedOn == nil)
    }

    /// Older versions read `notes` up to 10,000 characters and save a longer one as none.
    @Test(arguments: ["a", "a ", " \n\n", "é\r\n"])
    func keepsLongNotes(_ unit: String) throws {
        let db = try database()
        var item = CollectionItem(medium: .cd, album: "A", artist: "B")
        for count in [9_999, 10_000, 10_001, 27_856] {
            let notes = "x" + String(String(repeating: unit, count: count).prefix(count - 2)) + "z"
            item.notes = notes
            try db.saveCollectionItem(item)
            #expect(try db.collectionItems().items.first?.notes == notes)
            let column = try #require(try db.query("SELECT notes FROM collection_items") { $0.string(0) }.first ?? nil)
            #expect(column.count <= 10_000 && column == column.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        item.notes = "short"
        try db.saveCollectionItem(item)
        #expect(try db.collectionItems().items.first?.notes == "short")
    }

    @Test func songsFollowTheirItem() throws {
        let db = try database()
        let item = CollectionItem(medium: .cd, album: "A", artist: "B")
        try db.saveCollectionItem(item)
        let song = CollectionSong(disc: 1, number: 2, title: "One", artist: "C", seconds: 200, chart: "1 USA 1965", note: "Live")
        try db.saveCollectionSongs([song], itemID: item.id)
        #expect(try db.collectionSongs() == [item.id: [song]] && db.collectionSongs(itemID: item.id) == [song])
        try db.exec("INSERT INTO collection_songs VALUES('bad','{')")
        #expect(try db.collectionSongs().count == 1)
        try db.deleteCollectionItem(id: item.id)
        #expect(try db.collectionSongs().isEmpty)
    }

    @Test func searches() {
        var a = CollectionItem(medium: .cd, album: "Help!", artist: "Beatles"), b = CollectionItem(medium: .vinyl, album: "Hollies", artist: "Hollies")
        a.genres = ["Beat"]; a.rating = 9; b.rating = 5
        let c = CollectionItem(medium: .cd, album: "Plain", artist: "Nobody")
        let songs = [a.id: [CollectionSong(disc: 1, number: 1, title: "Yesterday", chart: "1 USA - 8 UK 1965")],
                     b.id: [CollectionSong(disc: 1, number: 1, title: "Sorry Suzanne", chart: "3 UK 1969 - 56 USA", note: "Produced by Ron")]]
        let index = CollectionIndex(collection: MusicCollection(items: [a, b, c], songPurchases: [:], tracks: [], filedSongs: songs), tracks: [], albumInfos: [:])
        func found(_ q: String) -> Set<String> { Set(index.search(q).map(\.album)) }
        #expect(found("chart:1") == ["Help!"] && found("chart:<=10") == ["Help!", "Hollies"] && found("chart:us<=10") == ["Help!"])
        #expect(found("chart:uk") == ["Help!", "Hollies"] && found("chart:uk1").isEmpty && found("chart:none") == ["Plain"] && found("-chart:any") == ["Plain"])
        #expect(found("myrating:>=8") == ["Help!"] && found("myrating:none") == ["Plain"])
        #expect(found("suzanne") == ["Hollies"] && found("genre:beat") == ["Help!"] && found("ron") == ["Hollies"])
    }

    @Test func namesTheSingerOnCompilations() {
        func other(_ artist: String, filed: String? = nil, album: String) -> String? {
            CollectionSong.otherArtist(of: TracklistEntry(disc: 1, number: 1, title: "Sugar Sugar", artist: artist),
                                       filed: filed.map { CollectionSong(disc: 1, number: 1, title: "Sugar Sugar", artist: $0) }, albumArtist: album)
        }
        #expect(other("THE ARCHIES", album: "Various Artists") == "THE ARCHIES")
        #expect(other("", filed: "THE ARCHIES", album: "Various Artists") == "THE ARCHIES")
        #expect(other("The Archies", filed: "ARCHIES", album: "Various Artists") == "The Archies")
        // The album's own artist isn't repeated under every song, however it's written.
        #expect(other("THE ARCHIES", album: "The Archies") == nil)
        #expect(other("", album: "The Archies") == nil && other(" ", album: "") == nil)
    }
}
