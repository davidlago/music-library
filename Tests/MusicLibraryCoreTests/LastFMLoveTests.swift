import Foundation
import Testing
@testable import MusicLibraryCore

@Suite struct LastFMLoveTests {
    let t0 = Date(timeIntervalSince1970: 2_000_000_000)

    func tempQueue() throws -> (LoveQueue, URL) {
        let url = try TestSupport.tempDir().appendingPathComponent("lastfm/loves.json")
        return (LoveQueue(url: url), url)
    }

    @Test func loveAndUnloveRequests() async throws {
        let stub = StubTransport([("{}", 200), ("{}", 200)])
        let client = LastFMClient(apiKey: "key", secret: "sec", transport: stub.transport)
        try await client.send(LoveChange(artist: "Björk", track: "Jóga", loved: true, at: t0), sessionKey: "sk")
        try await client.send(LoveChange(artist: "Björk", track: "Jóga", loved: false, at: t0), sessionKey: "sk")
        #expect(stub.requests.allSatisfy { $0.httpMethod == "POST" })
        let love = stub.params(0), unlove = stub.params(1)
        #expect(love["method"] == "track.love" && unlove["method"] == "track.unlove")
        #expect(love["artist"] == "Björk" && love["track"] == "Jóga" && love["sk"] == "sk" && love["api_key"] == "key")
        #expect(love["timestamp"] == nil)
        var unsigned = love
        unsigned["api_sig"] = nil
        #expect(love["api_sig"] == LastFMClient.signature(unsigned, secret: "sec"))
    }

    @Test func changesSkipSongsStillLikedElsewhere() {
        let airbag = SearchFixtures.library[0]
        var otherCopy = airbag
        otherCopy.id = 9_999
        otherCopy.metadata.artist = " radiohead "
        otherCopy.metadata.title = "AIRBAG"
        #expect(LoveChange.key(airbag) == LoveChange.key(otherCopy))

        // Liking both copies sends one love.
        let liked = LoveChange.changes(for: [airbag, otherCopy], loved: true, at: t0)
        #expect(liked == [LoveChange(track: airbag, loved: true, at: t0)])
        // Unliking one copy while the other is still liked keeps the song loved.
        #expect(LoveChange.changes(for: [airbag], loved: false, at: t0, stillLiked: [otherCopy]).isEmpty)
        // Unliking the last copy unloves it.
        let unliked = LoveChange.changes(for: [airbag], loved: false, at: t0, stillLiked: [SearchFixtures.library[1]])
        #expect(unliked.map(\.loved) == [false])
        // A song with no artist can't be loved.
        var untitled = airbag
        untitled.metadata.artist = "  "
        #expect(LoveChange.changes(for: [untitled], loved: true, at: t0).isEmpty)
    }

    @Test func queueKeepsTheLatestChangePerSong() throws {
        let (q, url) = try tempQueue()
        let like = LoveChange(artist: "A", track: "T", loved: true, at: t0)
        let other = LoveChange(artist: "B", track: "U", loved: true, at: t0.addingTimeInterval(1))
        let unlike = LoveChange(artist: "a", track: "t ", loved: false, at: t0.addingTimeInterval(2))
        q.set([like, other])
        q.set([unlike])
        #expect(q.pending == [other, unlike])

        // Persisted, and a sent change only goes once it's still the latest.
        let reloaded = LoveQueue(url: url)
        #expect(reloaded.pending == [other, unlike])
        reloaded.remove(like)
        #expect(reloaded.count == 2)
        reloaded.remove(unlike)
        #expect(LoveQueue(url: url).pending == [other])
    }

    @Test func queueReadsAnUntrustedFile() throws {
        let url = try TestSupport.tempDir().appendingPathComponent("loves.json")
        let a = LoveChange(artist: "A", track: "T", loved: true, at: t0)
        let b = LoveChange(artist: "A", track: "T", loved: false, at: t0.addingTimeInterval(1))
        let blank = LoveChange(artist: "", track: "T", loved: true, at: t0)
        try JSONEncoder().encode([a, blank, b]).write(to: url)
        #expect(LoveQueue(url: url).pending == [b])
        try Data("not json".utf8).write(to: url)
        #expect(LoveQueue(url: url).count == 0)
    }

