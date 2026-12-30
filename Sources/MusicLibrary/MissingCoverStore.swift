import Foundation
import MusicLibraryCore
import MusicLibraryUI
import SwiftUI

/// Find Missing Covers: looks the CDs and records without a cover up on Discogs, in the background, and gives each the
/// one that fits (`DiscogsCoverFinder`). Started by the user; goes on after a relaunch until it's done or paused.
@MainActor @Observable
final class MissingCoverStore {
    private(set) var isRunning = false
    private(set) var done = 0
    private(set) var total = 0
    private(set) var found = 0
    /// Why it stopped, when it wasn't the user.
    private(set) var problem: String?
    /// A run just ended: its result shows until it's dismissed.
    private(set) var isFinished = false

    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var log = MissingCoverLog.load()

    private struct Work: Sendable {
        var item: CollectionItem
        var songs: [String]
        /// The Discogs release its value came from.
        var pricedFrom: Int?
    }

    /// Copies looked up at a time: most of the wait is for pictures, and requests take turns anyway.
    nonisolated private static let atOnce = 3
    private static let batch = 6
    /// How long a copy Discogs had no cover for is left alone, unless it's asked for again.
    private static let retryAfter: TimeInterval = 30 * 86_400

    /// The CDs and records shown without a cover.
    func missing(_ model: AppModel) -> [CollectionItem] {
        model.collection.items.filter { $0.isEditable && $0.medium.isPhysical && $0.coverFile == nil && model.collection.coverPath($0) == nil }
    }

    /// Goes on with a search that was running when the app was quit.
    func resumeIfNeeded() {
        guard log.isRunning, worker == nil, let model, log.library == model.libraryRoot.path, DiscogsToken.stored != nil else { return }
        start()
    }

    /// Goes on where a paused search stopped; once every copy was looked up, asks for the ones without a cover again.
    func start() {
        let isResuming = log.isRunning
        guard worker == nil, let model, let db = model.database else { return }
        problem = nil
        isFinished = false
        let now = Date()
        let all = missing(model)
        var wanted = all.filter { item in log.checked[item.id].map { now.timeIntervalSince($0) > Self.retryAfter } ?? true }
        if wanted.isEmpty, !isResuming { wanted = all }
        (done, total, found) = (0, wanted.count, 0)
        log.isRunning = !wanted.isEmpty
        log.library = model.libraryRoot.path
        log.save()
        guard !wanted.isEmpty else { isFinished = true; return }
        guard DiscogsToken.stored != nil else { return stopped(DiscogsError.accountNeeded.localizedDescription) }
        isRunning = true
        let work = wanted.map { Work(item: $0, songs: songs(of: $0, model), pricedFrom: model.values.values[$0.id]?.releaseID) }
        // Quicker than the client the sheets use, which leaves room for them: they share the app's limit all the same.
        let discogs = DiscogsClient(window: 40, token: { DiscogsToken.stored })
        let finder = DiscogsCoverFinder(sources: .init(search: { try await discogs.searchEditions($0) }, release: { try await discogs.release(id: $0) },
                                                       image: { try await discogs.image($0).flatMap(CoverImage.jpeg) }))
        let root = model.libraryRoot
        worker = Task { [weak self] in
            do {
                for start in stride(from: 0, to: work.count, by: Self.batch) {
                    let part = Array(work[start..<min(start + Self.batch, work.count)])
                    let covers = try await Self.covers(part, finder)
                    try Task.checkCancellation()
                    guard let self, let model = self.model, model.database === db else { return }
                    let saved = try await Task.detached { try db.fillCovers(covers, root: root) }.value
                    model.importedItemsChanged(saved)
                    self.found += saved.count
                    self.done += part.count
                    for w in part { self.log.checked[w.item.id] = covers[w.item.id] == nil ? Date() : nil }
                    self.log.save()
                }
                self?.finished()
            } catch {
                guard !Task.isCancelled else { return }
                self?.stopped(error.localizedDescription)
            }
        }
    }

    func pause() {
        cancel()
        log.isRunning = false
        log.save()
    }

    /// Stops without forgetting that it was running (another library is opening).
    func cancel() {
        worker?.cancel()
        worker = nil
        isRunning = false
        isFinished = false
        problem = nil
    }

    func dismiss() {
        isFinished = false
        problem = nil
    }

    private func finished() {
        worker = nil
        isRunning = false
        isFinished = true
        log.isRunning = false
        log.save()
    }

    private func stopped(_ why: String) {
        worker = nil
        isRunning = false
        problem = why
        log.isRunning = false
        log.save()
    }

    private func songs(of item: CollectionItem, _ model: AppModel) -> [String] {
        let filed = model.collection.filedSongs[item.id]?.map(\.title) ?? []
        return filed.isEmpty ? model.albumInfo.infos[item.albumKey]?.tracklist.map(\.title) ?? [] : filed
    }

    nonisolated private static func covers(_ work: [Work], _ finder: DiscogsCoverFinder) async throws -> [String: Data] {
        try await withThrowingTaskGroup(of: (String, Data?).self) { group in
            var next = work.makeIterator(), out: [String: Data] = [:]
            func add() {
                guard let w = next.next() else { return }
                group.addTask { (w.item.id, try await finder.cover(for: w.item, songs: w.songs, pricedFrom: w.pricedFrom)?.jpeg) }
            }
            for _ in 0..<atOnce { add() }
            while let (id, data) = try await group.next() {
                out[id] = data
                add()
            }
            return out
        }
    }
}

/// How finding the missing covers goes, at the top of the Shelf; the offer to look for them otherwise.
struct MissingCoverStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let store = model.missingCovers
        if store.isRunning {
            HStack(spacing: 10) {
                ProgressView(value: Double(store.done), total: Double(max(store.total, 1))).frame(width: 140)
                Text("Finding covers on Discogs: \(store.done.formatted()) of \(store.total.formatted()), \(store.found.formatted()) found")
                    .monospacedDigit().lineLimit(1)
                Button("Pause") { store.pause() }.buttonStyle(.link)
            }
            .font(.callout).foregroundStyle(.secondary)
        } else if let problem = store.problem {
            HStack(spacing: 10) {
                Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).lineLimit(2)
                if DiscogsToken.stored == nil { SettingsLink { Text("Open Settings…") }.buttonStyle(.link) }
                Button("Try Again") { store.start() }.buttonStyle(.link)
                dismiss(store)
            }
            .font(.callout)
        } else if store.isFinished {
            HStack(spacing: 10) {
                Text(store.found == 0 ? "Discogs has no cover that surely fits the ones left." : "Found \(store.found.formatted()) of \(store.total.formatted()) covers on Discogs.")
                dismiss(store)
            }
            .font(.callout).foregroundStyle(.secondary)
        }
    }

    private func dismiss(_ store: MissingCoverStore) -> some View {
        Button { store.dismiss() } label: { Image(systemName: "xmark") }
            .buttonStyle(.borderless).controlSize(.small).help("Hide this").accessibilityLabel("Hide")
    }
}
