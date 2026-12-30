import Foundation
import MusicLibraryCore

/// Looks up where a copy's songs charted (Wikipedia), when its info is updated from its page. What's missing is filled
/// in; what differs from what's filed is asked about first (`CollectionSheet.chartConflicts`).
@MainActor @Observable
final class ChartLookupStore {
    enum State: Equatable {
        /// Of the album's artists: a compilation has many.
        case looking(done: Int, of: Int)
        /// Songs filled in, songs that differ, and songs found.
        case done(added: Int, conflicts: Int, matched: Int, page: URL?)
        case failed(String)
    }

    /// By item id, for its page's line; gone when the library closes.
    private(set) var states: [String: State] = [:]
    /// What to ask about, until it's answered.
    private(set) var conflicts: [String: [ChartUpdate.Conflict]] = [:]

    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private let finder = ChartFinder()

    func isLooking(_ itemID: String) -> Bool { tasks[itemID] != nil }

    func cancel() {
        tasks.values.forEach { $0.cancel() }
        tasks = [:]; states = [:]; conflicts = [:]
    }

    func dismiss(_ itemID: String) {
        guard !isLooking(itemID) else { return }
        states[itemID] = nil
    }

    func lookUp(_ item: CollectionItem, model: AppModel) {
        guard item.isEditable, tasks[item.id] == nil else { return }
        let id = item.id
        conflicts[id] = nil
        states[id] = .looking(done: 0, of: 0)
        tasks[id] = Task { [weak self, weak model] in
            guard let self, let model else { return }
            do {
                // The songs come from the track list being downloaded; not for long, when MusicBrainz is busy.
                let deadline = ContinuousClock.now + .seconds(20)
                while model.albumInfo.isPending(item.albumKey), .now < deadline { try await Task.sleep(for: .milliseconds(200)) }
                let update = try await self.find(id, model: model)
                guard !Task.isCancelled else { return }
                if update.added > 0 { model.saveSongs(update.songs, itemID: id) }
                self.states[id] = .done(added: update.added, conflicts: update.conflicts.count, matched: update.matched, page: update.pages.first)
                self.tasks[id] = nil
                if !update.conflicts.isEmpty {
                    self.conflicts[id] = update.conflicts
                    // Another sheet stays; the line on the page opens this one.
                    if model.collectionSheet == nil { model.collectionSheet = .chartConflicts(itemID: id) }
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.states[id] = .failed(error.localizedDescription)
                self.tasks[id] = nil
            }
        }
    }

    private func find(_ id: String, model: AppModel) async throws -> ChartUpdate {
        guard let item = model.item(id: id) else { throw CancellationError() }
        let before = model.chartRows(item)
        let credits = ChartLookup.credits(rows: before.rows, filed: before.filed, albumArtist: item.artist)
        let found = try await ChartLookup.find(credits, finder: finder) { [weak model] artist in
            await model?.artistInfo.info(for: artist)?.links.first { $0.kind == .wikipedia }?.url
        } progress: { [weak self] done in
            await self?.setProgress(id, done, credits.count)
        }
        try Task.checkCancellation()
        // The songs as they are now: some may have been edited meanwhile.
        guard let item = model.item(id: id) else { throw CancellationError() }
        let now = model.chartRows(item)
        // A reissue's own year is later than the album's.
        let year = [item.year, model.albumInfo.infos[item.albumKey]?.firstReleaseYear].compactMap { $0 }.min()
        return ChartUpdate(rows: now.rows, filed: now.filed, albumArtist: item.artist, albumYear: year, found: found)
    }

    private func setProgress(_ id: String, _ done: Int, _ total: Int) {
        if tasks[id] != nil { states[id] = .looking(done: done, of: total) }
    }

    /// Replaces the chosen songs' positions; the others keep what's filed.
    func resolve(_ itemID: String, replacing chosen: Set<Int>, model: AppModel) {
        let replaced = (conflicts[itemID] ?? []).filter { chosen.contains($0.id) }
        conflicts[itemID] = nil
        // What was filled in without asking still shows.
        if case .done(let added, _, let matched, let page) = states[itemID], added > 0 {
            states[itemID] = .done(added: added, conflicts: 0, matched: matched, page: page)
        } else {
            states[itemID] = nil
        }
        guard !replaced.isEmpty, let item = model.item(id: itemID) else { return }
        model.saveSongs(ChartUpdate.replacing(replaced, in: model.chartRows(item).filed), itemID: itemID)
    }
}