    @Test func senderSendsEverythingInOrderWithPauses() async throws {
        let (q, _) = try tempQueue()
        let first = LoveChange(artist: "A", track: "1", loved: true, at: t0)
        let second = LoveChange(artist: "A", track: "2", loved: false, at: t0.addingTimeInterval(1))
        q.set([first, second])
        let stub = StubTransport([("{}", 200), ("{}", 200)])
        let client = LastFMClient(apiKey: "k", secret: "s", transport: stub.transport)
        let pauses = PauseTally()
        let outcome = await LoveSender.run(q, client: client, sessionKey: "sk", pause: { pauses.add() })
        #expect(outcome == .done(sent: 2, refused: nil))
        #expect(q.count == 0)
        #expect(pauses.value == 1)
        #expect(stub.params(0)["track"] == "1" && stub.params(0)["method"] == "track.love")
        #expect(stub.params(1)["track"] == "2" && stub.params(1)["method"] == "track.unlove")
    }

    @Test func senderStopsOnTemporaryAndAccountErrorsAndDropsRefusedOnes() async throws {
        let (q, _) = try tempQueue()
        let a = LoveChange(artist: "A", track: "1", loved: true, at: t0)
        let b = LoveChange(artist: "A", track: "2", loved: true, at: t0.addingTimeInterval(1))
        let c = LoveChange(artist: "A", track: "3", loved: true, at: t0.addingTimeInterval(2))
        q.set([a, b, c])
        func run(_ responses: [(String, Int)]) async -> LoveSender.Outcome {
            let client = LastFMClient(apiKey: "k", secret: "s", transport: StubTransport(responses).transport)
            return await LoveSender.run(q, client: client, sessionKey: "sk", pause: {})
        }

        // Offline: nothing is lost.
        let offline = await run([("<html>bad gateway</html>", 502)])
        #expect(offline == .retryLater(.http(502), sent: 0))
        #expect(q.pending == [a, b, c])

        // Sent one, then the session was revoked: the rest wait for a reconnect.
        let revoked = await run([("{}", 200), (#"{"error":9,"message":"Invalid session key"}"#, 403)])
        #expect(revoked == .account(.api(code: 9, message: "Invalid session key"), sent: 1))
        #expect(q.pending == [b, c])

        // A change Last.fm will never take is dropped, and the rest still go.
        let refused = await run([(#"{"error":6,"message":"Track not found"}"#, 200), ("{}", 200)])
        #expect(refused == .done(sent: 1, refused: .api(code: 6, message: "Track not found")))
        #expect(q.count == 0)
    }

    @Test func aChangeMadeWhileSendingIsSentAfterwards() async throws {
        let (q, _) = try tempQueue()
        let like = LoveChange(artist: "A", track: "T", loved: true, at: t0)
        let unlike = LoveChange(artist: "A", track: "T", loved: false, at: t0.addingTimeInterval(1))
        q.set([like])
        let stub = StubTransport([("{}", 200), ("{}", 200)])
        let client = LastFMClient(apiKey: "k", secret: "s", transport: stub.transport)
        // The user unlikes the song while its love is on the way.
        let outcome = await LoveSender.run(q, client: client, sessionKey: "sk", pause: {}, onSent: { sent in
            if sent == like { q.set([unlike]) }
        })
        #expect(outcome == .done(sent: 2, refused: nil))
        #expect([stub.params(0)["method"], stub.params(1)["method"]] == ["track.love", "track.unlove"])
        #expect(q.count == 0)
    }

    @Test func cancellingStopsBetweenRequests() async throws {
        let (q, _) = try tempQueue()
        q.set([LoveChange(artist: "A", track: "1", loved: true, at: t0), LoveChange(artist: "A", track: "2", loved: true, at: t0)])
        let client = LastFMClient(apiKey: "k", secret: "s", transport: StubTransport([]).transport)
        let outcome = await LoveSender.run(q, client: client, sessionKey: "sk", pause: { throw CancellationError() })
        #expect(outcome == .cancelled(sent: 1))
        #expect(q.count == 1)
    }
}

/// A thread-safe tally for closures the sender calls.
private final class PauseTally: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    var value: Int { lock.withLock { n } }
    func add() { lock.withLock { n += 1 } }
}
