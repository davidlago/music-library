import Foundation
import Testing
@testable import MusicLibraryCore

@Suite struct ChartFieldsTests {
    @Test(arguments: [
        ("1 USA - 10 UK 1965", ChartFields(us: "1", uk: "10", year: "1965")),
        ("3 UK 1969 - 56 USA", ChartFields(us: "56", uk: "3", year: "1969")),
        ("10 UK 1965", ChartFields(uk: "10", year: "1965")),
        ("1 USA 1968 - 1 UK 1969", ChartFields(us: "1", year: "1968", other: "1 UK 1969")),
        ("1 USA - 3 UK 1978 - 1 Country 1978", ChartFields(us: "1", uk: "3", year: "1978", other: "1 Country 1978")),
        ("1 Country 1978", ChartFields(other: "1 Country 1978")),
        ("7", ChartFields(other: "7")),
        ("Grammy 1950", ChartFields(other: "Grammy 1950")),
        ("1 USA", ChartFields(us: "1")),
    ])
    func splits(_ text: String, _ fields: ChartFields) {
        #expect(ChartFields(text) == fields)
        // Whatever is in the fields reads as the same positions again.
        #expect(Set(ChartPosition.parse(fields.text ?? "") ?? []) == Set(ChartPosition.parse(text) ?? []))
        #expect(fields.problem == nil)
    }

    @Test func writes() {
        #expect(ChartFields(us: " 1 ", uk: "10", year: "1965").text == "1 US - 10 UK 1965")
        #expect(ChartFields(uk: "2").text == "2 UK" && ChartFields().text == nil && ChartFields(year: "").text == nil)
        #expect(ChartFields(year: "1978", other: "1 Country").text == "1 Country 1978")
        #expect(ChartFields(nil) == ChartFields() && ChartFields("") == ChartFields())
    }

    @Test(arguments: [
        ChartFields(us: "0"), ChartFields(us: "301"), ChartFields(uk: "x"), ChartFields(uk: "1.5"), ChartFields(us: "-1"),
        ChartFields(us: "1", year: "65"), ChartFields(us: "1", year: "1700"), ChartFields(year: "1965"),
        ChartFields(us: "1", other: "Grammy"), ChartFields(us: "99999999999999999999999"),
    ])
    func refuses(_ fields: ChartFields) { #expect(fields.problem != nil) }
}

@Suite struct SongSheetTests {
    private func rows(_ titles: [String]) -> [AlbumTracklist.Row] {
        titles.enumerated().map { .missing(TracklistEntry(disc: 1, number: $0.offset + 1, title: $0.element)) }
    }

