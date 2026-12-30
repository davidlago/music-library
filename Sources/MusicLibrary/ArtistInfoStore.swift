import AppKit
import CryptoKit
import Foundation
import MusicLibraryCore

/// Artist photos, bios and links, fetched in the background and cached in the library
/// (database rows plus photos in `<library>/Artist Images`). A photo the user chose (`artist_photos`) wins over the
/// downloaded one, and updating the info never replaces it.
@MainActor @Observable
final class ArtistInfoStore {
    private enum Keys { static let autoSync = "artistInfoAutoSync" }

    /// Refresh info older than this; artists with nothing online are retried sooner.
    static let maxAge: TimeInterval = 90 * 86_400
    static let notFoundRetry: TimeInterval = 14 * 86_400

    var autoSync: Bool {
        didSet {
            UserDefaults.standard.set(autoSync, forKey: Keys.autoSync)
            if autoSync { onAutoSyncEnabled?() }
        }
    }

    private(set) var infos: [String: ArtistInfo] = [:]
    /// Downloaded photos, by artist key.
    private(set) var imageFiles: [String: String] = [:]
    /// Photos the user chose, by artist key.
    private(set) var chosenPhotos: [String: ArtistPhotoChoice] = [:]
    /// The artist being fetched right now.
    private(set) var current: String?
    private(set) var remaining = 0
    private(set) var lastError: String?
    /// Paused after failed requests, to try again shortly.
    private(set) var isWaiting = false

    @ObservationIgnored var onAutoSyncEnabled: (() -> Void)?
    /// Called when the queue has run out (or was given up on).
    @ObservationIgnored var onDrained: (() -> Void)?
    @ObservationIgnored private var queue: [(name: String, ids: [String])] = []
    @ObservationIgnored private var worker: Task<Void, Never>?
    /// Artists still to get a picture from Deezer. It doesn't wait for the info, which can take MusicBrainz hours.
    private(set) var picturesRemaining = 0
    @ObservationIgnored private var pictureQueue: [String] = []
    @ObservationIgnored private var pictureWorker: Task<Void, Never>?
    @ObservationIgnored private var database: Database?
    @ObservationIgnored private var root: URL?
    @ObservationIgnored private let images = NSCache<NSString, NSImage>()

    init() {
        let d = UserDefaults.standard
        autoSync = d.object(forKey: Keys.autoSync) == nil ? true : d.bool(forKey: Keys.autoSync)
    }

    static func key(_ name: String) -> String { name.lowercased() }

    var isSyncing: Bool { current != nil || isWaiting }

    func info(for name: String) -> ArtistInfo? { infos[Self.key(name)] }

    func isFetching(_ name: String) -> Bool { current == Self.key(name) || queue.contains { Self.key($0.name) == Self.key(name) } }

    var imageDirectory: URL? { root?.appendingPathComponent("Artist Images", isDirectory: true) }

    /// The photo shown for an artist: the chosen one, else the downloaded one. Changes whenever the photo does.
    func imageFile(for name: String) -> String? {
        let key = Self.key(name)
        return chosenPhotos[key]?.file ?? imageFiles[key]
    }

    func hasChosenPhoto(_ name: String) -> Bool { chosenPhotos[Self.key(name)] != nil }

    /// Who to credit for the photo shown ("Photo: …"); nil for the user's own images.
    func photoCredit(for name: String) -> (label: String, url: URL?)? {
        if let chosen = chosenPhotos[Self.key(name)] {
            return chosen.credit.map { ($0, chosen.creditURL) }
        }
        return info(for: name)?.imageCredit
    }

    func imageURL(for name: String) -> URL? {
        // File names come from library.sqlite, which may have been made elsewhere.
        guard let file = imageFile(for: name), ArtistPhotoChoice.isSafeFileName(file) else { return nil }
        return imageDirectory?.appendingPathComponent(file)
    }

    /// Loads (and caches) an artist photo off the main thread.
    func image(for name: String) async -> NSImage? {
        guard let url = imageURL(for: name) else { return nil }
        if let cached = images.object(forKey: url.path as NSString) { return cached }
        let data = await Task.detached { try? Data(contentsOf: url) }.value
        guard let data, let image = NSImage(data: data) else { return nil }
        images.setObject(image, forKey: url.path as NSString)
        return image
    }

    // MARK: Library

    func open(database: Database?, root: URL) {
        cancel()
        cancelPictures()
        self.database = database
        self.root = root
        images.removeAllObjects()
        let cached = (try? database?.artistInfos()) ?? [:]
        infos = cached.mapValues(\.info)
        imageFiles = cached.compactMapValues(\.imageFile)
        chosenPhotos = (try? database?.artistPhotos()) ?? [:]
    }

    // MARK: Chosen photos

