import Foundation

/// Loving or unloving one song on Last.fm (`track.love` / `track.unlove`), made when the song is liked or unliked.
public struct LoveChange: Codable, Hashable, Sendable, Identifiable {
    public var artist: String
    public var track: String
    public var loved: Bool
    /// When the change was made; part of its identity, so a newer change of the same song is never mistaken for it.
    public var at: Date

    public init(artist: String, track: String, loved: Bool, at: Date) {
        self.artist = artist; self.track = track; self.loved = loved; self.at = at
    }

    public init(track t: Track, loved: Bool, at: Date) {
        self.init(artist: t.artist, track: t.title, loved: loved, at: at)
    }

    /// The song as Last.fm knows it: artist and title, case and surrounding spaces ignored. One change per key is kept.
    public var id: String { Self.key(artist: artist, track: track) }

    public static func key(artist: String, track: String) -> String {
        func norm(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        return norm(artist) + "\u{1F}" + norm(track)
    }

    public static func key(_ t: Track) -> String { key(artist: t.artist, track: t.title) }

    /// Last.fm needs an artist and a title.
    public var isSubmittable: Bool {
        !artist.trimmingCharacters(in: .whitespaces).isEmpty && !track.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// The changes to send when `tracks` were liked or unliked. Last.fm has one entry per artist and title, so an unlike
    /// is left out while another liked song (`stillLiked`, after the change) is the same song on Last.fm, such as the
    /// album copy of a song also on a compilation. Each song once.
    public static func changes(for tracks: [Track], loved: Bool, at: Date, stillLiked: [Track] = []) -> [LoveChange] {
        let liked = loved ? [] : Set(stillLiked.map(key))
        var seen = Set<String>()
        return tracks.compactMap { t in
            let change = LoveChange(track: t, loved: loved, at: at)
            guard change.isSubmittable, !liked.contains(change.id), seen.insert(change.id).inserted else { return nil }
            return change
        }
    }
}

extension LastFMClient {
    /// `track.love` or `track.unlove`. Last.fm answers either with an empty object; both are idempotent.
    public func send(_ change: LoveChange, sessionKey: String) async throws {
        try await post(change.loved ? "track.love" : "track.unlove",
                       ["artist": change.artist, "track": change.track, "sk": sessionKey])
    }
}

/// Love and unlove changes waiting to be sent, persisted as JSON like `ScrobbleQueue`. Only the latest change per song
/// is kept: liking then unliking a song before it went out sends just the unlike.
public final class LoveQueue: @unchecked Sendable {
    public static let capacity = 10_000

    private let url: URL
    private let lock = NSLock()
    private var items: [LoveChange]

    public init(url: URL) {
        self.url = url
        let stored = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([LoveChange].self, from: $0) } ?? []
        // Untrusted file: one per song, the last one written wins.
        var byKey: [String: LoveChange] = [:]
        var order: [String] = []
        for c in stored where c.isSubmittable {
            if byKey[c.id] == nil { order.append(c.id) }
            byKey[c.id] = c
        }
        items = order.compactMap { byKey[$0] }
    }

    /// Oldest change first.
    public var pending: [LoveChange] { lock.withLock { items } }
    public var count: Int { lock.withLock { items.count } }

    /// Queues the changes, each replacing any change of the same song still waiting.
    public func set(_ changes: [LoveChange]) {
        lock.withLock {
            for c in changes where c.isSubmittable {
                items.removeAll { $0.id == c.id }
                items.append(c)
            }
            if items.count > Self.capacity { items.removeFirst(items.count - Self.capacity) }
            save()
        }
    }

    /// Removes a change once it's been sent (or refused for good), unless a newer change of the song replaced it meanwhile.
    public func remove(_ change: LoveChange) {
        lock.withLock {
            let before = items.count
            items.removeAll { $0 == change }
            if items.count != before { save() }
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(items).write(to: url, options: .atomic)
        } catch {
            // Keep the in-memory queue; the next change tries again.
        }
    }
}

/// Sends a `LoveQueue` to Last.fm, one request at a time (the API has no batch form), paced so a long list (Love All
/// Liked Songs) stays well under Last.fm's limit of five requests a second.
public enum LoveSender {
    public static let spacing: Duration = .milliseconds(600)

    public enum Outcome: Equatable, Sendable {
        /// Everything waiting was sent (or refused for good: `refused` holds the last such error).
        case done(sent: Int, refused: LastFMError?)
        /// A temporary problem: what's left stays queued for a retry.
        case retryLater(LastFMError, sent: Int)
        /// The session or the API account is no longer accepted: what's left stays queued until the user reconnects.
        case account(LastFMError, sent: Int)
        case cancelled(sent: Int)
    }

    /// Sends the queue's changes oldest first, including any queued while it runs. A change Last.fm refuses for good
    /// (an unknown track, a bad parameter) is dropped rather than block the rest.
    public static func run(_ queue: LoveQueue, client: LastFMClient, sessionKey: String,
                           pause: @Sendable () async throws -> Void = { try await Task.sleep(for: spacing) },
                           onSent: @Sendable (LoveChange) async -> Void = { _ in }) async -> Outcome {
        var sent = 0
        var refused: LastFMError?
        var first = true
        while let next = queue.pending.first {
            if Task.isCancelled { return .cancelled(sent: sent) }
            if !first {
                do { try await pause() } catch { return .cancelled(sent: sent) }
            }
            first = false
            do {
                try await client.send(next, sessionKey: sessionKey)
                queue.remove(next)
                sent += 1
                await onSent(next)
            } catch {
                let e = error as? LastFMError ?? .http(0)
                if e.requiresReauthorization || e.isConfigurationError { return .account(e, sent: sent) }
                if e.isRetryable { return .retryLater(e, sent: sent) }
                queue.remove(next)
                refused = e
            }
        }
        return .done(sent: sent, refused: refused)
    }
}
