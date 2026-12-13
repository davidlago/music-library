import Foundation

/// One pace for every request the app makes to Discogs' API. Discogs counts requests per IP address (60 a minute
/// with a token, as a moving window), so Sync to Discogs, the Shop's price guide and edition searches share
/// `shared`: a client with its own count could send more than Discogs allows while each stays under its cap.
///
/// A turn is given when fewer than `window` requests were made in the last `period`, Discogs' last answer left more
/// than `reserve` requests (`X-Discogs-Ratelimit-Remaining`; anything else on the network, the phone included, uses
/// them too), and no 429 is being waited out (`Retry-After`, else a whole `period`, when the window has emptied).
public actor DiscogsRateLimiter {
    public static let shared = DiscogsRateLimiter()

    /// Discogs' headers.
    public static let remainingHeader = "X-Discogs-Ratelimit-Remaining"
    public static let retryAfterHeader = "Retry-After"

    public let window: Int
    public let period: TimeInterval
    public let reserve: Int
    private let now: @Sendable () -> Date
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    private var recent: [Date] = []
    private var heldUntil: Date?

    /// `sleep` throws when the task is cancelled (the default, `Task.sleep`, does), so a wait can be stopped.
    public init(window: Int = 50, period: TimeInterval = 60, reserve: Int = 2,
                now: @escaping @Sendable () -> Date = Date.init,
                sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }) {
        self.window = max(1, window)
        self.period = max(0.01, period)
        self.reserve = max(0, reserve)
        self.now = now
        self.sleep = sleep
    }

    /// Waits for a turn and takes it. `waiting` is told when a wait of a second or more starts (with when it should
    /// end) and, once the turn comes, that it's over (nil). Throws `CancellationError` when the task is cancelled.
    public func acquire(waiting: (@Sendable (Date?) -> Void)? = nil) async throws {
        var announced: Date?
        defer { if announced != nil { waiting?(nil) } }
        while true {
            try Task.checkCancellation()
            let t = now()
            recent.removeAll { t.timeIntervalSince($0) >= period }
            var until = heldUntil.flatMap { $0 > t ? $0 : nil }
            if recent.count >= window, let oldest = recent.first {
                let free = oldest.addingTimeInterval(period)
                until = max(until ?? free, free)
            }
            guard let until else { break }
            let wait = until.timeIntervalSince(t)
            if wait >= 1, announced != until {
                announced = until
                waiting?(until)
            }
            try await sleep(max(wait, 0.05))
        }
        recent.append(now())
    }

    /// What Discogs' answer said is left. Running low holds the next turn for a sixth of the period: the answer to
    /// that one says again how many are left.
    public func record(remaining: Int?) {
        guard let remaining, remaining <= reserve else { return }
        hold(for: period / 6)
    }

    /// Discogs answered 429: nothing more until `retryAfter` seconds have passed (capped at five minutes), or a whole
    /// period without it.
    public func refused(retryAfter: TimeInterval?) {
        hold(for: retryAfter.map { min(max($0, 1), 300) } ?? period)
    }

    private func hold(for seconds: TimeInterval) {
        let until = now().addingTimeInterval(seconds)
        if heldUntil.map({ $0 < until }) ?? true { heldUntil = until }
    }

    /// A header's value, whatever its case.
    public static func header(_ name: String, in headers: [String: String]) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value.trimmingCharacters(in: .whitespaces)
    }

    static func remaining(in headers: [String: String]) -> Int? {
        header(remainingHeader, in: headers).flatMap { Int($0) }
    }

    /// `Retry-After` in seconds (Discogs doesn't send the HTTP-date form).
    static func retryAfter(in headers: [String: String]) -> TimeInterval? {
        header(retryAfterHeader, in: headers).flatMap { TimeInterval($0) }.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
    }

    /// The headers of a response, as strings.
    static func headers(of response: URLResponse) -> [String: String] {
        var out: [String: String] = [:]
        for (key, value) in (response as? HTTPURLResponse)?.allHeaderFields ?? [:] {
            if let key = key as? String { out[key] = "\(value)" }
        }
        return out
    }
}