    /// Makes `jpeg` the artist's photo. Saved under a new name each time, so views showing the old one reload.
    func setPhoto(_ jpeg: Data, for name: String, credit: String?, creditURL: URL?) throws {
        guard let database, let dir = imageDirectory else { throw CocoaError(.fileNoSuchFile) }
        let key = Self.key(name)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = "\(Self.fileStem(name))-\(UUID().uuidString.prefix(8).lowercased()).jpg"
        let url = dir.appendingPathComponent(file)
        try jpeg.write(to: url, options: .atomic)
        let choice = ArtistPhotoChoice(file: file, credit: credit, creditURL: creditURL?.webLink)
        do {
            try database.saveArtistPhoto(key: key, choice)
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        let old = chosenPhotos[key]?.file
        chosenPhotos[key] = choice
        if let old { removeImageFile(old) }
    }

    /// Goes back to the downloaded photo.
    func removeChosenPhoto(for name: String) throws {
        let key = Self.key(name)
        guard let database, let old = chosenPhotos[key]?.file else { return }
        try database.saveArtistPhoto(key: key, nil)
        chosenPhotos[key] = nil
        removeImageFile(old)
    }

    private func removeImageFile(_ file: String) {
        guard ArtistPhotoChoice.isSafeFileName(file), let url = imageDirectory?.appendingPathComponent(file) else { return }
        images.removeObject(forKey: url.path as NSString)
        try? FileManager.default.removeItem(at: url)
    }

    func needsSync(_ name: String, now: Date = Date()) -> Bool {
        guard let info = infos[Self.key(name)] else { return true }
        let age = now.timeIntervalSince(info.fetchedAt)
        return info.notFound ? age > Self.notFoundRetry : age > Self.maxAge
    }

    /// Queues artists without (fresh) info.
    func syncMissing(_ artists: [(name: String, ids: [String])], fetcher: InfoFetcher) {
        syncPictures(artists.map(\.name))
        enqueue(artists.filter { !$0.name.isEmpty && needsSync($0.name) }, fetcher: fetcher)
    }

    /// Queues artists regardless of what's cached, those without info first.
    func refresh(_ artists: [(name: String, ids: [String])], fetcher: InfoFetcher) {
        let named = artists.filter { !$0.name.isEmpty }
        syncPictures(named.map(\.name), again: true)
        enqueue(named.filter { needsSync($0.name) } + named.filter { !needsSync($0.name) }, fetcher: fetcher)
    }

    /// Fetches an artist the user is looking at next, ahead of the queue, if it isn't cached.
    func ensure(_ artist: (name: String, ids: [String]), fetcher: InfoFetcher) {
        syncPictures([artist.name], first: true)
        guard !artist.name.isEmpty, needsSync(artist.name), current != Self.key(artist.name) else { return }
        queue.removeAll { Self.key($0.name) == Self.key(artist.name) }
        queue.insert(artist, at: 0)
        start(fetcher)
    }

    func cancel() {
        worker?.cancel()
        worker = nil
        queue = []
        current = nil
        isWaiting = false
        remaining = 0
    }

    // MARK: Pictures

    /// Queues artists with no picture, unless Deezer had none lately (`again` asks anyway).
    func syncPictures(_ names: [String], again: Bool = false, first: Bool = false) {
        var queued = first ? [] : Set(pictureQueue.map(Self.key))
        let new = names.filter { name in
            ArtistPhotoParser.isArtistName(name) && imageFile(for: name) == nil
                && (again || info(for: name)?.needsPictureCheck() ?? true) && queued.insert(Self.key(name)).inserted
        }
        guard !new.isEmpty else { return }
        if first { pictureQueue.removeAll { queued.contains(Self.key($0)) } }
        pictureQueue = first ? new + pictureQueue : pictureQueue + new
        picturesRemaining = pictureQueue.count
        guard pictureWorker == nil else { return }
        pictureWorker = Task { [weak self] in await self?.drainPictures() }
    }

    func cancelPictures() {
        pictureWorker?.cancel()
        pictureWorker = nil
        pictureQueue = []
        picturesRemaining = 0
    }

    /// Four at a time: well under Deezer's 50 requests in 5 seconds.
    private func drainPictures() async {
        var finder = ArtistPhotoFinder.reconnecting()
        var retry = InfoRetry()
        var refusals = PictureRefusals()
        while !Task.isCancelled, !pictureQueue.isEmpty {
            let asking = finder
            let batch = Array(pictureQueue.prefix(4))
            pictureQueue.removeFirst(batch.count)
            let results = await withTaskGroup(of: (String, Result<ArtistPhotoFinder.Picture?, any Error>).self) { group in
                for name in batch {
                    group.addTask {
                        do { return (name, .success(try await asking.picture(named: name))) } catch { return (name, .failure(error)) }
                    }
                }
                var all: [(String, Result<ArtistPhotoFinder.Picture?, any Error>)] = []
                for await r in group { all.append(r) }
                return all
            }
            guard !Task.isCancelled else { return }
            var pause: TimeInterval = 0
            var refused: [String] = []
            for (name, result) in results {
                switch result {
                case .success(let picture):
                    retry.succeeded(Self.key(name))
                    if picture != nil { refusals.gotPicture() }
                    savePicture(picture, for: name)
                case .failure(is ArtistPhotoFinder.PictureRefused):
                    refused.append(name)
                case .failure(let error):
                    switch retry.failed(Self.key(name), error) {
                    case .skip: break
                    case .later(let seconds): pictureQueue.append(name); pause = max(pause, seconds)
                    case .stop: pictureQueue = []
                    }
                }
            }
            if !refused.isEmpty {
                if let wait = refusals.refused() {
                    pictureQueue = refused + pictureQueue
                    pause = max(pause, wait)
                    finder = .reconnecting()
                } else { pictureQueue = [] }
            }
            picturesRemaining = pictureQueue.count
            if pause > 0, !pictureQueue.isEmpty { try? await Task.sleep(for: .seconds(pause)) }
        }
        guard !Task.isCancelled else { return }
        pictureWorker = nil
    }

    /// Saves a picture found by name, or that there was none. Info fetched meanwhile may have brought its own.
    private func savePicture(_ picture: ArtistPhotoFinder.Picture?, for name: String) {
        let key = Self.key(name)
        guard let database, imageFile(for: name) == nil else { return }
        var info = infos[key] ?? .pictureOnly(name: name)
        info.pictureCheckedAt = Date()
        var file: String?
        if let picture, NSImage(data: picture.data) != nil {
            guard let saved = try? saveImage(picture.data, for: name, source: "deezer") else { return }
            file = saved
            info.imageURL = picture.imageURL
            info.imageCreditURL = picture.pageURL
        }
        guard (try? database.saveArtistInfo(key: key, info, imageFile: file)) != nil else { return }
        infos[key] = info
        if let file { imageFiles[key] = file }
    }

    private func enqueue(_ artists: [(name: String, ids: [String])], fetcher: InfoFetcher) {
        var queued = Set(queue.map { Self.key($0.name) })
        if let current { queued.insert(current) }
        for a in artists where queued.insert(Self.key(a.name)).inserted { queue.append(a) }
        start(fetcher)
    }

    private func start(_ fetcher: InfoFetcher) {
        remaining = queue.count + (current == nil ? 0 : 1)
        guard worker == nil, !queue.isEmpty else { return }
        lastError = nil
        worker = Task { [weak self] in
            await self?.drain(fetcher)
        }
    }

    private func drain(_ fetcher: InfoFetcher) async {
        var retry = InfoRetry()
        while !Task.isCancelled, !queue.isEmpty {
            let next = queue.removeFirst()
            current = Self.key(next.name)
            remaining = queue.count + 1
            do {
                var info = try await fetcher.fetch(name: next.name, taggedIds: next.ids)
                var file: String?
                if let url = info.imageURL, let data = try? await fetcher.image(url), NSImage(data: data) != nil {
                    file = try? saveImage(data, for: next.name)
                } else if info.imageURL != nil {
                    info.imageURL = nil
                }
                guard !Task.isCancelled, let database else { break }
                retry.succeeded(Self.key(next.name))
                lastError = nil
                let key = Self.key(next.name), old = imageFiles[key]
                info = info.keepingPicture(of: infos[key])
                try? database.saveArtistInfo(key: key, info, imageFile: file ?? old)
                infos[key] = info
                if let file {
                    images.removeAllObjects()
                    imageFiles[key] = file
                    // Wikipedia's photo is of the artist MusicBrainz identified, so it replaces one found by name.
                    if let old, old != file, ArtistPhotoChoice.isSafeFileName(old), old != chosenPhotos[key]?.file { removeImageFile(old) }
                }
            } catch {
                guard !Task.isCancelled else { return }
                switch retry.failed(Self.key(next.name), error) {
                case .skip: break
                case .later(let seconds):
                    queue.append(next)
                    current = nil
                    isWaiting = true
                    try? await Task.sleep(for: .seconds(seconds))
                    guard !Task.isCancelled else { return }
                    isWaiting = false
                case .stop:
                    lastError = "Couldn't update artist info: MusicBrainz isn't answering. It's tried again when you next open the app."
                    queue = []
                }
            }
        }
        // `cancel` has already cleared up, and a new queue may be running.
        guard !Task.isCancelled else { return }
        current = nil
        remaining = 0
        worker = nil
        onDrained?()
    }

    /// A picture from another source gets a name of its own, so views showing the one before reload.
    private func saveImage(_ data: Data, for name: String, source: String? = nil) throws -> String {
        guard let dir = imageDirectory else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = "\(Self.fileStem(name))\(source.map { "-" + $0 } ?? "").jpg"
        try data.write(to: dir.appendingPathComponent(file), options: .atomic)
        return file
    }

    private static func fileStem(_ name: String) -> String {
        SHA256.hash(data: Data(key(name).utf8)).prefix(10).map { String(format: "%02x", $0) }.joined()
    }
}
