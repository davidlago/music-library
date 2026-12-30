import Foundation

/// What a queue of artist or album lookups does when one fails. MusicBrainz turns away many requests at busy times, so
/// one failure can't end a queue of thousands: the lookup goes to the back, after a pause that grows while nothing works.
public struct InfoRetry: Sendable {
    public enum Step: Equatable, Sendable {
        /// Wait this many seconds, with the lookup put back at the end of the queue.
        case later(after: TimeInterval)
        /// Go on without it: it was refused for good, or failed too often while others worked.
        case skip
        /// Nothing has worked for a long time (offline, or a service is down): stop until the next sync.
        case stop
    }

    /// Pauses after each failure in a row; the last one repeats up to `maxInARow` (about an hour). They stay short because
    /// an overloaded MusicBrainz refuses requests at random and asks to be tried again after a second.
    static let waits: [TimeInterval] = [2, 3, 5, 10]
    static let maxInARow = 300
    static let maxPerLookup = 5

    private var inARow = 0
    private var failures: [String: Int] = [:]

    public init() {}

    public mutating func succeeded(_ key: String) {
        inARow = 0
        failures[key] = nil
    }

    public mutating func failed(_ key: String, _ error: any Error) -> Step {
        guard Self.isPassing(error) else { return .skip }
        inARow += 1
        guard inARow < Self.maxInARow else { return .stop }
        failures[key, default: 0] += 1
        // Failures while nothing works say nothing about this one.
        if failures[key, default: 0] >= Self.maxPerLookup, inARow < Self.maxPerLookup { failures[key] = nil; return .skip }
        return .later(after: Self.waits[min(inARow, Self.waits.count) - 1])
    }

    /// Whether the same request may work later: the server is busy or down, or the network is.
    public static func isPassing(_ error: any Error) -> Bool {
        switch error {
        case NetworkError.http(let code, _): code == 429 || code >= 500 || code == 0
        case let e as DiscogsError: e == .busy
        case is URLError: true
        default: false
        }
    }
}
