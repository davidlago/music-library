import Foundation

// Looking up where songs charted: the singles tables of Wikipedia's discographies list each single's best place on the
// US Hot 100 and the UK chart, and its year. `ChartUpdate` then says what that adds to a copy's songs and what it would
// overwrite.

/// A single as a Wikipedia table lists it.
public struct ChartSingle: Hashable, Sendable {
    public var title: String
    public var year: Int?
    /// Best places, 1...100; nil when it didn't chart or the table has no such column.
    public var us: Int?
    public var uk: Int?
    /// Whether the row is for a live version: it says so by the titles, or the album it's from does.
    public var isLive = false
    /// The article it's in.
    public var page: String
    /// Where in the article: its section's anchor, and a text directive that finds the single's row.
    public var section = ""
    var highlight = ""
    /// The single's own article, when the table links one.
    public var article: String?
    /// What the table cites for each chart ("US", "UK"): the chart's own site, mostly.
    public var cited: [String: URL] = [:]

    public init(title: String, year: Int? = nil, us: Int? = nil, uk: Int? = nil, page: String) {
        self.title = title; self.year = year; self.us = us; self.uk = uk; self.page = page
    }

    /// The article's address, at the table it's in.
    public var sectionURL: URL { Self.url(page: page, fragment: section) }

    /// The article at the single's row: browsers scroll to it and highlight it, or stop at the section when they can't.
    public var rowURL: URL { Self.url(page: page, fragment: section + (highlight.isEmpty ? "" : ":~:text=" + highlight)) }

    private static func url(page: String, fragment: String) -> URL {
        let page = WikipediaArticleFinder.pageURL(title: page)
        return fragment.isEmpty ? page : URL(string: page.absoluteString + "#" + fragment) ?? page
    }
}

/// Somewhere to check a position.
public struct ChartSource: Hashable, Identifiable, Sendable {
    public var id: String { url.absoluteString }
    /// "Official Charts", "Song's article", "Wikipedia table (UK column)".
    public var name: String
    public var url: URL

    /// Where a single's places on these charts can be checked: the chart's own site first.
    static func sources(_ found: [(chart: String, single: ChartSingle)]) -> [ChartSource] {
        var out = found.compactMap { f in f.single.cited[f.chart]?.webLink.map { ChartSource(name: siteName($0), url: $0) } }
        out += found.compactMap { $0.single.article }.map { ChartSource(name: "Song's article", url: WikipediaArticleFinder.pageURL(title: $0)) }
        var rows: [(url: URL, charts: [String])] = []
        for f in found {
            if let i = rows.firstIndex(where: { $0.url == f.single.rowURL }) { rows[i].charts.append(f.chart) } else { rows.append((f.single.rowURL, [f.chart])) }
        }
        out += rows.map { ChartSource(name: "Wikipedia table (\($0.charts.joined(separator: " and ")) column\($0.charts.count == 1 ? "" : "s"))", url: $0.url) }
        var seen = Set<URL>()
        return out.filter { seen.insert($0.url).inserted }
    }

