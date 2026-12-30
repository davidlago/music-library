import Foundation
import Testing
@testable import MusicLibraryCore

@Suite struct MissingCoverTests {
    static let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3])
    static let songs = ["Mas Que Nada", "Aquarela do Brasil", "Tristeza", "Chove Chuva", "Upa Neguinho", "Zazueira", "País Tropical", "Berimbau"]

    static func item(_ album: String, _ artist: String, medium: CollectionMedium = .vinyl, _ change: (inout CollectionItem) -> Void = { _ in }) -> CollectionItem {
        var item = CollectionItem(medium: medium, album: album, artist: artist)
        change(&item)
        return item
    }

    static func releaseJSON(_ id: Int, _ title: String, _ artist: String, _ songs: [String], picture: Bool = true) -> Data {
        try! JSONSerialization.data(withJSONObject: [
            "id": id, "title": title, "artists": [["name": artist]], "formats": [["name": "Vinyl", "qty": "1"]],
            "tracklist": songs.enumerated().map { ["position": "A\($0.offset + 1)", "type_": "track", "title": $0.element, "duration": ""] },
            "images": picture ? [["type": "primary", "uri": "https://i.discogs.com/large/\(id).jpeg"]] : [],
        ] as [String: Any])
    }

    /// A made-up Discogs: what each search text finds, and the releases.
    final class Fake: @unchecked Sendable {
        var releases: [Int: DiscogsRelease] = [:]
        var results: [String: [CollectionEdition]] = [:]
        var failures: [DiscogsError] = []
        private let lock = NSLock()
        private var log: [String] = []
        var asked: [String] { lock.withLock { log } }

        func add(_ id: Int, _ title: String, _ artist: String, _ songs: [String], for text: String, picture: Bool = true) throws {
            releases[id] = try DiscogsParser.parseRelease(MissingCoverTests.releaseJSON(id, title, artist, songs, picture: picture))
            var e = CollectionEdition(id: "discogs-\(id)", title: title, artist: artist, medium: .vinyl)
            e.discogsReleaseID = id
            e.thumbnail = URL(string: picture ? "https://i.discogs.com/small/\(id).jpeg" : "https://st.discogs.com/images/spacer.gif")
            results[text, default: []].append(e)
        }

        var finder: DiscogsCoverFinder {
            .init(sources: .init(search: { q in
                try self.lock.withLock {
                    self.log.append("search \(q.text)")
                    if !self.failures.isEmpty { throw self.failures.removeFirst() }
                }
                return self.results[q.text] ?? []
            }, release: { id in
                self.lock.withLock { self.log.append("release \(id)") }
                guard let r = self.releases[id] else { throw DiscogsError.http(404) }
                return r
            }, image: { url in
                self.lock.withLock { self.log.append("image \(url.lastPathComponent)") }
                return MissingCoverTests.jpeg
            }), retries: [0, 0])
        }
    }

    @Test func aCompilationIsFoundByItsSongs() async throws {
        let fake = Fake()
        // Same title, other songs: not this one, though it comes first.
        try fake.add(1, "Brazil Today!", "Various", ["Garota", "Samba 1", "Samba 2", "Samba 3", "Samba 4", "Samba 5"], for: "brazil today")
        try fake.add(2, "Brazil Today", "Various", Self.songs, for: "brazil today")
        let found = try await fake.finder.cover(for: Self.item("Brazil Today!", "Various Artists"), songs: Self.songs)
        #expect(found?.release.id == 2)
        #expect(found?.jpeg == Self.jpeg)
        #expect(fake.asked == ["search brazil today", "release 1", "release 2", "image 2.jpeg"])
    }

    @Test func anotherAlbumOfTheSameNameIsNotTaken() async throws {
        let fake = Fake()
        try fake.add(1, "Greatest Hits", "Percy Faith", ["Other 1", "Other 2", "Other 3", "Other 4", "Other 5", "Other 6"], for: "percy faith greatest hits")
        #expect(try await fake.finder.cover(for: Self.item("Greatest Hits", "Percy Faith"), songs: Self.songs) == nil)
        // The right songs by someone else under another title are another album too.
        try fake.add(2, "Rio Nights", "Somebody Else", Self.songs, for: "percy faith greatest hits")
        #expect(try await fake.finder.cover(for: Self.item("Greatest Hits", "Percy Faith"), songs: Self.songs) == nil)
    }

    @Test func fitting() throws {
        func fits(_ title: String, _ artist: String, _ theirs: [String], _ item: CollectionItem, _ mine: [String]) throws -> Bool {
            DiscogsCoverFinder.fits(try DiscogsParser.parseRelease(Self.releaseJSON(1, title, artist, theirs)), item, songs: mine)
        }
        let s = Self.songs
        // A few songs fewer or more, slips in them, an artist's longer name.
        #expect(try fits("My Love", "Percy Faith & His Orchestra", Array(s.prefix(6)) + ["Bonus"], Self.item("My Love", "Percy Faith"), s))
        #expect(try fits("My Love", "Percy Faith", ["Mas Que Nadda", "Aquarela do Brazil", "Tristeza", "Chove Chuva"], Self.item("My Love", "Percy Faith"), Array(s.prefix(4))))
        // One disc of a set.
        #expect(try fits("My Love", "Percy Faith", s + (1...20).map { "Song \($0)" }, Self.item("My Love (Disc 1)", "Percy Faith"), s))
        // Its common name, not its title.
        #expect(try fits("The Beatles", "The Beatles", s, Self.item("White Album", "The Beatles"), s))
        #expect(try !fits("Rarities", "The Beatles", Array(s.prefix(3)) + ["A", "B", "C", "D", "E"], Self.item("White Album", "The Beatles"), s))
        // Different volumes, with none of the songs.
        #expect(try !fits("Hits Vol. 1", "Percy Faith", ["A", "B", "C", "D"], Self.item("Hits Vol. 2", "Percy Faith"), s))
        // Without songs to compare, only a telling title by the artist will do.
        #expect(try fits("Tangos Espectaculares", "Werner Müller", [], Self.item("Tangos espectaculares", "Werner Müller"), []))
        #expect(try !fits("Hits", "Werner Müller", [], Self.item("Hits", "Werner Müller"), []))
        #expect(try !fits("Love Songs Forever", "Various", [], Self.item("Love Songs Forever", "Various Artists"), []))
    }

    @Test func releasesWithoutAPictureArePassedOver() async throws {
        let fake = Fake()
        try fake.add(1, "Brazil Today!", "Various", Self.songs, for: "brazil today", picture: false)
        #expect(try await fake.finder.cover(for: Self.item("Brazil Today!", "Various Artists"), songs: Self.songs) == nil)
        #expect(!fake.asked.contains { $0.hasPrefix("release") || $0.hasPrefix("image") })
    }

    @Test func theCopysOwnReleaseComesFirst() async throws {
        let fake = Fake()
        try fake.add(7, "Whatever", "Anyone", [], for: "x")
        let found = try await fake.finder.cover(for: Self.item("Brazil Today!", "Various Artists") { $0.discogsReleaseID = 7 }, songs: Self.songs)
        #expect(found?.release.id == 7)
        #expect(fake.asked == ["release 7", "image 7.jpeg"])
    }

    @Test func theReleaseItWasPricedFromSavesTheSearchWhenItFits() async throws {
        let fake = Fake(), item = Self.item("Brazil Today!", "Various Artists")
        try fake.add(5, "Brazil Today", "Various", Self.songs, for: "other")
        try fake.add(6, "Brazil Today!", "Various", ["A", "B", "C", "D", "E"], for: "other")
        #expect(try await fake.finder.cover(for: item, songs: Self.songs, pricedFrom: 5)?.release.id == 5)
        #expect(fake.asked == ["release 5", "image 5.jpeg"])
        #expect(try await fake.finder.cover(for: item, songs: Self.songs, pricedFrom: 6) == nil)
    }

    @Test func aBusyDiscogsIsAskedAgainAndAMissingAccountStops() async throws {
        let fake = Fake()
        try fake.add(2, "Brazil Today", "Various", Self.songs, for: "brazil today")
        fake.failures = [.busy, .http(502)]
        #expect(try await fake.finder.cover(for: Self.item("Brazil Today!", "Various Artists"), songs: Self.songs)?.release.id == 2)
        // Never "no cover there" when it couldn't be asked.
        fake.failures = [.busy, .busy, .busy]
        await #expect(throws: DiscogsError.busy) { _ = try await fake.finder.cover(for: Self.item("Brazil Today!", "Various Artists"), songs: Self.songs) }
        fake.failures = [.accountNeeded]
        await #expect(throws: DiscogsError.accountNeeded) { _ = try await fake.finder.cover(for: Self.item("Brazil Today!", "Various Artists"), songs: Self.songs) }
    }

    @Test func requestsPerCopyAreCapped() async throws {
        let fake = Fake()
        for id in 1...20 { try fake.add(id, "Brazil Today", "Various", ["A", "B", "C", "D", "E"], for: "brazil today") }
        #expect(try await fake.finder.cover(for: Self.item("Brazil Today!", "Various Artists"), songs: Self.songs) == nil)
        #expect(fake.asked.count { $0.hasPrefix("release") } == DiscogsCoverFinder.maxReleases)
    }

    @Test func searchTexts() {
        #expect(DiscogsCoverFinder.searchTexts(album: "Brazil Today!", artist: "Various Artists") == ["brazil today"])
        #expect(DiscogsCoverFinder.searchTexts(album: "My Love (Remastered)", artist: "Percy Faith") == ["percy faith my love", "my love"])
        #expect(DiscogsCoverFinder.searchTexts(album: "", artist: "Percy Faith") == ["percy faith"])
        #expect(DiscogsCoverFinder.searchTexts(album: "", artist: "") == [])
    }

    @Test func onlyMissingCoversAreFilledAndNothingElseChanges() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("missing-covers-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let db = try Database(path: root.appendingPathComponent("library.sqlite").path)
        let own = try CollectionCovers.write(Self.jpeg, itemID: "kept", root: root)
        let bare = Self.item("Brazil Today!", "Various Artists") { $0.stickerNumber = 1292; $0.year = 1985; $0.notes = "Filed" }
        let kept = Self.item("My Love", "Percy Faith") { $0.coverFile = own }
        try db.saveCollectionItems([bare, kept])
        let before = Dictionary(uniqueKeysWithValues: try db.collectionItems().items.map { ($0.id, $0) })

        let saved = try db.fillCovers([bare.id: Self.jpeg, kept.id: Self.jpeg, "gone": Self.jpeg], root: root)
        #expect(saved.map(\.id) == [bare.id])
        let after = Dictionary(uniqueKeysWithValues: try db.collectionItems().items.map { ($0.id, $0) })
        #expect(after[kept.id] == before[kept.id])
        var filled = try #require(after[bare.id])
        let file = try #require(filled.coverFile.flatMap { CollectionCovers.url($0, root: root) })
        #expect(try Data(contentsOf: file) == Self.jpeg)
        filled.coverFile = nil
        #expect(filled == before[bare.id])
        // Not an image: not saved.
        #expect(try db.fillCovers([bare.id: Data("<html>".utf8)], root: root).isEmpty)
    }

    @Test func theLogSurvivesARestartAndNonsense() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("covers-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        var log = MissingCoverLog()
        log.checked["a"] = Date(timeIntervalSince1970: 1_000_000)
        log.isRunning = true
        log.library = "/x"
        log.save(to: url)
        #expect(MissingCoverLog.load(from: url) == log)
        try Data("nonsense".utf8).write(to: url)
        #expect(MissingCoverLog.load(from: url) == MissingCoverLog())
    }
}
