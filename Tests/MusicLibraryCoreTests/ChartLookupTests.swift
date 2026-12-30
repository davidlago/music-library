import Foundation
import Testing
@testable import MusicLibraryCore

/// Fixtures `wikipedia_singles_*` are rows of real Wikipedia tables (CC BY-SA).
@Suite struct ChartLookupTests {
    static func singles(_ name: String) throws -> [ChartSingle] {
        try WikipediaChartParser.singles(html: String(decoding: TestSupport.fixture(name, ext: "html"), as: UTF8.self), page: "Page")
    }

    /// Without where it was found.
    private func plain(_ s: ChartSingle) -> ChartSingle { ChartSingle(title: s.title, year: s.year, us: s.us, uk: s.uk, page: s.page) }

    // MARK: Reading Wikipedia

    @Test func readsSinglesNotAlbums() throws {
        let all = try Self.singles("wikipedia_singles_manilow")
        let mandy = try #require(all.first { $0.title == "Mandy" })
        #expect(plain(mandy) == ChartSingle(title: "Mandy", year: 1974, us: 1, uk: 11, page: "Page"))
        #expect(mandy.sectionURL.absoluteString == "https://en.wikipedia.org/wiki/Page#Singles")
        #expect(mandy.rowURL.absoluteString == "https://en.wikipedia.org/wiki/Page#Singles:~:text=%22Mandy%22,-%2F%20%22Something%27s%20Comin%27")
        // The year cell spans the singles of that year.
        #expect(all.first { $0.title == "I Write the Songs" }.map(plain) == ChartSingle(title: "I Write the Songs", year: 1975, us: 1, page: "Page"))
        // A flip side has no place of its own; what didn't chart in the US or UK isn't listed; nor are albums.
        #expect(!all.contains { ["Something's Comin' Up", "Sweetwater Jones", "Barry Manilow II"].contains($0.title) })
        #expect(all.allSatisfy { $0.us != nil || $0.uk != nil })
    }

    @Test func readsOlderTables() throws {
        let all = try Self.singles("wikipedia_singles_cochran")
        // It came out again, under "Charting reissues": each time is listed.
        #expect(all.filter { $0.title == "Summertime Blues" }.map { [$0.year, $0.us, $0.uk] } == [[1958, 8, 18], [1966, nil, 55], [1968, nil, 34], [1975, nil, 53]])
        #expect(all.contains { $0.title == "Hallelujah, I Love Her So" && $0.uk == 22 && $0.us == nil && $0.year == 1959 })
        #expect(!all.contains { $0.title == "Love Again" })
    }

    private func table(_ header: String, _ rows: String, heading: String = "Singles") -> String {
        "<h3>\(heading)</h3><table class=\"wikitable\"><tbody><tr>\(header)</tr>\(rows)</tbody></table>"
    }

    @Test func columnsByNameAndLink() throws {
        let html = table("<th>Year</th><th>Single</th><th>US R&amp;B</th><th><a title=\"Billboard Hot 100\">US</a><sup>[3]</sup></th><th>UK</th>",
                         "<tr><td>1961</td><td>\"Song\"</td><td>1</td><td>7<sup>[A]</sup></td><td>—</td></tr>")
            + table("<th>Year</th><th>Title</th><th><a title=\"Billboard 200\">US</a></th>", "<tr><td>1961</td><td>\"Album\"</td><td>3</td></tr>", heading: "Releases")
            + table("<th>Year</th><th>Title</th><th>US</th>", "<tr><td>1961</td><td>\"Best Of\"</td><td>3</td></tr>", heading: "Studio albums")
        #expect(try WikipediaChartParser.singles(html: html, page: "P").map(plain) == [ChartSingle(title: "Song", year: 1961, us: 7, page: "P")])
    }

