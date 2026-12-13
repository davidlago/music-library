import Foundation
import Testing
@testable import MusicLibraryCore

/// A clock that only moves when the limiter sleeps, so waits are measured without waiting.
final class LimiterClock: @unchecked Sendable {
    private let lock = NSLock()
    private var t = Date(timeIntervalSince1970: 1_000_000)
    private var slept: [TimeInterval] = []

    var now: Date { lock.lock(); defer { lock.unlock() }; return t }
    var sleeps: [TimeInterval] { lock.lock(); defer { lock.unlock() }; return slept }
    var total: TimeInterval { sleeps.reduce(0, +) }

    func advance(_ seconds: TimeInterval) {
        lock.lock(); t = t.addingTimeInterval(seconds); lock.unlock()
    }

    func limiter(window: Int = 50, period: TimeInterval = 60, reserve: Int = 2) -> DiscogsRateLimiter {
        DiscogsRateLimiter(window: window, period: period, reserve: reserve, now: { [self] in now }, sleep: { [self] seconds in
            try Task.checkCancellation()
            lock.withLock { slept.append(seconds); t = t.addingTimeInterval(seconds) }
        })
    }
}

/// What a waiting callback was told, in order.
final class WaitLog: @unchecked Sendable {
    private let lock = NSLock()
    private var log: [Date?] = []
    var entries: [Date?] { lock.lock(); defer { lock.unlock() }; return log }
    var callback: @Sendable (Date?) -> Void { { [self] until in lock.lock(); log.append(until); lock.unlock() } }
}

@Suite struct DiscogsRateLimitTests {
    @Test func turnsStayInTheWindowAndSayWhenTheyWait() async throws {
        let clock = LimiterClock()
        let limiter = clock.limiter(window: 3, period: 60)
        let start = clock.now
        let waits = WaitLog()
        for _ in 0..<3 { try await limiter.acquire(waiting: waits.callback) }
        #expect(clock.sleeps.isEmpty && waits.entries.isEmpty)
        clock.advance(10)
        try await limiter.acquire(waiting: waits.callback)
        #expect(clock.now == start.addingTimeInterval(60), "the fourth waits for the first to leave the window")
        #expect(waits.entries == [start.addingTimeInterval(60), nil])
    }

    @Test func discogsRunningLowHoldsTheNextTurn() async throws {
        let clock = LimiterClock()
        let limiter = clock.limiter(period: 60, reserve: 2)
        try await limiter.acquire()
        await limiter.record(remaining: 30)
        try await limiter.acquire()
        #expect(clock.sleeps.isEmpty)
        await limiter.record(remaining: 1)
        try await limiter.acquire()
        #expect(clock.total == 10)
    }

    @Test func aRefusalHoldsEveryoneForRetryAfterOrAWholePeriod() async throws {
        let clock = LimiterClock()
        let limiter = clock.limiter(period: 60)
        await limiter.refused(retryAfter: 7)
        try await limiter.acquire()
        #expect(clock.total == 7)
        await limiter.refused(retryAfter: nil)
        try await limiter.acquire()
        #expect(clock.total == 67)
        // A shorter hold never cuts a longer one short.
        await limiter.refused(retryAfter: 30)
        await limiter.refused(retryAfter: 2)
        try await limiter.acquire()
        #expect(clock.total == 97)
    }

