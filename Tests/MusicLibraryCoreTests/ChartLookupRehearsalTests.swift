import Foundation
import Testing
@testable import MusicLibraryCore

/// Looks real songs up on Wikipedia, live, and compares what it finds with the chart positions filed for them by hand.
/// Opt-in: set `MUSICLIB_CHART_REHEARSAL` to a COPY of a `library.sqlite` (read, never written; a path under `~/Music` is
/// refused). `MUSICLIB_CHART_REHEARSAL_COUNT` albums (20) are taken at random; `_SEED` picks others. With `_CACHE` set to a
/// folder, pages are kept there, so a second run asks for nothing.
///
///     MUSICLIB_CHART_REHEARSAL=/tmp/copy/library.sqlite swift test --filter ChartLookupRehearsalTests
@Suite(.enabled(if: ProcessInfo.processInfo.environment["MUSICLIB_CHART_REHEARSAL"] != nil))
struct ChartLookupRehearsalTests {
    struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 { state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return state ^ (state >> 31) }
    }

    @Test(.timeLimit(.minutes(30)))
    func compareWithWhatsFiled() async throws {
        let env = ProcessInfo.processInfo.environment
        let path = try #require(env["MUSICLIB_CHART_REHEARSAL"])
        let resolved = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).resolvingSymlinksInPath().path
        try #require(!resolved.hasPrefix(FileManager.default.homeDirectoryForCurrentUser.path + "/Music/"), "Refusing a library under ~/Music: pass a copy")
        let db = try Database(snapshotAt: resolved)
        let filed = try db.collectionSongs(), infos = try db.albumInfos(), artists = try db.artistInfos()
        let articles = Dictionary(artists.compactMap { key, info in info.info.links.first { $0.kind == .wikipedia }.map { (TextNormalizer.normalize(key), $0.url) } },
                                  uniquingKeysWith: { a, _ in a })
        var random = Seeded(state: env["MUSICLIB_CHART_REHEARSAL_SEED"].flatMap(UInt64.init) ?? 7)
        let items = try db.collectionItems().items.filter { item in (filed[item.id] ?? []).contains { !$0.positions.isEmpty } }
            .sorted { $0.id < $1.id }.shuffled(using: &random).prefix(env["MUSICLIB_CHART_REHEARSAL_COUNT"].flatMap { Int($0) } ?? 20)
        let cache = env["MUSICLIB_CHART_REHEARSAL_CACHE"].map { URL(fileURLWithPath: $0) }
        let finder = ChartFinder(get: { url in
            let file = cache?.appendingPathComponent(CollectionItem.fnv1a64Hex(url.absoluteString))
            if let file, let data = try? Data(contentsOf: file) { return data }
            let data = try await InfoFetcher.download(url)
            if let file, let data, !data.starts(with: Data(#"{"error""#.utf8)) { try data.write(to: file) }
            return data
        }, spacing: .seconds(1))
        var charted = 0, found = 0, same = 0, additions = 0, conflicts = 0
        for item in items {
            let songs = filed[item.id] ?? []
            let rows = AlbumTracklist.merge(library: [], tracklist: infos[item.albumKey]?.tracklist ?? [])
            let credits = ChartLookup.credits(rows: rows, filed: songs, albumArtist: item.artist)
            let singles = try await ChartLookup.find(credits, finder: finder, article: { articles[TextNormalizer.normalize($0)] })
            let year = [item.year, infos[item.albumKey]?.firstReleaseYear].compactMap { $0 }.min()
            let blank = songs.map { s in var s = s; s.chart = nil; return s }
            let fresh = ChartUpdate(rows: rows, filed: blank, albumArtist: item.artist, albumYear: year, found: singles)
            let update = ChartUpdate(rows: rows, filed: songs, albumArtist: item.artist, albumYear: year, found: singles)
            let mine = songs.filter { !$0.positions.isEmpty }
            let looked = mine.filter { s in fresh.songs.contains { $0.title == s.title && $0.disc == s.disc && $0.number == s.number && $0.chart != nil } }
            charted += mine.count; found += looked.count; additions += update.added; conflicts += update.conflicts.count
            same += looked.count - update.conflicts.count
            print("chart: \(item.artist) | \(item.album) | filed \(mine.count), found \(looked.count), adds \(update.added), differs \(update.conflicts.count)")
            for s in mine where !looked.contains(s) { print("chart:    not found: \(s.artist ?? "") | \(s.title) | \(s.chart ?? "")") }
            for c in update.conflicts { print("chart:    \(c.title): filed \(c.mine), found \(c.found) [\(c.sources.map { "\($0.name) \($0.url)" }.joined(separator: " | "))]") }
            for s in update.songs where !songs.contains(s) { print("chart:    + \(s.title): \(songs.first { $0.title == s.title }?.chart ?? "-") -> \(s.chart ?? "")") }
        }
        print("chart: TOTAL filed \(charted), found \(found), agree \(same), differ \(conflicts), songs added to \(additions)")
    }
}