    @Test func eachSideWithItsPlace() throws {
        let html = table("<th>Year</th><th>Titles (A-side, B-side)<br>Both sides from same album except where indicated</th><th>US</th><th>UK</th>",
                         "<tr><td>1960</td><td>\"I'm Sorry\"<br>b/w \"That's All You Gotta Do\"</td><td>1<br>6</td><td>12</td></tr>"
                             + "<tr><td>1961</td><td>\"Dum Dum\"<br>b/w \"Eventually\"</td><td>4</td><td>22</td></tr>")
        #expect(try WikipediaChartParser.singles(html: html, page: "P").map(plain) == [
            ChartSingle(title: "I'm Sorry", year: 1960, us: 1, uk: 12, page: "P"), ChartSingle(title: "That's All You Gotta Do", year: 1960, us: 6, page: "P"),
            ChartSingle(title: "Dum Dum", year: 1961, us: 4, uk: 22, page: "P"),
        ])
    }

    @Test func oddTablesAreHarmless() throws {
        for html in ["", "<table>", "<table><tr></tr></table>", table("<th>Title</th><th>US</th>", ""),
                     table("<th rowspan=99999 colspan=99999>Title</th><th>US</th>", "<tr><td rowspan=\"-3\">\"A\"</td></tr>"),
                     table("<th>Title</th><th>US</th>", "<tr><td>\"A\"</td><td>999</td></tr><tr><td>\"B\"</td><td>0</td></tr>")] {
            #expect(try WikipediaChartParser.singles(html: html, page: "P").isEmpty)
        }
    }

    /// The markup of The Archies' discography, cut down.
    private let archies = """
        <div class="mw-heading"><h2 id="Singles">Singles</h2></div><table class="wikitable"><tbody>
        <tr><th rowspan="2">Year</th><th rowspan="2">Titles (A-side, B-side)<br />Both sides from same album except where indicated</th><th colspan="2">Peak chart positions</th></tr>
        <tr><th><a href="/wiki/Billboard_Hot_100" title="Billboard Hot 100">US</a><sup id="cite&#95;ref-4" class="reference"><a href="#cite_note-4">[4]</a></sup></th>
        <th><a href="/wiki/UK_Singles_Chart" title="UK Singles Chart">UK</a><br /><sup class="reference"><a href="#cite_note-bad">[3]</a></sup><sup class="reference"><a href="#cite_note-14">[14]</a></sup></th></tr>
        <tr><th>1969</th><td>"<a href="/wiki/Sugar,_Sugar" title="Sugar, Sugar">Sugar, Sugar</a>"<br />b/w "Melody Hill"</td><td>1</td><td>1</td></tr>
        <tr><th>1970</th><td>"<a class="new" href="/w/index.php?title=X" title="Another (page does not exist)">Another</a>"</td><td>40<sup><a href="#cite_note-5">[5]</a></sup></td><td>—</td></tr>
        </tbody></table><ol class="references">
        <li id="cite&#95;note-4"><a rel="nofollow" class="external text" href="https://web.archive.org/web/2012/http://www.billboard.com/artist/the-archies">Archies</a></li>
        <li id="cite&#95;note-5"><a class="external text" href="https://www.example.com/chart">Elsewhere</a></li>
        <li id="cite&#95;note-bad"><a class="external text" href="javascript:alert(1)">Bad</a></li>
        <li id="cite&#95;note-14"><a class="external text" href="https://www.officialcharts.com/artist/13785/archies/">Archies</a></li></ol>
        """

    @Test func saysWhereToCheck() throws {
        let all = try WikipediaChartParser.singles(html: archies, page: "The Archies discography")
        let sugar = try #require(all.first)
        #expect(sugar.article == "Sugar, Sugar" && sugar.cited["UK"]?.host == "www.officialcharts.com" && sugar.cited["US"]?.host == "web.archive.org")
        // A link to an article nobody wrote isn't one; a place's own footnote comes before its column's.
        #expect(all.last?.article == nil && all.last?.cited.mapValues(\.absoluteString) == ["US": "https://www.example.com/chart"])

        let rows = [AlbumTracklist.Row.missing(TracklistEntry(disc: 1, number: 1, title: "Sugar Sugar", artist: "THE ARCHIES", duration: nil))]
        let filed = [CollectionSong(disc: 1, number: 1, title: "Sugar Sugar", artist: "THE ARCHIES", chart: "1 USA 1969 - 2 UK 1970")]
        let conflict = try #require(ChartUpdate(rows: rows, filed: filed, albumArtist: "", found: [ChartLookup.key("The Archies"): all]).conflicts.first)
        #expect(conflict.mine == "#2 UK (1970)" && conflict.found == "#1 UK (1969)")
        #expect(conflict.sources.map(\.name) == ["Official Charts", "Song's article", "Wikipedia table (UK column)"])
        #expect(conflict.sources.map(\.url.absoluteString) == [
            "https://www.officialcharts.com/artist/13785/archies/", "https://en.wikipedia.org/wiki/Sugar,_Sugar",
            "https://en.wikipedia.org/wiki/The_Archies_discography#Singles:~:text=%22Sugar%2C%20Sugar%22,-b%2Fw%20%22Melody%20Hill%22",
        ])
        // Both charts differing: a source for each, and the row once.
        let both = ChartUpdate.change("9 USA - 9 UK 1969", [sugar]).replaced.map { ChartSource.sources($0.from).map(\.name) }
        #expect(both == ["Billboard (archived)", "Official Charts", "Song's article", "Wikipedia table (US and UK columns)"])
    }

    // MARK: Matching

    @Test func titlesMatch() {
        let all = ["Don't Stand So Close to Me", "Don't Stand So Close to Me '86", "(I Can't Get No) Satisfaction", "Mandy", "Rock & Roll"]
            .map { ChartSingle(title: $0, us: 1, page: "P") }
        func match(_ title: String) -> [String] { ChartMatcher.singles(for: title, in: all).map(\.title) }
        #expect(match("Don’t Stand So Close To Me") == ["Don't Stand So Close to Me"])
        #expect(match("DONT STAND SO CLOSE TO ME") == ["Don't Stand So Close to Me"])
        #expect(match("Satisfaction") == ["(I Can't Get No) Satisfaction"])
        #expect(match("Mandy (2006 Remaster)") == ["Mandy"])
        #expect(match("Rock and Roll") == ["Rock & Roll"])
        // Another recording didn't chart; another song certainly didn't.
        #expect(match("Mandy (Live at the Ritz)").isEmpty && match("Mandy (Demo)").isEmpty && match("Candy").isEmpty && match("").isEmpty)
    }

    @Test func artistsToTry() {
        #expect(ChartMatcher.artists("Various Artists").isEmpty && ChartMatcher.artists(" ").isEmpty)
        #expect(ChartMatcher.artists("ABBA") == ["ABBA"])
        #expect(ChartMatcher.artists("Bill Medley & Jennifer Warnes") == ["Bill Medley & Jennifer Warnes", "Bill Medley", "Jennifer Warnes"])
        #expect(ChartMatcher.artists("Michael McDonald with Patti LaBelle").contains("Patti LaBelle"))
    }

    @Test func pagesOfTheArtist() {
        let found = ["Santana (band)", "Santana (1969 album)", "Carlos Santana discography", "Santana discography", "Santana singles discography", "Abraxas"]
        #expect(ChartMatcher.pages(found, artist: "SANTANA") == ["Santana singles discography", "Santana discography", "Santana (band)"])
        #expect(ChartMatcher.pages(["Bill Haley & His Comets discography"], artist: "BILL HALEY AND HIS COMETS").count == 1)
        #expect(ChartMatcher.pages(["The Archies discography"], artist: "Archies").count == 1)
        // Some discographies share their page with films.
        #expect(ChartMatcher.pages(["Neil Young", "Neil Young discography and filmography", "Harvest (Neil Young album)", "Crosby, Stills, Nash & Young discography"],
                                   artist: "Neil Young") == ["Neil Young discography and filmography", "Neil Young"])
    }

    // MARK: What changes

    private func change(_ filed: String?, _ singles: [(Int?, Int?, Int?)]) -> (filled: String?, mine: String?, found: String?, chart: String?) {
        let c = ChartUpdate.change(filed, singles.map { ChartSingle(title: "S", year: $0.2, us: $0.0, uk: $0.1, page: "P") })
        return (c.filled, c.replaced?.mine, c.replaced?.found, c.replaced?.chart)
    }

    @Test func fillsBlanksOnly() {
        #expect(change(nil, [(1, 10, 1965)]) == ("1 US - 10 UK 1965", nil, nil, nil))
        #expect(change("1 USA 1965", [(1, 10, 1965)]) == ("1 US - 10 UK 1965", nil, nil, nil))
        #expect(change("1 USA", [(1, nil, 1965)]) == ("1 US 1965", nil, nil, nil))
        // Agreeing, or peaking the year after it came out, changes nothing; nor does a reissue years later.
        #expect(change("1 USA - 10 UK 1965", [(1, 10, 1965)]) == (nil, nil, nil, nil))
        #expect(change("1 USA 1966", [(1, nil, 1965)]) == (nil, nil, nil, nil))
        #expect(change("67 UK 2005", [(nil, 67, 1973)]) == (nil, nil, nil, nil))
        // Another chart stays.
        #expect(change("1 Country 1978", [(18, nil, 1978)]).filled.flatMap(ChartPosition.parse)?.count == 2)
        // Words, and a place on a chart it doesn't name, aren't touched.
        #expect(change("Grammy 1950", [(1, nil, 1950)]) == (nil, nil, nil, nil))
        #expect(change("7", [(1, nil, 1950)]) == (nil, nil, nil, nil))
        #expect(change(nil, [(nil, nil, 1950)]) == (nil, nil, nil, nil))
    }

    @Test func asksBeforeOverwriting() {
        #expect(change("44 USA 1960", [(4, nil, 1961)]) == (nil, "#44 US (1960)", "#4 US (1961)", "4 US 1961"))
        // The UK place is added either way; only the US one is a question.
        #expect(change("44 USA 1961", [(4, 8, 1961)]) == ("44 US - 8 UK 1961", "#44 US (1961)", "#4 US (1961)", "4 US - 8 UK 1961"))
        // It can't have charted a century before it came out.
        #expect(change("1 USA 1856", [(1, nil, 1956)]) == (nil, "#1 US (1856)", "#1 US (1956)", "1 US 1956"))
    }

    @Test func reissuesCountAtTheirBest() {
        let rhapsody: [(Int?, Int?, Int?)] = [(9, 1, 1975), (2, 1, 1992)]
        let filled = change(nil, rhapsody).filled.flatMap(ChartPosition.parse)
        #expect(filled.map(Set.init) == [ChartPosition(peak: 2, chart: "US", year: 1992), ChartPosition(peak: 1, chart: "UK", year: 1975)])
        // Either run is right.
        #expect(change("9 USA - 1 UK 1975", rhapsody) == (nil, nil, nil, nil))
    }

    private let filed = [
        CollectionSong(disc: 1, number: 1, title: "Mandy", chart: "3 USA 1974", note: "Mine"),
        CollectionSong(disc: 1, number: 2, title: "It's a Miracle", chart: "12 USA 1975"),
        CollectionSong(disc: 1, number: 9, title: "Something Else", chart: "5 UK 1975"),
    ]
    private var rows: [AlbumTracklist.Row] {
        ["Mandy", "It's a Miracle", "I Write the Songs", "An Album Track"].enumerated().map { i, t in
            .missing(TracklistEntry(disc: 1, number: i + 1, title: t, artist: "", duration: nil))
        }
    }

    @Test func updatesAnAlbum() throws {
        let singles = try Self.singles("wikipedia_singles_manilow")
        let update = ChartUpdate(rows: rows, filed: filed, albumArtist: "Barry Manilow", found: [ChartLookup.key("BARRY MANILOW"): singles])
        #expect(update.matched == 3 && update.added == 2 && update.pages.map(\.absoluteString) == ["https://en.wikipedia.org/wiki/Page#Singles"])
        #expect(update.songs.count == 4)
        #expect(update.songs[0].chart == "3 US - 11 UK 1974" && update.songs[0].note == "Mine")
        #expect(update.songs[1] == filed[1] && update.songs[2] == filed[2])
        #expect(update.songs[3].title == "I Write the Songs" && update.songs[3].number == 3 && update.songs[3].chart == "1 US 1975")
        let conflict = try #require(update.conflicts.first)
        #expect(update.conflicts.count == 1 && conflict.title == "Mandy" && conflict.mine == "#3 US (1974)" && conflict.found == "#1 US (1974)")

        let replaced = ChartUpdate.replacing(update.conflicts, in: update.songs)
        #expect(replaced[0].chart == "1 US - 11 UK 1974" && replaced[0].note == "Mine" && replaced.dropFirst() == update.songs.dropFirst())
        #expect(ChartUpdate.replacing([], in: update.songs) == update.songs)
        // Edited meanwhile: the edit stays.
        var edited = update.songs
        edited[0].chart = "2 US 1974"
        #expect(ChartUpdate.replacing(update.conflicts, in: edited) == edited)
        // Looking again finds nothing new.
        let again = ChartUpdate(rows: rows, filed: replaced, albumArtist: "Barry Manilow", found: [ChartLookup.key("Barry Manilow"): singles])
        #expect(again.added == 0 && again.conflicts.isEmpty && again.songs == replaced)
    }

    /// "The Needle and the Damage Done" on "Harvest" (1972) isn't the live single from "Unplugged" (1993).
    @Test func laterLiveVersionsAreNotTheAlbums() throws {
        let html = table("<th>Year</th><th>Title</th><th>US</th><th>UK</th><th>Album</th>",
                         "<tr><td>1972</td><td>\"Heart of Gold\"/\"Sugar Mountain\"</td><td>1</td><td>10</td><td>Harvest</td></tr>"
                             + "<tr><td>1993</td><td>\"The Needle and the Damage Done\"/\"You and Me\" (live)</td><td>—</td><td>75</td><td>Unplugged</td></tr>"
                             + "<tr><td>1993</td><td>\"Harvest Moon\"</td><td>—</td><td>36</td><td>Harvest Moon</td></tr>")
        let singles = try WikipediaChartParser.singles(html: html, page: "P")
        #expect(singles.map(\.isLive) == [false, true, false])
        func charts(_ year: Int?, _ titles: [String]) -> [String?] {
            let rows = titles.enumerated().map { AlbumTracklist.Row.missing(TracklistEntry(disc: 1, number: $0.offset + 1, title: $0.element, artist: "", duration: nil)) }
            let songs = ChartUpdate(rows: rows, filed: [], albumArtist: "Neil Young", albumYear: year, found: [ChartLookup.key("Neil Young"): singles]).songs
            return titles.map { t in songs.first { $0.title == t }?.chart }
        }
        let harvest = ["Heart of Gold", "The Needle and the Damage Done"]
        #expect(charts(1972, harvest) == ["1 US - 10 UK 1972", nil])
        #expect(charts(1993, harvest)[1] == "75 UK 1993" && charts(nil, harvest)[1] == "75 UK 1993")
        // A studio song that came out as a single later still counts.
        #expect(charts(1972, ["Harvest Moon"]) == ["36 UK 1993"])
    }

    @Test func nothingFoundChangesNothing() {
        let update = ChartUpdate(rows: rows, filed: filed, albumArtist: "Barry Manilow", found: [:])
        #expect(update.songs == filed && update.added == 0 && update.matched == 0 && update.conflicts.isEmpty)
    }

    // MARK: Asking Wikipedia

    private actor Wiki {
        var asked: [String] = []
        let pages: [String: String]
        init(_ pages: [String: String]) { self.pages = pages }
        func get(_ url: URL) throws -> Data? {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func value(_ n: String) -> String? { items.first { $0.name == n }?.value }
            #expect(url.host == "en.wikipedia.org" && url.scheme == "https")
            let answer: [String: Any]
            if let page = value("page") {
                asked.append(page)
                answer = ["parse": ["title": page, "text": pages[page] ?? ""]]
            } else {
                asked.append("?" + (value("srsearch") ?? ""))
                answer = ["query": ["search": pages.keys.sorted().map { ["title": $0] }]]
            }
            return try JSONSerialization.data(withJSONObject: answer)
        }
    }

    @Test func findsADuoThroughItsMembers() async throws {
        let song = table("<th>Year</th><th>Title</th><th>US</th><th>UK</th>",
                         "<tr><td>1987</td><td>\"(I've Had) The Time of My Life\" <small>(with Jennifer Warnes)</small></td><td>1</td><td>6</td></tr>")
        let wiki = Wiki(["Bill Medley": song, "Jennifer Warnes discography": song, "Time": ""])
        let finder = ChartFinder(get: { try await wiki.get($0) }, spacing: .zero)
        let rows = [AlbumTracklist.Row.missing(TracklistEntry(disc: 1, number: 1, title: "(I've Had) The Time Of My Life", artist: "BILL MEDLEY & JENNIFER WARNES", duration: nil))]
        let credits = ChartLookup.credits(rows: rows, filed: [], albumArtist: "Various Artists")
        #expect(credits == ["BILL MEDLEY & JENNIFER WARNES"])
        let found = try await ChartLookup.find(credits, finder: finder)
        let update = ChartUpdate(rows: rows, filed: [], albumArtist: "Various Artists", found: found)
        #expect(update.songs.map(\.chart) == ["1 US - 6 UK 1987"])
        // Asked once per artist, however many albums.
        let before = await wiki.asked.count
        _ = try await ChartLookup.find(credits, finder: finder)
        #expect(await wiki.asked.count == before)
    }

    @Test func aLinkedArticleComesAfterDiscographies() async throws {
        let one = table("<th>Year</th><th>Title</th><th>US</th>", "<tr><td>1982</td><td>\"Words\"</td><td>42</td></tr>")
        let wiki = Wiki(["Missing Persons (band)": one, "Missing Persons (TV series)": ""])
        let finder = ChartFinder(get: { try await wiki.get($0) }, spacing: .zero)
        let found = try await finder.singles(artist: "Missing Persons", article: URL(string: "https://en.wikipedia.org/wiki/Missing_Persons_(band)"))
        #expect(found.map(\.us) == [42])
        #expect(await wiki.asked == ["?Missing Persons discography", "Missing Persons (band)"])
    }

    /// Wikipedia sends "too busy" as an ordinary answer: it isn't "nothing found".
    @Test func aBusyWikipediaIsAskedAgain() async throws {
        actor Busy {
            var left: Int, asked = 0
            let wiki: Wiki
            init(_ times: Int, _ wiki: Wiki) { left = times; self.wiki = wiki }
            func get(_ url: URL) async throws -> Data? {
                asked += 1
                guard left > 0 else { return try await wiki.get(url) }
                left -= 1
                return Data(#"{"error":{"code":"cirrussearch-too-busy-error","info":"Search is currently too busy. Please try again later."}}"#.utf8)
            }
        }
        let wiki = Wiki(["ABBA discography": table("<th>Year</th><th>Title</th><th>US</th>", "<tr><td>1976</td><td>\"Dancing Queen\"</td><td>1</td></tr>")])
        let twice = Busy(2, wiki)
        let finder = ChartFinder(get: { try await twice.get($0) }, spacing: .zero, busyWaits: [.zero, .zero])
        #expect(try await finder.singles(artist: "ABBA").map(\.us) == [1])
        // Still busy: it says so, and the next look asks again.
        let longer = Busy(3, wiki)
        let other = ChartFinder(get: { try await longer.get($0) }, spacing: .zero, busyWaits: [.zero, .zero])
        await #expect(throws: ChartLookupError.busy) { try await other.singles(artist: "ABBA") }
        #expect(try await other.singles(artist: "ABBA").map(\.us) == [1])
    }

    /// A page that isn't there is just nothing found.
    @Test func aMissingPageIsNothingFound() async throws {
        let finder = ChartFinder(get: { url in
            Data((url.absoluteString.contains("list=search") ? #"{"query":{"search":[{"title":"ABBA discography"}]}}"# : #"{"error":{"code":"missingtitle"}}"#).utf8)
        }, spacing: .zero, busyWaits: [])
        #expect(try await finder.singles(artist: "ABBA").isEmpty)
    }

    @Test func aFailureIsReported() async {
        let finder = ChartFinder(get: { _ in throw NetworkError.http(429, "") }, spacing: .zero)
        await #expect(throws: NetworkError.self) { try await ChartLookup.find(["ABBA"], finder: finder) }
    }
}
