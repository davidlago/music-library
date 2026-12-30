import Foundation
import MusicLibraryCore

/// Importing a collection filed in Music Collector (`CollectionImportSheet`), and looking the imported albums up in the
/// background afterwards. The lookups left are kept in the library (`import_lookups`), so they go on after a relaunch.
@MainActor @Observable
final class CollectionImportStore {
    enum Phase {
        case choosing
        case reading
        case ready(MusicCollectorFile, [ImportPrefix])
        case failed(String)
        case imported(added: Int, filled: Int)
    }

    private(set) var phase = Phase.choosing
    private(set) var fileName = ""
    var options = ImportOptions()
    /// What importing with `options` would do; nil while it's worked out.
    private(set) var plan: ImportPlan?

    /// Imported items not looked up yet, and how the others went.
    private(set) var waiting = 0
    private(set) var found = 0
    private(set) var notFound = 0
    /// Why the lookups stopped, when it wasn't the user.
    private(set) var problem: String?
    private(set) var isLookingUp = false

    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var planning: Task<Void, Never>?

    private static let pausedKey = "importLookupsPaused"

    // MARK: The file

    func read(_ url: URL) {
        phase = .reading
        plan = nil
        fileName = url.lastPathComponent
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<(MusicCollectorFile, [ImportPrefix]), Error> in
                Result {
                    let file = try MusicCollectorFile.read(url)
                    return (file, CollectionImporter.prefixes(file))
                }
            }.value
            switch result {
            case .success(let (file, prefixes)):
                options = CollectionImporter.suggestedOptions(for: prefixes)
                phase = .ready(file, prefixes)
                updatePlan()
            case .failure(let error): phase = .failed(error.localizedDescription)
            }
        }
    }

    /// Works the plan out again after the options (or the collection) changed.
    func updatePlan() {
        guard case .ready(let file, _) = phase, let db = model?.database else { return }
        planning?.cancel()
        plan = nil
        let options = options
        planning = Task {
            // Typing a number changes it key by key.
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }
            // The items as saved: the collection shown may still be loading.
            let made = await Task.detached(priority: .userInitiated) {
                Result { CollectionImporter.plan(file, options: options, existing: try db.collectionItems().items,
                                                       existingSongs: try db.collectionSongIDs()) }
            }.value
            guard !Task.isCancelled else { return }
            switch made {
            case .success(let made): plan = made
            case .failure(let error): phase = .failed(error.localizedDescription)
            }
        }
    }

    func reset() {
        planning?.cancel()
        planning = nil
        phase = .choosing
        plan = nil
        fileName = ""
    }

    /// Adds the planned items and starts looking them up.
    func importPlan() {
        guard let plan, plan.clashes.isEmpty, let model, let db = model.database else { return }
        do {
            let added = try db.saveImport(plan)
            phase = .imported(added: added, filled: plan.fills.count)
            self.plan = nil
            UserDefaults.standard.removeObject(forKey: Self.pausedKey)
            model.collectionImported()
            open(db)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    // MARK: Lookups

    /// Reads what's left to look up in a library that was just opened, and goes on with it.
    func open(_ db: Database?) {
        stop()
        problem = nil
        count((try? db?.importLookups()) ?? [])
        if waiting > 0, !UserDefaults.standard.bool(forKey: Self.pausedKey) { start() }
    }

    private func count(_ lookups: [ImportLookup]) {
        waiting = lookups.filter { $0.state == .waiting }.count
        found = lookups.filter { $0.state == .found }.count
        notFound = lookups.filter { $0.state == .notFound }.count
    }

    func pause() {
        UserDefaults.standard.set(true, forKey: Self.pausedKey)
        stop()
        model?.syncArtistInfo()
    }

    func resume() {
        UserDefaults.standard.removeObject(forKey: Self.pausedKey)
        start()
    }

    /// Looks up the albums nothing was found for once more (after connecting Discogs, say).
    func retryNotFound() {
        guard let db = model?.database else { return }
        do {
            try db.retryImportLookups()
            count(try db.importLookups())
            resume()
        } catch {
            problem = error.localizedDescription
        }
    }

    private func stop() {
        worker?.cancel()
        worker = nil
        isLookingUp = false
    }

    private func start() {
        guard worker == nil, let model, let db = model.database else { return }
        problem = nil
        isLookingUp = true
        // Album and artist info waits: it uses the same few requests a second, and knows more once an album is found.
        model.albumInfo.cancel()
        model.artistInfo.cancel()
        let matcher = CollectionImportMatcher(sources: .init(musicBrainz: model.musicBrainz, coverArt: model.coverArt,
                                                             discogs: model.discogs, isConnected: { DiscogsToken.stored != nil }))
        worker = Task { [weak self] in
            do {
                let (lookups, items) = try await Task.detached {
                    (try db.importLookups().filter { $0.state == .waiting }, try db.collectionItems().items)
                }.value
                try await matcher.run(lookups, items: items) { [weak self] matches in try await self?.save(matches, in: db) }
                try Task.checkCancellation()
                self?.finished(db)
            } catch {
                guard !Task.isCancelled else { return }
                self?.worker = nil
                self?.isLookingUp = false
                self?.problem = "Couldn't reach MusicBrainz: \(error.localizedDescription)"
            }
        }
    }

    private func save(_ matches: [ImportMatch], in db: Database) throws {
        try Task.checkCancellation()
        guard !matches.isEmpty, let model, model.database === db else { return }
        model.importedItemsChanged(try db.applyImportMatches(matches, root: model.libraryRoot))
        waiting = max(0, waiting - matches.count)
        found += matches.filter { $0.lookup.state == .found }.count
        notFound += matches.filter { $0.lookup.state == .notFound }.count
    }

    private func finished(_ db: Database) {
        worker = nil
        isLookingUp = false
        guard let model, model.database === db else { return }
        do {
            // Albums whose item was removed meanwhile have no lookup to finish.
            let renamed = try db.adoptImportedArtistNames()
            count(try db.importLookups())
            if renamed > 0 { model.collectionImported() } else { model.syncArtistInfo() }
        } catch {
            problem = error.localizedDescription
        }
    }
}