    @Test func aStoppedWaitThrows() async throws {
        let clock = LimiterClock()
        let limiter = clock.limiter(window: 1)
        try await limiter.acquire()
        let task = Task { try await limiter.acquire() }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func headersAreReadWhateverTheirCase() {
        #expect(DiscogsRateLimiter.remaining(in: ["x-discogs-ratelimit-remaining": " 12"]) == 12)
        #expect(DiscogsRateLimiter.remaining(in: ["X-Discogs-Ratelimit-Remaining": "many"]) == nil)
        #expect(DiscogsRateLimiter.retryAfter(in: ["retry-after": "5"]) == 5)
        #expect(DiscogsRateLimiter.retryAfter(in: ["Retry-After": "-1"]) == nil)
        #expect(DiscogsRateLimiter.retryAfter(in: [:]) == nil)
    }

    @Test func clientSendsARefusedRequestAgainAfterTheWait() async throws {
        let clock = LimiterClock()
        let answers = Answers([(429, ["Retry-After": "5"]), (200, [:])])
        let client = DiscogsCollectionClient(token: String(repeating: "a", count: 40), exchange: answers.exchange,
                                             limiter: clock.limiter(), retries: 2)
        _ = try await client.send("GET", path: "/oauth/identity")
        #expect(answers.count == 2 && clock.total == 5)
    }

    @Test func clientGivesUpAfterItsRetries() async throws {
        let clock = LimiterClock()
        let answers = Answers([(429, [:])])
        let client = DiscogsCollectionClient(token: String(repeating: "a", count: 40), exchange: answers.exchange,
                                             limiter: clock.limiter(), retries: 2)
        await #expect(throws: DiscogsError.busy) { _ = try await client.send("GET", path: "/oauth/identity") }
        #expect(answers.count == 3)
        // Without retries (the Shop), the first refusal is the answer.
        let shop = DiscogsCollectionClient(token: String(repeating: "a", count: 40), exchange: Answers([(429, [:])]).exchange,
                                           limiter: clock.limiter())
        await #expect(throws: DiscogsError.busy) { _ = try await shop.send("GET", path: "/oauth/identity") }
    }

    /// The reported bug: a sync of more changes than fit in a minute paused with nothing said, then failed what was
    /// left when Discogs answered 429. Now it waits for its turns and sends the refused add again.
    @Test func aLongSyncWaitsItsTurnsAndRetriesInsteadOfFailing() async throws {
        let lib = try TestSupport.makeLibrary()
        let items = (0..<60).map { n in
            CollectionItem(id: "item-\(n)", medium: .cd, album: "Album \(n)", artist: "Artist", now: Date(timeIntervalSince1970: 0))
        }
        try lib.db.saveCollectionItems(items)
        let releases = Dictionary(uniqueKeysWithValues: items.enumerated().map { ($1.id, 1000 + $0) })
        let plan = DiscogsSyncPlan.make(items: items, releases: releases, links: [:], remote: [])
        #expect(plan.additions.count == 60)
        let stub = DiscogsAccountStub()
        let refusing = RefuseOnce(at: 20, transport: stub.transport)
        let clock = LimiterClock()
        let waits = WaitLog()
        let client = DiscogsCollectionClient(token: String(repeating: "a", count: 40), exchange: refusing.exchange,
                                             limiter: clock.limiter(), retries: 3, waiting: waits.callback)
        let outcome = try await DiscogsSync.run(plan, additions: plan.additions, removals: [], client: client,
                                                username: "example_user", folderID: 1, database: lib.db)
        #expect(outcome.failures.isEmpty)
        #expect(outcome.added == 60)
        #expect(stub.calls.count == 60, "the refused add was sent again, once")
        #expect(clock.sleeps.contains(9), "the 429's Retry-After was waited out")
        #expect(clock.total >= 60, "the 51st request waited for the window")
        #expect(waits.entries.count >= 4 && waits.entries.last == .some(nil))
    }
}

/// Answers in order; the last one repeats.
final class Answers: @unchecked Sendable {
    private let lock = NSLock()
    private let list: [(Int, [String: String])]
    private var n = 0
    init(_ list: [(Int, [String: String])]) { self.list = list }
    var count: Int { lock.lock(); defer { lock.unlock() }; return n }
    var exchange: DiscogsCollectionClient.Exchange {
        { [self] _ in
            let (code, headers) = lock.withLock {
                defer { n += 1 }
                return list[min(n, list.count - 1)]
            }
            return (Data(#"{"id": 1, "username": "example_user", "resource_url": "https://api.discogs.com/users/example_user"}"#.utf8), code, headers)
        }
    }
}

/// Passes requests to `transport`, but answers the `at`th one with 429 (Retry-After 9) without passing it on.
final class RefuseOnce: @unchecked Sendable {
    private let lock = NSLock()
    private let at: Int
    private let transport: DiscogsCollectionClient.Transport
    private var n = 0
    init(at: Int, transport: @escaping DiscogsCollectionClient.Transport) { self.at = at; self.transport = transport }
    var exchange: DiscogsCollectionClient.Exchange {
        { [self] request in
            let refuse = lock.withLock { n += 1; return n == at }
            if refuse { return (Data(), 429, ["Retry-After": "9"]) }
            let (data, code) = try await transport(request)
            return (data, code, ["X-Discogs-Ratelimit-Remaining": "40"])
        }
    }
}