    static func siteName(_ url: URL) -> String {
        let host = (url.host ?? "").lowercased()
        // "web.archive.org/web/2012…/http://www.billboard.com/…"
        if host == "web.archive.org", let inner = url.absoluteString.range(of: "http", options: .backwards),
           let original = URL(webLink: String(url.absoluteString[inner.lowerBound...])), original.host?.lowercased() != host {
            return siteName(original) + " (archived)"
        }
        for (domain, name) in [("officialcharts.com", "Official Charts"), ("theofficialcharts.com", "Official Charts"), ("billboard.com", "Billboard"),
                               ("allmusic.com", "AllMusic"), ("worldradiohistory.com", "World Radio History"), ("archive.org", "Internet Archive")] where host == domain || host.hasSuffix("." + domain) {
            return name
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// Which singles a song is.
public enum ChartMatcher {
    /// Words in a title's brackets that make it another recording than the one that charted, unless the single has them too.
    private static let otherTakes: Set<String> = [
        "live", "demo", "karaoke", "instrumental", "acoustic", "rehearsal", "outtake", "alternate", "medley", "reprise", "interview",
    ]

    public static func singles(for title: String, in all: [ChartSingle]) -> [ChartSingle] {
        let full = name(title), short = CollectionSong.shortTitle(title)
        guard !full.isEmpty else { return [] }
        let same = all.filter { name($0.title) == full }
        if !same.isEmpty { return same }
        let extra = Set(full.split(separator: " ").map(String.init)).subtracting(short.split(separator: " ").map(String.init))
        guard extra.isDisjoint(with: otherTakes) else { return [] }
        return all.filter { apostrophes(CollectionSong.shortTitle($0.title)) == apostrophes(short) }
    }

    private static func name(_ s: String) -> String {
        TextNormalizer.normalize(s.filter { !"'’‘`".contains($0) }.replacingOccurrences(of: "&", with: " and "))
    }

    /// "don t" is "dont": tables and labels disagree on apostrophes.
    private static func apostrophes(_ s: String) -> String { s.replacingOccurrences(of: " ", with: "") }

    // MARK: Artists

    /// The artists to look a song up under: the one credited, and when they have no singles listed, each of a duo ("Bill
    /// Medley & Jennifer Warnes"), whose discographies have what they made together. Empty for various artists.
    public static func artists(_ credit: String) -> [String] {
        let credit = credit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !credit.isEmpty, credit.count <= 200, !["various", "various artists", "va", "unknown artist"].contains(TextNormalizer.normalize(credit)) else { return [] }
        var parts = [credit]
        for separator in [" feat. ", " ft. ", " featuring ", " with ", " duet with ", " & ", " and ", " y ", " / ", "/", ";", " + "] {
            parts = parts.flatMap { split($0, separator) }
        }
        var seen = Set<String>()
        return ([credit] + parts.prefix(4)).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && seen.insert(TextNormalizer.normalize($0)).inserted }
    }

    private static func split(_ s: String, _ separator: String) -> [String] {
        s.replacingOccurrences(of: separator, with: "\u{1}", options: .caseInsensitive).components(separatedBy: "\u{1}")
    }

    /// How a discography's title ends: "Neil Young discography and filmography" is one too.
    private static var discography: Regex<(Substring, Substring?)> { #/(?i)( singles)? discography(?: and [a-z]+)?$/# }

    /// Whether an article is a discography, not the artist's own.
    static func isDiscography(_ title: String) -> Bool { title.firstMatch(of: discography) != nil }

    /// The search results that are the artist's: "Missing Persons (band)", "Brenda Lee discography", discographies first.
    static func pages(_ titles: [String], artist: String) -> [String] {
        func key(_ s: String) -> String {
            var words = name(s).split(separator: " ").map(String.init)
            if words.count > 1, words.first == "the" { words.removeFirst() }
            return words.joined(separator: " ")
        }
        let wanted = key(artist)
        guard !wanted.isEmpty else { return [] }
        func rank(_ title: String) -> Int? {
            var base = title, isDiscography = false, isSingles = false
            if let suffix = title.firstMatch(of: discography) {
                base = String(title[..<suffix.range.lowerBound]); isDiscography = true; isSingles = suffix.1 != nil
            }
            if let bracket = base.range(of: " (", options: .backwards), base.hasSuffix(")") {
                // "Santana (album)" isn't about the artist.
                let kind = base[bracket.upperBound...].lowercased()
                guard !["album", "song", "film", "ep", "disambiguation"].contains(where: { kind.contains($0) }) else { return nil }
                base = String(base[..<bracket.lowerBound])
            }
            guard key(base) == wanted else { return nil }
            return isSingles ? 0 : isDiscography ? 1 : 2
        }
        var seen = Set<String>()
        return titles.enumerated().compactMap { i, t in rank(t).map { (rank: $0, index: i, title: t) } }
            .sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }.map(\.title).filter { seen.insert($0).inserted }
    }
}

/// What a lookup changes on a copy's songs.
public struct ChartUpdate: Equatable, Sendable {
    /// A song whose filed position differs from the one found.
    public struct Conflict: Identifiable, Hashable, Sendable {
        public var id: Int
        public var title: String
        /// What's filed, as text to show ("#3 UK (1976)"), and what it would become.
        public var mine: String
        public var found: String
        /// Where to check what was found.
        public var sources: [ChartSource]
        /// The filed song and the text to file instead.
        var song: CollectionSong
        var chart: String
    }

    /// All the songs to file, with what was missing filled in; conflicts are left as they were.
    public var songs: [CollectionSong]
    /// How many songs got a position, or one more, or its year.
    public var added = 0
    public var conflicts: [Conflict] = []
    /// How many of the album's songs were found.
    public var matched = 0
    /// The tables the added positions came from.
    public var pages: [URL] = []

    /// `find` gives the singles a song may be, by its artist credit and title. `albumYear` is when the album first came
    /// out: a live version from years later isn't the recording on it.
    public init(rows: [AlbumTracklist.Row], filed: [CollectionSong], albumArtist: String, albumYear: Int? = nil, find: (_ artist: String, _ title: String) -> [ChartSingle]) {
        songs = filed
        let rows = rows.isEmpty ? filed.map { AlbumTracklist.Row.missing($0.entry) } : rows
        let byRow = CollectionSong.lineUp(filed, with: rows).byRow
        var used = Set<Int>()
        for row in rows {
            let blank = CollectionSong(row: row)
            var index: Int?
            if let song = byRow[row.id] {
                index = filed.indices.first { !used.contains($0) && filed[$0] == song }
                if let index { used.insert(index) }
            }
            let song = index.map { filed[$0] } ?? blank
            let singles = find(song.artist ?? blank.artist ?? albumArtist, blank.title).filter { single in
                guard single.isLive, let albumYear, let year = single.year else { return true }
                return year <= albumYear + 1
            }
            guard let page = singles.first?.sectionURL else { continue }
            matched += 1
            let change = Self.change(song.chart, singles)
            if let chart = change.filled {
                var changed = song
                changed.chart = chart
                if let index { songs[index] = changed } else { songs.append(changed) }
                added += 1
                if !pages.contains(page) { pages.append(page) }
            }
            if let (mine, found, chart, from) = change.replaced {
                var current = song
                current.chart = change.filled ?? song.chart
                conflicts.append(Conflict(id: conflicts.count, title: blank.title, mine: mine, found: found, sources: ChartSource.sources(from), song: current, chart: chart))
            }
        }
    }

    /// The songs with the chosen conflicts replaced. A song changed since then keeps the change.
    public static func replacing(_ conflicts: [Conflict], in songs: [CollectionSong]) -> [CollectionSong] {
        var songs = songs
        for c in conflicts {
            guard let i = songs.firstIndex(where: { $0 == c.song.normalized() || $0 == c.song }) else { continue }
            songs[i].chart = c.chart
        }
        return songs
    }

    /// What the singles add to a song's filed text without touching what's there, and what they'd overwrite.
    static func change(_ filed: String?, _ singles: [ChartSingle]) 
        -> (filled: String?, replaced: (mine: String, found: String, chart: String, from: [(chart: String, single: ChartSingle)])?) {
        let current: [ChartPosition]
        if let filed, !filed.isEmpty {
            // Words that aren't positions ("Grammy 1950") are left alone.
            guard let read = ChartPosition.parse(filed) else { return (nil, nil) }
            current = read
        } else { current = [] }
        var filled = current, replaced = current
        var isFilled = false, mine: [ChartPosition] = [], found: [ChartPosition] = [], from: [(chart: String, single: ChartSingle)] = []
        for (chart, peak) in [("US", \ChartSingle.us), ("UK", \ChartSingle.uk)] {
            let listed = singles.compactMap { s in s[keyPath: peak].map { ChartPosition(peak: $0, chart: chart, year: s.year) } }
            // Songs come out again ("Bohemian Rhapsody" in 1975 and 1992): the best place counts, the first time it got there.
            guard let best = listed.min(by: { ($0.peak, $0.year ?? 9999) < ($1.peak, $1.year ?? 9999) }) else { continue }
            let own = current.indices.filter { current[$0].chart == chart }
            // "7" alone may be either chart: right if it's this one's place, else not known to be wrong.
            if own.isEmpty, current.contains(where: { $0.chart == nil }) { continue }
            guard let i = own.min(by: { current[$0].peak < current[$1].peak }) else {
                filled.append(best); replaced.append(best); isFilled = true
                continue
            }
            let same = listed.filter { $0.peak == current[i].peak }
            if same.isEmpty {
                mine.append(current[i]); found.append(best)
                if let single = singles.first(where: { $0[keyPath: peak] == best.peak && $0.year == best.year }) { from.append((chart, single)) }
                replaced[i] = best
            } else if let year = current[i].year {
                // Tables have the year a single came out: it may peak the year after, or decades later when it's reissued,
                // but not before (1856 for 1956).
                if let first = same.compactMap(\.year).min(), year < first - 1 {
                    mine.append(current[i]); replaced[i].year = first; found.append(replaced[i])
                    if let single = singles.first(where: { $0[keyPath: peak] == current[i].peak && $0.year == first }) { from.append((chart, single)) }
                }
            } else if let year = same.compactMap(\.year).min() {
                filled[i].year = year; replaced[i].year = year; isFilled = true
            }
        }
        let added = isFilled ? text(filled) : nil
        guard !found.isEmpty else { return (added, nil) }
        return (added, (mine: ChartPosition.text(mine), found: ChartPosition.text(found), chart: text(replaced), from: from))
    }

    /// As it's typed: "1 US - 10 UK 1965".
    private static func text(_ positions: [ChartPosition]) -> String {
        ChartFields(positions.map(\.filed).joined(separator: " - ")).text ?? ""
    }
}

#if os(macOS)
/// Reads the singles tables of a Wikipedia article (macOS: `XMLDocument`).
enum WikipediaChartParser {
    private struct Cell {
        var isHeader: Bool
        var lines: [String]
        /// The articles it links, with the links' text.
        var links: [(text: String, title: String)]
        /// The ids of the footnotes it cites.
        var notes: [String]
        var rows: Int
        var columns: Int
    }

    static func singles(html: String, page: String) throws -> [ChartSingle] {
        let doc = try HTMLFragment(html)
        var out: [ChartSingle] = []
        // Headings and tables in the order they come, so each table knows its section.
        var section = "", anchor = ""
        let cited = citations(doc)
        for node in doc.all("//*[self::h2 or self::h3 or self::h4 or self::table]").prefix(400) {
            if node.name != "table" {
                section = node.text.lowercased()
                anchor = (node.attr("id") ?? node.all(".//span[@id]").first?.attr("id") ?? "").addingPercentEncoding(withAllowedCharacters: anchorCharacters) ?? ""
                continue
            }
            let isAlbums = ["album", "extended play", "video", "compilation"].contains { section.contains($0) } && !section.contains("single")
            guard !isAlbums else { continue }
            out += read(grid(node), page: page, isSingles: section.contains("single"), cited: cited).map {
                var single = $0
                single.section = anchor
                return single
            }
            if out.count > 3000 { break }
        }
        return out
    }

    private static let anchorCharacters = CharacterSet.urlFragmentAllowed.subtracting(CharacterSet(charactersIn: ":~#"))

    /// The web page each footnote cites, by the footnote's id. Untrusted: only web links.
    private static func citations(_ doc: HTMLFragment) -> [String: URL] {
        var out: [String: URL] = [:]
        for note in doc.all("//li[starts-with(@id, 'cite_note')]").prefix(3000) {
            guard let id = note.attr("id"), out[id] == nil else { continue }
            out[id] = note.all(".//a[contains(@class, 'external')]").lazy.compactMap { $0.attr("href").flatMap { URL(webLink: $0) } }.first
        }
        return out
    }

    /// The table's cells with row and column spans filled in.
    private static func grid(_ table: HTMLNode) -> [[Cell]] {
        var grid: [[Cell]] = [], spans: [Int: (cell: Cell, left: Int)] = [:]
        for row in table.all("./tr | ./thead/tr | ./tbody/tr").prefix(1500) {
            var line: [Cell] = []
            func takeSpans() {
                while let span = spans[line.count] {
                    spans[line.count] = span.left > 1 ? (span.cell, span.left - 1) : nil
                    line.append(span.cell)
                }
            }
            for node in row.all("./td | ./th") {
                takeSpans()
                func span(_ name: String) -> Int { min(max(node.attr(name).flatMap { Int($0) } ?? 1, 1), 100) }
                let cell = Cell(isHeader: node.name == "th", lines: lines(node), links: node.all(".//a[@title]").filter { !($0.attr("class") ?? "").contains("new") }.compactMap { a in a.attr("title").map { (a.text, $0) } },
                                notes: node.all(".//sup//a[starts-with(@href, '#cite_note')]").compactMap { $0.attr("href").map { String($0.dropFirst()) } },
                                rows: span("rowspan"), columns: span("colspan"))
                for _ in 0..<cell.columns where line.count < 100 {
                    if cell.rows > 1 { spans[line.count] = (cell, cell.rows - 1) }
                    line.append(cell)
                }
            }
            takeSpans()
            grid.append(line)
        }
        return grid
    }

    /// A cell's text, a line per `<br>`, without footnote marks.
    private static func lines(_ node: HTMLNode) -> [String] {
        var lines = [""]
        func walk(_ n: XMLNode) {
            if n.kind == .text { lines[lines.count - 1] += n.stringValue ?? ""; return }
            guard let e = n as? XMLElement else { return }
            let name = e.name ?? ""
            if ["sup", "style", "script"].contains(name) { return }
            if ["br", "li", "div", "p"].contains(name) { lines.append("") }
            for c in e.children ?? [] { walk(c) }
        }
        for c in node.element.children ?? [] { walk(c) }
        return lines.map(HTMLNode.clean).filter { !$0.isEmpty }
    }

    private static func read(_ grid: [[Cell]], page: String, isSingles: Bool, cited: [String: URL]) -> [ChartSingle] {
        // Older tables write their headings as plain cells.
        let headers = max(grid.prefix(4).prefix { !$0.isEmpty && $0.allSatisfy(\.isHeader) }.count, 1)
        guard headers < grid.count else { return [] }
        var us: Int?, uk: Int?, title: Int?, year: Int?, album: Int?
        for c in 0..<(grid.prefix(headers).map(\.count).max() ?? 0) {
            let column = grid.prefix(headers).compactMap { c < $0.count ? $0[c] : nil }
            switch column.last.flatMap(chart) {
            case "US": us = us ?? c; continue
            case "UK": uk = uk ?? c; continue
            default: break
            }
            let words = Set(TextNormalizer.normalize(column.first?.lines.first ?? "").split(separator: " ").map(String.init))
            if title == nil, !words.isDisjoint(with: ["title", "titles", "single", "singles", "song", "songs", "side", "sides"]), !words.contains("album") { title = c }
            else if year == nil, !words.isDisjoint(with: ["year", "date", "release", "released"]) { year = c }
            else if album == nil, !words.isDisjoint(with: ["album", "albums"]) { album = c }
        }
        guard let title, us != nil || uk != nil else { return [] }
        /// The chart's own site before others.
        func source(_ cells: [Cell], _ site: String) -> URL? {
            let links = cells.flatMap(\.notes).compactMap { cited[$0] ?? $0.removingPercentEncoding.flatMap { cited[$0] } }
            return links.first { ChartSource.siteName($0).hasPrefix(site) } ?? links.first
        }
        func headings(_ c: Int?) -> [Cell] { c.map { c in grid.prefix(headers).compactMap { c < $0.count ? $0[c] : nil } } ?? [] }
        let usSource = source(headings(us), "Billboard"), ukSource = source(headings(uk), "Official Charts")
        var out: [ChartSingle] = []
        for row in grid.dropFirst(headers) where title < row.count && !row.allSatisfy(\.isHeader) {
            func cell(_ c: Int?) -> Cell? { c.flatMap { $0 < row.count ? row[$0] : nil } }
            let when = cell(year).flatMap { Self.year($0.lines.joined(separator: " ")) }
            let names = titles(row[title], quotedOnly: !isSingles)
            guard !names.isEmpty else { continue }
            let isLive = isLive(row[title]) || cell(album).map(isLive) == true
            let places = [us, uk].map { c in cell(c)?.lines.map(place) ?? [] }
            for (i, name) in names.enumerated() {
                func at(_ p: [Int?]) -> Int? {
                    // As many places as titles are theirs in turn; one is the A-side's. "Mandy" / "Something's Comin' Up"
                    // may be a double A-side or just a flip side, and tables don't say which.
                    if p.count == names.count { return p[i] }
                    return p.count == 1 && i == 0 ? p[0] : nil
                }
                var single = ChartSingle(title: name, year: when, us: at(places[0]), uk: at(places[1]), page: page)
                guard single.us != nil || single.uk != nil else { continue }
                single.isLive = isLive
                // A place's own footnote says more than its column's.
                if single.us != nil { single.cited["US"] = cell(us).flatMap { source([$0], "Billboard") } ?? usSource }
                if single.uk != nil { single.cited["UK"] = cell(uk).flatMap { source([$0], "Official Charts") } ?? ukSource }
                let song = TextNormalizer.normalize(name)
                single.article = row[title].links.first { TextNormalizer.normalize($0.text) == song }?.title
                single.highlight = highlight(name, in: row[title], before: cell(title + 1))
                out.append(single)
            }
        }
        return out
    }

    /// The text directive that finds a title in its row: the title, followed by what comes next there, so the same title
    /// elsewhere in the article isn't taken for it.
    private static func highlight(_ name: String, in cell: Cell, before next: Cell?) -> String {
        let text = cell.lines.joined(separator: " ")
        guard let at = text.range(of: name) else { return "" }
        let quotes: Set<Character> = ["\"", "“", "”"]
        var start = at.lowerBound, end = at.upperBound
        if start > text.startIndex, quotes.contains(text[text.index(before: start)]) { start = text.index(before: start) }
        if end < text.endIndex, quotes.contains(text[end]) { end = text.index(after: end) }
        let rest = text[end...].split(separator: " ").prefix(3).joined(separator: " ")
        let after = rest.isEmpty ? next?.lines.first ?? "" : rest
        func encode(_ s: some StringProtocol) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "" }
        return encode(text[start..<end]) + (after.isEmpty ? "" : ",-" + encode(after))
    }

    /// Which chart a column is: "US" for the Hot 100 and "UK" for the singles chart, not "US R&B" or an albums chart.
    private static func chart(_ cell: Cell) -> String? {
        let links = cell.links.map(\.title).joined(separator: " ").lowercased()
        guard !links.contains("album"), !links.contains("billboard 200") else { return nil }
        switch TextNormalizer.normalize(cell.lines.joined(separator: " ").replacingOccurrences(of: #"\[[^\]]*\]"#, with: "", options: .regularExpression)) {
        case "us", "u s", "usa", "us hot 100", "us pop", "us hot", "us 100", "us billboard hot 100", "us billboard", "billboard hot 100", "us bb": return "US"
        case "uk", "u k", "gb", "uk singles", "uk singles chart": return "UK"
        default: return nil
        }
    }

    /// The titles in a cell: what's in quotes.
    private static func titles(_ cell: Cell, quotedOnly: Bool) -> [String] {
        let text = cell.lines.joined(separator: "\n").replacingOccurrences(of: #"\[[^\]]*\]"#, with: "", options: .regularExpression)
        let quoted = text.matches(of: #/["“”]([^"“”\n]{1,200})["“”]/#).map { HTMLNode.clean(String($0.1)) }.filter { !$0.isEmpty }
        guard !quoted.isEmpty else {
            let line = cell.lines.first ?? ""
            return quotedOnly || line.isEmpty || line.count > 100 ? [] : [line]
        }
        return Array(quoted.prefix(4))
    }

    /// "(live)" by a title, or an album called "Unplugged" or "Live at Massey Hall". A live B-side counts too: tables
    /// don't say which, and it only matters for albums older than the single.
    private static func isLive(_ cell: Cell) -> Bool {
        cell.lines.joined(separator: " ").contains(#/(?i)\([^)]*\blive\b[^)]*\)|\bunplugged\b|^live\b|\blive (?:at|in|from)\b|\bin concert\b/#)
    }

    private static func place(_ s: String) -> Int? {
        guard let m = s.wholeMatch(of: #/\D{0,2}(\d{1,3})\D{0,3}/#), let n = Int(m.1), (1...100).contains(n) else { return nil }
        return n
    }

    private static func year(_ s: String) -> Int? { s.firstMatch(of: #/\b(1[89]\d\d|20\d\d)\b/#).flatMap { Int($0.1) } }
}

/// Finds artists' singles on Wikipedia, one request at a time and a second apart (it refuses bursts). What's found for an
/// artist is kept until the app quits.
public actor ChartFinder {
    private let get: InfoFetcher.Get
    private let spacing: Duration
    /// How long to wait before asking again when Wikipedia says it's busy.
    private let busyWaits: [Duration]
    private var next = ContinuousClock.now
    private var known: [String: [ChartSingle]] = [:]
    private var pages: [String: [ChartSingle]] = [:]

    public init(get: InfoFetcher.Get? = nil, spacing: Duration = .seconds(1), busyWaits: [Duration] = [.seconds(3), .seconds(8)]) {
        self.busyWaits = busyWaits
        self.get = get ?? InfoFetcher.download
        self.spacing = spacing
    }

    /// The singles in the artist's discography. `article` is their Wikipedia page, when it's known.
    public func singles(artist: String, article: URL? = nil) async throws -> [ChartSingle] {
        let key = TextNormalizer.normalize(artist)
        guard !key.isEmpty else { return [] }
        if let found = known[key] { return found }
        var titles = ChartMatcher.pages(try await search("\(artist) discography"), artist: artist)
        // The article MusicBrainz links is the right one of several by that name.
        if let title = article.flatMap(ArtistInfoParser.wikipediaTitle) {
            titles.removeAll { $0 == title }
            titles.insert(title, at: titles.firstIndex { !ChartMatcher.isDiscography($0) } ?? titles.count)
        }
        var found: [ChartSingle] = []
        for title in titles.prefix(3) {
            found = try await singles(page: title)
            if found.count >= 3 || (!found.isEmpty && !ChartMatcher.isDiscography(title)) { break }
        }
        known[key] = found
        return found
    }

    private func singles(page: String) async throws -> [ChartSingle] {
        if let read = pages[page] { return read }
        let data = try await request([("action", "parse"), ("page", page), ("prop", "text"), ("redirects", "1")])
        let html = data.flatMap { try? JSONDecoder().decode(JSONValue.self, from: $0) }?["parse"]?["text"]?.string ?? ""
        let singles = html.isEmpty || html.utf8.count > 8_000_000 ? [] : try WikipediaChartParser.singles(html: html, page: page)
        pages[page] = singles
        return singles
    }

    private func search(_ words: String) async throws -> [String] {
        let data = try await request([("action", "query"), ("list", "search"), ("srsearch", words), ("srlimit", "15"), ("srprop", "")])
        let found = data.flatMap { try? JSONDecoder().decode(JSONValue.self, from: $0) }?["query"]?["search"]?.array ?? []
        return found.compactMap { $0["title"]?.string }
    }

    private func request(_ items: [(String, String)]) async throws -> Data? {
        let start = max(next, .now)
        next = start + spacing
        try await Task.sleep(until: start, clock: .continuous)
        var c = URLComponents(string: "https://en.wikipedia.org/w/api.php")!
        c.queryItems = (items + [("format", "json"), ("formatversion", "2")]).map { URLQueryItem(name: $0.0, value: $0.1) }
        // "+" stays a plus sign, not a space ("Mike + The Mechanics").
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        // Trouble comes as an answer like any other ("Search is currently too busy"), not to be taken for nothing found.
        for wait in busyWaits.map(Optional.some) + [nil] {
            guard let data = try await get(c.url!) else { return nil }
            guard let error = (try? JSONDecoder().decode(JSONValue.self, from: data))?["error"]?["code"]?.string else { return data }
            if ["missingtitle", "invalidtitle", "pagecannotexist"].contains(error) { return nil }
            guard let wait else { throw ChartLookupError.busy }
            try await Task.sleep(for: wait)
        }
        return nil
    }
}

public enum ChartLookupError: LocalizedError, Equatable {
    case busy

    public var errorDescription: String? { "Wikipedia is too busy right now. Try again in a few minutes." }
}

/// Looks up an album's songs.
public enum ChartLookup {
    /// A credit's singles, by `key`.
    public typealias Found = [String: [ChartSingle]]
    /// A compilation can have a different artist for every song.
    static let maxArtists = 60

    public static func key(_ credit: String) -> String { TextNormalizer.normalize(credit) }

    /// The artist credits of an album's songs, each once.
    public static func credits(rows: [AlbumTracklist.Row], filed: [CollectionSong], albumArtist: String) -> [String] {
        let rows = rows.isEmpty ? filed.map { AlbumTracklist.Row.missing($0.entry) } : rows
        let byRow = CollectionSong.lineUp(filed, with: rows).byRow
        var seen = Set<String>()
        return Array(rows.map { byRow[$0.id]?.artist ?? CollectionSong.artist(of: $0) ?? albumArtist }
            .filter { !ChartMatcher.artists($0).isEmpty && seen.insert(key($0)).inserted }.prefix(maxArtists))
    }

    /// `article` gives an artist's Wikipedia page when it's known.
    public static func find(_ credits: [String], finder: ChartFinder, article: @Sendable (String) async -> URL? = { _ in nil },
                            progress: @Sendable (_ done: Int) async -> Void = { _ in }) async throws -> Found {
        var found: Found = [:]
        for (i, credit) in credits.enumerated() {
            await progress(i)
            let names = ChartMatcher.artists(credit)
            var singles = try await finder.singles(artist: names[0], article: await article(names[0]))
            if singles.isEmpty {
                for name in names.dropFirst() { singles += try await finder.singles(artist: name, article: await article(name)) }
            }
            found[key(credit)] = singles
        }
        return found
    }
}

extension ChartUpdate {
    public init(rows: [AlbumTracklist.Row], filed: [CollectionSong], albumArtist: String, albumYear: Int? = nil, found: ChartLookup.Found) {
        self.init(rows: rows, filed: filed, albumArtist: albumArtist, albumYear: albumYear) { artist, title in
            ChartMatcher.singles(for: title, in: found[ChartLookup.key(artist)] ?? [])
        }
    }
}
#endif