    @Test func startsBlankOnANewAlbum() throws {
        var sheet = SongSheet(tracks: rows(["Help!", "The Night Before", "Yesterday"]), filed: [])
        #expect(sheet.rows.count == 3 && sheet.songs.isEmpty && !sheet.hasChanges)
        sheet[2]?.fields = ChartFields(us: "1", uk: "8", year: "1965")
        sheet[0]?.note = " Title song "
        #expect(sheet.songs == [CollectionSong(disc: 1, number: 1, title: "Help!", note: "Title song"),
                                CollectionSong(disc: 1, number: 3, title: "Yesterday", chart: "1 US - 8 UK 1965")])
        #expect(sheet.hasChanges && sheet.chartedCount == 1 && sheet.problem == nil)
        sheet[2]?.fields.us = "x"
        #expect(sheet.problem?.row == 2)
    }

    /// Only what was changed changes: the rest keeps its text, title, artist and place.
    @Test func keepsWhatWasFiled() {
        let filed = [CollectionSong(disc: 1, number: 1, title: "Yesterday", artist: "The Beatles", seconds: 125, chart: "1 USA - 8 UK 1965", note: "Live"),
                     CollectionSong(disc: 1, number: 2, title: "HELP", chart: "1 USA  1965"),
                     CollectionSong(disc: 1, number: 3, title: "Plain"),
                     CollectionSong(disc: 1, number: 4, title: "Another Title", chart: "Grammy 1950")]
        var sheet = SongSheet(tracks: rows(["Help!", "Yesterday"]), filed: filed)
        #expect(sheet.rows.map(\.title) == ["Help!", "Yesterday", "Another Title"] && sheet.rows.map(\.isOwn) == [false, false, true])
        #expect(!sheet.hasChanges && sheet.songs == filed && sheet.problem == nil)
        sheet[0]?.fields.uk = "1"
        #expect(sheet.songs == [filed[0], CollectionSong(disc: 1, number: 2, title: "HELP", chart: "1 US - 1 UK 1965"), filed[2], filed[3]])
        sheet[1]?.fields = ChartFields()
        #expect(sheet.songs[0] == CollectionSong(disc: 1, number: 1, title: "Yesterday", artist: "The Beatles", seconds: 125, note: "Live"))
        sheet.remove(0)
        sheet.remove(2)
        #expect(sheet.rows.count == 2 && sheet.songs.count == 3 && !sheet.songs.contains { $0.title == "Another Title" })
    }

    @Test func takesSongsWithoutATrackList() throws {
        var sheet = SongSheet(tracks: [], filed: [])
        let a = sheet.addSong(), b = sheet.addSong(), c = sheet.addSong()
        sheet[a]?.title = "One"; sheet[b]?.title = "Two"
        sheet[b]?.fields = ChartFields(us: "2", year: "1970")
        #expect(sheet.songs == [CollectionSong(disc: 1, number: 1, title: "One"), CollectionSong(disc: 1, number: 2, title: "Two", chart: "2 US 1970")])
        sheet[c]?.fields.us = "5"
        #expect(sheet.problem?.row == c)
        // What was typed is the list next time.
        #expect(SongSheet(tracks: [], filed: sheet.songs).rows.map(\.title).prefix(2) == ["One", "Two"])
    }

    @Test func keepsWhoACompilationsSongsAreBy() {
        var sheet = SongSheet(tracks: [.missing(TracklistEntry(disc: 1, number: 1, title: "Sorry Suzanne", artist: "The Hollies"))], filed: [])
        sheet[0]?.fields.uk = "3"
        #expect(sheet.songs == [CollectionSong(disc: 1, number: 1, title: "Sorry Suzanne", artist: "The Hollies", chart: "3 UK")])
    }

    @Test func keepsRepeatedSongsApart() {
        let filed = [CollectionSong(disc: 1, number: 1, title: "Reprise", chart: "1 US 1970"), CollectionSong(disc: 1, number: 2, title: "Reprise", chart: "1 US 1970")]
        var sheet = SongSheet(tracks: rows(["Reprise", "Reprise"]), filed: filed)
        sheet[1]?.fields.us = "4"
        #expect(sheet.songs.map(\.chart) == ["1 US 1970", "4 US 1970"])
    }
}

@Suite struct ChartStatsTests {
    private func library() -> ChartLibrary {
        var lp = CollectionItem(medium: .vinyl, album: "Help!", artist: "The Beatles"), hits = CollectionItem(medium: .cd, album: "1", artist: "THE BEATLES")
        var mix = CollectionItem(medium: .cd, album: "Sixties", artist: "Various Artists"), third = CollectionItem(medium: .cd, album: "Love Songs", artist: "The Beatles")
        lp.id = "a"; hits.id = "b"; mix.id = "c"; third.id = "d"
        lp.genres = ["Pop"]; mix.genres = ["Rock"]
        let plain = CollectionItem(medium: .cd, album: "Plain", artist: "Nobody")
        func song(_ n: Int, _ title: String, _ chart: String?, _ artist: String? = nil) -> CollectionSong {
            CollectionSong(disc: 1, number: n, title: title, artist: artist, chart: chart)
        }
        return ChartLibrary(collection: MusicCollection(items: [lp, hits, mix, third, plain], songPurchases: [:], tracks: [], filedSongs: [
            "a": [song(1, "Yesterday", "1 USA - 8 UK 1965"), song(2, "Help!", "1 USA - 1 UK 1965"), song(3, "Act Naturally", nil)],
            "b": [song(1, "YESTERDAY (Remastered)", "1 USA 1965", "THE BEATLES"), song(2, "Something", "3 USA - 4 UK 1969")],
            "c": [song(1, "Sorry Suzanne", "56 USA - 3 UK 1969", "The Hollies"), song(2, "Odd", "Grammy 1950", "X"), song(3, "Stand By Your Man", "1 Country 1968", "Tammy Wynette")],
            "d": [song(1, "Yesterday", "8 UK 1965")],
        ]), albumInfos: [:])
    }

