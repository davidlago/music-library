import Foundation
import MusicLibraryCore

/// The songs in the player's queue that come from Apple Music (`AppleStream`): what each one is, its cover and its clip.
@MainActor
final class AppleStreamStore {
    private struct Queued { let stream: AppleStream; let cover: URL? }
    private var queued: [Int64: Queued] = [:]
    private let finder: AppleStreamFinder

    init(client: ApplePreviewClient) { finder = AppleStreamFinder(client: client) }

    /// The tracks to put in the queue for `streams`.
    func tracks(_ streams: [AppleStream], cover: URL?) -> [Track] {
        streams.map { s in
            queued[s.track.id] = Queued(stream: s, cover: cover)
            return s.track
        }
    }

    func cover(for track: Track) -> URL? { queued[track.id]?.cover }

    /// The song's sample, nil when Apple Music doesn't have it.
    func sampleURL(for track: Track) async throws -> URL? {
        guard let stream = queued[track.id]?.stream else { return nil }
        return try await finder.song(for: stream)?.previewURL.flatMap { ApplePreviewParser.isAppleURL($0) ? $0 : nil }
    }

    /// Looks the song up ahead of its turn, so there's no gap before it.
    func prefetch(_ track: Track) {
        guard let stream = queued[track.id]?.stream else { return }
        Task { _ = try? await finder.song(for: stream) }
    }
}