    @Test func countsEachSongOnce() {
        let l = library()
        #expect(l.songs.count == 5 && l.itemCount == 5 && l.chartedItemCount == 4 && l.unreadable == 1)
        let y = l.songs.first { $0.title == "Yesterday" }
        #expect(Set(y?.copies.map(\.id) ?? []) == ["a", "b", "d"] && y?.artist == "The Beatles" && y?.positions.count == 2)
        #expect(l.charts.first == "UK" || l.charts.first == "US")
        #expect(Set(l.charts) == ["US", "UK", "Country"] && l.decades == [1960] && l.media == [.cd, .vinyl])
    }

    @Test func addsUp() {
        let s = ChartStats(library: library())
        #expect(s.total == ChartStats.Tally(songs: 5, ones: 3, topTen: 2) && s.hits.map(\.song.title) == ["Help!", "Yesterday", "Stand By Your Man", "Something", "Sorry Suzanne"])
        #expect(s.years.map(\.year) == Array(1965...1969) && s.years.map(\.tally.songs) == [2, 0, 0, 1, 2])
        #expect(s.artists.first?.name == "The Beatles" && s.artists.first?.tally.songs == 3 && s.artistCount == 3)
        #expect(s.albums.first?.id == "a" && s.bands.map(\.count) == [3, 2, 0, 0, 0])
        #expect(s.rivalry.both == 4 && s.rivalry.higherUS == 2 && s.rivalry.higherUK == 1 && s.rivalry.same == 1 && s.rivalry.bothOnes == 1)
        #expect(s.rivalry.ukFavorites.map(\.song.title) == ["Sorry Suzanne"] && s.rivalry.usFavorites.map(\.song.title) == ["Yesterday", "Something"])
        #expect(s.facts.contains { $0.title == "Hit you own most often" && $0.value == "Yesterday" })
        #expect(s.charts.first { $0.name == "US" }?.tally == ChartStats.Tally(songs: 4, ones: 2, topTen: 1, lower: 1))
    }

    /// A year before there were charts is a typo: the song counts, undated, and is listed to fix.
    @Test func setsOddYearsAside() {
        var a = CollectionItem(medium: .cd, album: "A", artist: "Various Artists")
        a.id = "a"
        let l = ChartLibrary(collection: MusicCollection(items: [a], songPurchases: [:], tracks: [], filedSongs: ["a": [
            CollectionSong(disc: 1, number: 1, title: "Tangled Up In Blue", artist: "BOB DYLAN", chart: "31 USA 1875"),
            CollectionSong(disc: 1, number: 2, title: "Hurricane", artist: "Bob Dylan", chart: "33 USA 1976")]]), albumInfos: [:])
        let s = ChartStats(library: l)
        #expect(l.oddYears.map(\.year) == [1875] && l.oddYears.first?.itemID == "a" && l.decades == [1970])
        #expect(s.total.songs == 2 && s.undated == 1 && s.years.map(\.year) == [1976] && s.artists.map(\.name) == ["Bob Dylan"])
    }

    /// The chart, the place and the year have to be of the same position.
    @Test func filters() {
        let l = library()
        func titles(_ f: ChartFilter) -> Set<String> { Set(ChartStats(library: l, filter: f).hits.map(\.song.title)) }
        #expect(titles(.init(chart: "UK", height: .one)) == ["Help!"])
        #expect(titles(.init(chart: "UK", height: .top10)) == ["Help!", "Yesterday", "Something", "Sorry Suzanne"])
        #expect(titles(.init(chart: "US", height: .top40, years: 1969...1969)) == ["Something"])
        #expect(titles(.init(medium: .vinyl)) == ["Help!", "Yesterday"] && titles(.init(genre: "rock")) == ["Sorry Suzanne", "Stand By Your Man"])
        #expect(titles(.init(artistKey: "tammy wynette")) == ["Stand By Your Man"] && titles(.init(years: 1970...1979)).isEmpty)
        // The other charts stay there to switch to.
        #expect(Set(ChartStats(library: l, filter: .init(chart: "UK")).charts.map(\.name)) == ["US", "UK", "Country"])
        let none = ChartStats(library: .empty)
        #expect(none.hits.isEmpty && none.years.isEmpty && none.facts.isEmpty)
    }

    @Test func lists() {
        let s = ChartStats(library: library())
        #expect(s.list("beatles 1", order: .place).map(\.song.title).contains("Yesterday") && s.list("suz", order: .title).count == 1)
        #expect(s.list("", order: .title).first?.song.title == "Help!" && s.list("", order: .newest).first?.best.year == 1969)
        #expect(s.list("", order: .oldest).map(\.song.title).prefix(2) == ["Help!", "Yesterday"])
    }
}
