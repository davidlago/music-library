import AppKit
import Foundation
import MusicLibraryCore
import MusicLibraryUI
import SwiftUI

enum SidebarItem: Hashable {
    /// Listen Now: what's playing (or was last), what you've been playing, your week and what's beside it on the shelf.
    case listenNow
    /// The Shelf (`.all`), one medium, or To Digitize.
    case collection(CollectionScope)
    case songs, albums, artists, insights, musicDNA, concerts, importQueue, exportList, iPhone, catalog, catalogCheckouts, cdShop
    /// The Buy List: albums you're looking for and what they go for.
    case buyList
    /// The music chosen for the iCloud backup.
    case iCloud
    /// Digitize Vinyl: recording a record and cutting it into tracks.
    case digitizeVinyl
    case likedSongs
    case playlist(Int64)
    case smartPlaylist(Int64)
    case cd(String)
}

/// The collection's sheets, shown by `ContentView` from anywhere (menus, the Shelf, album pages).
enum CollectionSheet: Identifiable {
    case add(medium: CollectionMedium?, prefill: CollectionPrefill?)
    /// Find by Label, opened on a label when one is given.
    case findByLabel(Sticker?)
    case addLibraryAlbums
    /// Gaps and duplicates in the label series.
    case labelCheck
    /// Link to Library Album… for the item with this id.
    case link(itemID: String)
    /// Change Cover… for the item with this id, optionally with an image dropped on its cover.
    case cover(itemID: String, request: CoverSheetRequest)
    /// Change Edition… for the item with this id: the edition picker, which replaces only its release details.
    case changeEdition(itemID: String)
    /// Chart Positions… for the item with this id: where its songs charted.
    case charts(itemID: String)
    /// The chart positions found that differ from what's filed for the item with this id.
    case chartConflicts(itemID: String)
    /// Sync to Discogs.
    case discogsSync
    /// Spin This for the item with this id: put the CD or record on now, or scrobble a listen that's over.
    case spin(itemID: String)
    /// Import from Music Collector….
    case importCollection
    /// Import Files… for the item with this id: the chosen files matched to its tracks.
    case importFiles(itemID: String, urls: [URL])

    var id: String {
        switch self {
        case .add: "add"
        case .findByLabel: "find"
        case .addLibraryAlbums: "bulk"
        case .labelCheck: "labels"
        case .link(let id): "link-\(id)"
        case .cover(let id, let request): "cover-\(id)-\(request.id)"
        case .changeEdition(let id): "edition-\(id)"
        case .charts(let id): "charts-\(id)"
        case .chartConflicts(let id): "chart-conflicts-\(id)"
        case .discogsSync: "discogs"
        case .importCollection: "import-collection"
        case .spin(let id): "spin-\(id)"
        case .importFiles(let id, _): "import-\(id)"
        }
    }
}

struct SmartPlaylistDraft: Identifiable {
    var id: Int64?
    var name: String
    var query: String
}

/// Songs waiting for the user to confirm removing them from the library; `title` names them (an album).
struct RemovalRequest {
    var tracks: [Track]
    var title: String?
}

struct ExportState: Equatable {
    var title: String
    var done = 0
    var total = 0
    var error: String?
    /// Set when an export to the library layout finishes; playlist exports close the sheet instead.
    var summary: LibraryExportSummary?
    var destination: URL?
    /// The removable drive holding `destination`, offered for ejecting when the export is done.
    var ejectableVolume: URL?
}

@MainActor @Observable
final class AppModel {
    private enum Keys {
        static let root = "libraryRoot"
        static let contact = "musicBrainzContact"
        static let acoustID = "acoustIDKey"
        static let autoMatch = "autoMatch"
        static let matchRate = "matchOutputRate"
        static let matchBitDepth = "matchOutputBitDepth"
        static let ejectAfterRip = "ejectAfterRip"
        static let askCDOwnership = "collectionAskOnInsert"
        static let ejectAfterCataloging = "collectionEjectAfterCataloging"
        static let recentSearches = "recentSearches"
        static let dnaDepth = "musicDNADepth"
        static let exportList = "exportList"
        static let exportDatabase = "exportBackupDatabase"
        static let exportPlaylistFiles = "exportPlaylistFiles"
        static let exportDestination = "exportDestination"
        static let showsQueue = "showsQueue"
    }

    /// System, Light or Dark. A theme chosen in an older version becomes its mode (`AppearanceMode.resolve`).
    var appearance: AppearanceMode {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: AppearanceMode.defaultsKey)
            applyAppearance()
        }
    }

    /// Songs until the collection is first loaded, then Listen Now when the library or the collection has anything in
    /// it (unless something else was picked meanwhile).
    var sidebar: SidebarItem? = .songs {
        didSet {
            guard sidebar != oldValue else { return }
            sidebarChosen = true
            nowPlayingExpanded = false
            navigationPath = NavigationPath()
            // Picking a sidebar item leaves the search results page.
            if !searchText.isEmpty { searchText = "" }
        }
    }
    @ObservationIgnored private var sidebarChosen = false

    /// The sidebar row already selected was clicked again: back to its main page. Pages opened from it close, and so
    /// do search results.
    func sidebarReselected() {
        guard sidebar != nil else { return }
        nowPlayingExpanded = false
        if !navigationPath.isEmpty { navigationPath = NavigationPath() }
        if !searchText.isEmpty { searchText = "" }
    }
    var nowPlayingExpanded = false
    /// The Now Spinning popover over the player bar (Spin This).
    var showsSpin = false
    /// The Shelf's filter, in the collection query language (`showShelf(query:)` sets it).
    var shelfQuery = ""
    /// The collection sheet showing, if any (Add to Collection…, Find by Label…, Add Library Albums…).
    var collectionSheet: CollectionSheet?
    /// Restore from iCloud… is showing.
    var showsCloudRestore = false
    /// Set Up from iCloud… is showing (an empty library and a backup in iCloud, D21).
    var showsCloudSetup = false
    /// The item Remove from Collection… asks about (`collectionRemovalConfirmation`).
    var pendingItemRemoval: CollectionItem?
    /// The queue in the window's inspector.
    var showsQueue = UserDefaults.standard.bool(forKey: Keys.showsQueue) {
        didSet { UserDefaults.standard.set(showsQueue, forKey: Keys.showsQueue) }
    }
    /// Albums and artists pushed onto the content area.
    var navigationPath = NavigationPath()
    var searchText = "" {
        didSet {
            guard searchText != oldValue else { return }
            if !searchText.isEmpty { nowPlayingExpanded = false }
            navigationPath = NavigationPath()
            searchAutocorrect = true
            runSearch()
        }
    }
    /// Cleared when the user asks for their exact text after a spelling correction.
    private(set) var searchAutocorrect = true
    private(set) var searchResults = SearchResults()
    /// The collection items matching the search, trackless ones included.
    private(set) var searchItems: [CollectionItem] = []
    /// When the whole search is a label ("#12", "cd 12", "vinyl 12" or a bare number): the items with that label.
    private(set) var searchLabelHits: [CollectionItem] = []
    private(set) var recentSearches: [String]
    /// All tracks in library order.
    private(set) var tracks: [Track] = [] {
        didSet {
            var byKey: [String: [Track]] = [:]
            for t in tracks { byKey[SearchIndex.albumKey(album: t.album, artist: t.effectiveAlbumArtist), default: []].append(t) }
            tracksByAlbumKey = byKey.mapValues { list in
                list.sorted { (($0.metadata.discNo ?? 1), ($0.trackNo ?? 0)) < (($1.metadata.discNo ?? 1), ($1.trackNo ?? 0)) }
            }
        }
    }
    /// `tracks` by album key, each album's in disc and track order (`tracks(ofAlbumKey:)`).
    private var tracksByAlbumKey: [String: [Track]] = [:]
    /// Rebuilt in the background whenever the library changes.
    private(set) var index = SearchIndex.empty
    /// Bumped whenever `index` is replaced, so views can refresh derived data.
    private(set) var libraryVersion = 0
    private(set) var smartPlaylists: [SmartPlaylist] = []
    /// Who worked with whom, rebuilt with the search index.
    private(set) var collaborations = CollaborationGraph.empty
    /// Tracks by ID, for looking up graph and history results.
    private(set) var trackByID: [Int64: Track] = [:]
    /// The person at the center of Music DNA, and the ones visited before (for Back).
    private(set) var dnaCenter: String?
    private(set) var dnaHistory: [String] = []
    var dnaDepth: Int { didSet { UserDefaults.standard.set(dnaDepth, forKey: Keys.dnaDepth) } }
    /// Listening history per track.
    private(set) var playTotals: [Int64: PlayTotal] = [:]
    /// What AccurateRip said about tracks ripped from CDs, by track ID.
    private(set) var ripChecks: [Int64: RipCheck] = [:]
    /// Listening history per album artist (keyed by `ArtistInfoStore.key`).
    private(set) var artistPlayTotals: [String: PlayTotal] = [:]
    /// Listening history per album (keyed by `AlbumInfoStore.key`).
    private(set) var albumPlayTotals: [String: PlayTotal] = [:]
    /// When each album last got a track added (keyed by `AlbumInfoStore.key`).
    private(set) var albumAddedDates: [String: Date] = [:]
    private(set) var smartPlaylistCounts: [Int64: Int] = [:]
    var smartPlaylistDraft: SmartPlaylistDraft?
    var pendingRemoval: RemovalRequest?
    private(set) var stats: LibraryStats?
    private(set) var statsVersion = -1
    @ObservationIgnored private var indexGeneration = 0
    @ObservationIgnored private var statsTask: Task<Void, Never>?
    /// Listening stats for the period last asked for.
    private(set) var listening: ListeningStats?
    /// Bumped whenever a listen is recorded.
    private(set) var historyVersion = 0
    @ObservationIgnored private var listeningRequest: (period: ListeningStats.Period, library: Int, history: Int, at: Date)?
    @ObservationIgnored private var listeningTask: Task<Void, Never>?
    /// The last 7 days, for Listen Now, kept apart from `listening` so Insights keeps its own period.
    private(set) var weekListening: ListeningStats?
    @ObservationIgnored private var weekListeningRequest: (library: Int, history: Int, at: Date)?
    @ObservationIgnored private var weekListeningTask: Task<Void, Never>?
    /// Everything you own (CDs, records, downloads), with or without tracks in the library. Rebuilt off the main
    /// thread after each library reload and each change (`saveItem`, `deleteItem`).
    private(set) var collection = MusicCollection.empty
    /// The collection, searchable in the collection query language; rebuilt with `collection`.
    private(set) var collectionIndex = CollectionIndex.empty
    /// Bumped whenever `collection` is replaced.
    private(set) var collectionVersion = 0
    /// The songs that charted, for the Charts pane of Insights; nil until it's opened.
    private(set) var charts: ChartLibrary?
    @ObservationIgnored private var chartLibraryVersion: Int?
    /// The Collection pane of Insights.
    private(set) var collectionStats: CollectionStats?
    @ObservationIgnored private var collectionStatsRequest: (library: Int, collection: Int, history: Int)?
    @ObservationIgnored private var collectionStatsTask: Task<Void, Never>?
    /// The songs filed for each item (`collection_songs`), kept while the library is open; nil until they're read.
    @ObservationIgnored private var filedSongs: [String: [CollectionSong]]?
    @ObservationIgnored private var collectionGeneration = 0
    /// Items saved (or, as nil, deleted) since the last rebuild started, so lookups right after a change see it.
    @ObservationIgnored private var unsettledItems: [String: CollectionItem?] = [:]
    @ObservationIgnored private var appliedDefaultSidebar = false
    /// False until the open library's collection has been built once: until then `collection` is empty, so what
    /// Collection on iPhone adds isn't known (the iPhone selection isn't tidied and syncs wait).
    @ObservationIgnored private var collectionLoaded = false
    /// The album keys and artists of the collection that info was last fetched for (`syncArtistInfo`).
    @ObservationIgnored private var infoSyncedKeys: Set<String>?
    /// False while a reload rebuilds `index`, which is then of other tracks than `tracks`.
    @ObservationIgnored private var indexIsCurrent = false
    /// The songs you bought (entered when importing).
    private(set) var trackPurchases: [Int64: TrackPurchase] = [:]
    /// Bumped when an album gets a new cover, so views showing the same cover.jpg load it again.
    private(set) var coverRevision = 0
    private(set) var albums: [AlbumSummary] = []
    private(set) var artists: [ArtistSummary] = []

    /// Every artist in either collection: the digital collection's (`artists`), plus the ones you only own on CD or
    /// vinyl, their albums counted once per album and no songs. Case-insensitively by name, like artist pages.
    var allArtists: [ArtistSummary] { collection.artists(adding: artists) }
    private(set) var playlists: [Playlist] = []
    /// When each liked song was liked; the Liked Songs playlist.
    private(set) var likedDates: [Int64: Date] = [:]
    private(set) var totalTracks = 0
    private(set) var libraryRoot: URL
    private(set) var database: Database?
    private(set) var tools = ToolLocator()
    var errorMessage: String?
    var renamingPlaylistID: Int64?
    var exportState: ExportState?
    @ObservationIgnored private var exportTask: Task<Void, Never>?
    /// What "Export…" on the Export List page copies (albums, songs, artists, playlists).
    private(set) var exportList: [ExportItem] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(exportList), forKey: Keys.exportList) }
    }
    var exportBackupDatabase: Bool { didSet { UserDefaults.standard.set(exportBackupDatabase, forKey: Keys.exportDatabase) } }
    var exportPlaylistFiles: Bool { didSet { UserDefaults.standard.set(exportPlaylistFiles, forKey: Keys.exportPlaylistFiles) } }
    /// Where the Export List is copied to (e.g. a USB music player), kept between launches.
    private(set) var exportDestination: URL? {
        didSet {
            UserDefaults.standard.set(exportDestination?.path, forKey: Keys.exportDestination)
            if let exportDestination { FolderBookmarks.shared.save(exportDestination, for: Keys.exportDestination) }
            else { FolderBookmarks.shared.forget(Keys.exportDestination) }
        }
    }
    /// Bumped when an export ends, so views showing the destination's contents rescan it.
    private(set) var exportRevision = 0

    var mbContact: String { didSet { UserDefaults.standard.set(mbContact, forKey: Keys.contact); applyContact() } }
    var acoustIDKey: String { didSet { KeychainStore.app.set(acoustIDKey, for: Keys.acoustID) } }
    var autoMatch: Bool { didSet { UserDefaults.standard.set(autoMatch, forKey: Keys.autoMatch) } }
    var ejectAfterRip: Bool { didSet { UserDefaults.standard.set(ejectAfterRip, forKey: Keys.ejectAfterRip) } }
    /// Settings ▸ Collection: ask whether an inserted CD with no item is yours, instead of adding it by default.
    var askCDOwnership: Bool { didSet { UserDefaults.standard.set(askCDOwnership, forKey: Keys.askCDOwnership) } }
    /// Settings ▸ Collection: eject a CD once Catalog Without Ripping has saved it.
    var ejectAfterCataloging: Bool { didSet { UserDefaults.standard.set(ejectAfterCataloging, forKey: Keys.ejectAfterCataloging) } }
    var matchOutputRate: Bool {
        didSet {
            UserDefaults.standard.set(matchOutputRate, forKey: Keys.matchRate)
            player.matchOutputRate = matchOutputRate
            if !matchOutputRate {
                player.outputState = nil
                let matcher = outputMatcher
                Task.detached { matcher.restoreAll() }
            }
        }
    }
    var matchOutputBitDepth: Bool {
        didSet {
            UserDefaults.standard.set(matchOutputBitDepth, forKey: Keys.matchBitDepth)
            player.matchOutputBitDepth = matchOutputBitDepth
        }
    }

    @ObservationIgnored let musicBrainz: MusicBrainzClient
    @ObservationIgnored let coverArt = CoverArtClient()
    /// Editions MusicBrainz doesn't list, and their track lists.
    /// Sends the token from Settings ▸ Discogs while there is one (Discogs refuses requests without it).
    @ObservationIgnored let discogs = DiscogsClient(token: { DiscogsToken.stored })
    @ObservationIgnored let outputMatcher = OutputMatcher()
    @ObservationIgnored let player: Player
    /// Apple Music previews of catalog CDs.
    @ObservationIgnored let previews = PreviewPlayer()
    /// Album pages on Apple Music, for Open in Apple Music on album and copy pages.
    @ObservationIgnored let appleMusic = AppleMusicPages()
    /// Songs in the queue that you have no file of, played from Apple Music.
    @ObservationIgnored private(set) lazy var streams = AppleStreamStore(client: appleMusic.client)
    @ObservationIgnored let scrobbler = Scrobbler(openURL: { NSWorkspace.shared.open($0) })
    /// Spin This: a CD or record playing on your own turntable or CD player, scrobbled to Last.fm.
    @ObservationIgnored private(set) var spins: SpinController!
    @ObservationIgnored let artistInfo = ArtistInfoStore()
    @ObservationIgnored let albumInfo = AlbumInfoStore()
    /// Looks up chart positions when an album's info is updated from its page.
    @ObservationIgnored let chartLookup = ChartLookupStore()
    /// The public library's catalog of music CDs.
    @ObservationIgnored let catalog = LibraryCatalogStore()
    /// Upcoming concerts near home.
    @ObservationIgnored let concerts = ConcertStore()
    /// The Radio DJ (off without a Claude API key).
    @ObservationIgnored let radioDJ = RadioDJStore()
    /// Shopping for new and used CDs.
    @ObservationIgnored let cdShop = CDShopStore()
    /// Albums you're looking for, with their prices.
    @ObservationIgnored let buyList = BuyListStore()
    /// What the CDs and records are worth.
    @ObservationIgnored let values = CollectionValueStore()
    /// Wi-Fi sync to the iPhone app.
    @ObservationIgnored let iPhone = SyncStore()
    /// Sending the physical collection to the user's Discogs collection.
    @ObservationIgnored let discogsSync = DiscogsSyncStore()
    /// A collection imported from Music Collector, and looking its albums up.
    @ObservationIgnored let collectionImport = CollectionImportStore()
    @ObservationIgnored let missingCovers = MissingCoverStore()
    /// The iCloud backup (hidden without an iCloud container).
    @ObservationIgnored let cloud = CloudBackupStore()
    /// Music offloaded from this Mac to the iCloud backup, and getting it back.
    @ObservationIgnored let offload = OffloadStore()
    @ObservationIgnored private var currentPlay: (track: Track, startedAt: Date, tracker: ListenTracker)?
    @ObservationIgnored private var terminationObserver: NSObjectProtocol?
    @ObservationIgnored private(set) var importer: ImportController!
    @ObservationIgnored private(set) var cd: CDController!
    @ObservationIgnored private(set) var rips: RipChecker!
    @ObservationIgnored private(set) var vinyl: VinylController!
    @ObservationIgnored private var keyMonitor: Any?

    init() {
        let defaults = UserDefaults.standard
        // The sandboxed store build reopens a folder the user chose through its bookmark (FolderBookmarks); one it
        // can't reach (no bookmark) fails to open and asks for the folder again (`openLibrary`).
        let storedRoot = defaults.string(forKey: Keys.root)
        let root = storedRoot.map { FolderBookmarks.shared.resolve(path: $0, for: Keys.root) ?? URL(fileURLWithPath: $0, isDirectory: true) }
            ?? LibraryLocation.defaultRoot
        libraryRoot = root
        mbContact = defaults.string(forKey: Keys.contact) ?? ""
        acoustIDKey = KeychainStore.app.migratedString(for: Keys.acoustID, from: defaults, key: Keys.acoustID) ?? ""
        autoMatch = defaults.object(forKey: Keys.autoMatch) == nil ? true : defaults.bool(forKey: Keys.autoMatch)
        musicBrainz = MusicBrainzClient(contact: defaults.string(forKey: Keys.contact) ?? "")
        recentSearches = defaults.stringArray(forKey: Keys.recentSearches) ?? []
        appearance = AppearanceMode.resolve(stored: defaults.string(forKey: AppearanceMode.defaultsKey),
                                            legacyTheme: defaults.string(forKey: AppearanceMode.legacyThemeKey))
        dnaDepth = min(3, max(1, defaults.object(forKey: Keys.dnaDepth) == nil ? 2 : defaults.integer(forKey: Keys.dnaDepth)))
        exportList = defaults.data(forKey: Keys.exportList).flatMap { try? JSONDecoder().decode([ExportItem].self, from: $0) } ?? []
        exportBackupDatabase = defaults.bool(forKey: Keys.exportDatabase)
        exportPlaylistFiles = defaults.object(forKey: Keys.exportPlaylistFiles) == nil ? true : defaults.bool(forKey: Keys.exportPlaylistFiles)
        exportDestination = defaults.string(forKey: Keys.exportDestination).map {
            FolderBookmarks.shared.resolve(path: $0, for: Keys.exportDestination) ?? URL(fileURLWithPath: $0, isDirectory: true)
        }
        ejectAfterRip = defaults.object(forKey: Keys.ejectAfterRip) == nil ? true : defaults.bool(forKey: Keys.ejectAfterRip)
        // Off by default: a CD with no copy in the collection is added as a new one, a switch already on (§4.3).
        askCDOwnership = defaults.bool(forKey: Keys.askCDOwnership)
        ejectAfterCataloging = defaults.object(forKey: Keys.ejectAfterCataloging) == nil ? true
            : defaults.bool(forKey: Keys.ejectAfterCataloging)
        matchOutputRate = defaults.object(forKey: Keys.matchRate) == nil ? true : defaults.bool(forKey: Keys.matchRate)
        matchOutputBitDepth = defaults.object(forKey: Keys.matchBitDepth) == nil ? true : defaults.bool(forKey: Keys.matchBitDepth)
        player = Player(root: root, matcher: outputMatcher)
        player.matchOutputRate = matchOutputRate
        player.matchOutputBitDepth = matchOutputBitDepth
        player.formatProvider = { [unowned self] track in await self.probeAudioFormat(track) }
        let scrobbler = scrobbler
        player.streamURL = { [unowned self] in try await self.streams.sampleURL(for: $0) }
        player.streamCover = { [unowned self] in self.streams.cover(for: $0) }
        player.prefetchStream = { [unowned self] in self.streams.prefetch($0) }
        player.onTrackStart = { [unowned self] track in
            // A 30-second sample isn't a listen: nothing goes to Last.fm or the history (and it has no row there).
            guard !track.isStreamed else { self.finishPlay(); return }
            scrobbler.trackStarted(track)
            self.startPlay(track)
            // Saved now too, so a crash keeps the queue (the position is saved on quit).
            self.savePlayerState()
        }
        player.onProgress = { [unowned self] track, position, playing in
            scrobbler.progress(track, position: position, playing: playing)
            self.advancePlay(track, position: position, playing: playing)
        }
        player.onPlaybackEnded = { [unowned self] in self.finishPlay() }
        player.onWillPlay = { [unowned self] in
            self.previews.stop()
            // Your own music now: the CD or record is over (what counted is scrobbled).
            if self.spins.spin != nil { self.spins.close(); self.showsSpin = false }
        }
        spins = SpinController(scrobbler: scrobbler)
        spins.onWillSpin = { [unowned self] in
            if self.player.isPlaying { self.player.togglePlayPause() }
            self.previews.stop()
        }
        previews.onWillPlay = { [unowned self] in if self.player.isPlaying { self.player.togglePlayPause() } }
        // Plays and likes from the iPhone are in the database now: likes, play counts and Insights follow.
        iPhone.onHistoryChanged = { [unowned self] in
            self.reloadLibrary()
            self.loadPurchases()
            self.historyVersion += 1
        }
        // The sample library is never synced to a phone, backed up or offloaded (exploreSampleLibrary).
        collectionImport.model = self
        missingCovers.model = self
        iPhone.context = { [unowned self] in self.isSampleLibrary ? nil : self.syncContext }
        iPhone.onSynced = { [unowned self] in self.buyList.reload(); self.cdShop.reloadFinds() }
        cloud.context = { [unowned self] in self.isSampleLibrary ? nil : self.database.map { (self.libraryRoot, $0) } }
        cloud.tracks = { [unowned self] in self.tracks(for: $0) }
        cloud.allTracks = { [unowned self] in self.tracks }
        cloud.iPhoneTracks = { [unowned self] in self.iPhone.phones.isEmpty ? [] : self.iPhoneTracks() }
        cloud.applyRequests = { [unowned self] phoneID, requests, sent in self.iPhone.applyCloudRequests(requests, phoneID: phoneID, sent: sent) }
        cloud.onPhoneChanges = { [unowned self] in self.iPhone.onHistoryChanged() }
        cloud.identity = { [unowned self] in
            CloudBackupIdentity(macID: self.iPhone.identity.deviceID, macName: self.iPhone.identity.deviceName, appVersion: AppInfo.version)
        }
        SidebarReclick.install { [weak self] in self?.sidebarReselected() }
        cloud.onPublished = { [unowned self] in self.offload.runAutomatically() }
        cloud.onMoved = { [unowned self] in self.databaseRestored() }
        offload.context = { [unowned self] in self.isSampleLibrary ? nil : self.database.map { (self.libraryRoot, $0) } }
        offload.tracks = { [unowned self] in self.tracks(for: $0) }
        offload.allTracks = { [unowned self] in self.tracks }
        offload.lastPlayed = { [unowned self] in self.playTotals.compactMapValues(\.lastPlayed) }
        offload.playing = { [unowned self] in Set(self.player.currentTrack.map { [$0.id] } ?? []) }
        offload.queued = { [unowned self] in Set(self.player.queue.entries.map(\.track.id)) }
        offload.backupStore = { [unowned self] in await self.cloud.backupStore() }
        offload.backsUpMusic = { [unowned self] in self.cloud.scope.includesMusic }
        offload.onChanged = { [unowned self] in
            self.reloadLibrary()
            self.cloud.filesChanged()
        }
        let offload = offload
        player.isOffloaded = { offload.isOffloaded($0) }
        player.download = { track in (try? await offload.ensureLocal([track])) != nil }
        player.prefetch = { offload.prefetch($0) }
        radioDJ.location = { [unowned self] in self.radioDJLocation }
        iPhone.startListening()
        artistInfo.onAutoSyncEnabled = { [unowned self] in self.syncArtistInfo() }
        artistInfo.onDrained = { [unowned self] in self.syncAlbumInfo() }
        catalog.makeEnricher = { [unowned self] client in
            CatalogEnricher(catalog: { path in try await client.get(path, priority: .background) }, musicBrainz: self.musicBrainz, info: self.artistFetcher)
        }
        cdShop.musicBrainz = musicBrainz
        cdShop.discogsAccount = { [unowned self] in self.discogsSync.account }
        cdShop.onPriceGuide = { [unowned self] guide in self.buyList.noteGuide(guide) }
        buyList.database = { [unowned self] in self.database }
        cdShop.database = { [unowned self] in self.database }
        buyList.onChanged = { [unowned self] in self.catalog.wanted = $0 }
        buyList.guides = { [unowned self] in self.cdShop.priceGuides() }
        values.database = { [unowned self] in self.database }
        values.priceGuides = { [unowned self] in self.cdShop.priceGuides() }
        values.collection = { [unowned self] in self.collection }
        importer = ImportController(model: self)
        cd = CDController(model: self)
        rips = RipChecker(model: self)
        vinyl = VinylController(model: self)
        let matcher = outputMatcher
        terminationObserver = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.finishPlay()
                self?.savePlayerState()
                self?.vinyl.finish()
                self?.exportHandedOverSettings()
            }
            matcher.restoreAll()
        }
        applyAppearance()
        openLibrary()
        restorePlayerState()
        // Keep a downloaded library catalog current (it's only downloaded once Library CDs has been opened).
        if !catalog.downloadDates.isEmpty { catalog.downloadCatalogs() }
        installSpaceBarMonitor()
        cd.start()
        cloud.start()
    }

    // MARK: Appearance

    /// Every window, menu and sheet follows the chosen mode; System clears the override.
    func applyAppearance() {
        switch appearance {
        case .dark: NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        case .light: NSApplication.shared.appearance = NSAppearance(named: .aqua)
        case .system: NSApplication.shared.appearance = nil
        }
    }

    /// AppKit draws list selections, focus rings and text highlights in the system accent, which SwiftUI's tint
    /// doesn't reach. The app's own accent is brass (`AppColor.accent`, applied as the tint), and a brass selection
    /// can't hold the white type AppKit puts on it, so AppKit's accent is graphite for this app: selected sidebar rows
    /// are a quiet grey, as on a record shop's dark shelves. Set in the argument domain, so nothing is saved and the
    /// user's own accent is untouched everywhere else.
    static func useNeutralSystemAccent() {
        let defaults = UserDefaults.standard
        var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments["AppleAccentColor"] = -1
        arguments["AppleHighlightColor"] = "0.847059 0.847059 0.862745 Graphite"
        defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }

    // MARK: Tools

    var ffmpegAvailable: Bool { tools.ffmpeg != nil && tools.ffprobe != nil }
    var acoustID: AcoustIDClient? { AcoustIDClient(apiKey: acoustIDKey, tools: tools) }
    func refreshTools() { tools = ToolLocator() }

    private func applyContact() {
        let contact = mbContact
        Task { await musicBrainz.setContact(contact) }
    }

    // MARK: Library

    var importService: ImportService? {
        database.map { ImportService(root: libraryRoot, database: $0, tools: tools) }
    }

    private func openLibrary() {
        do {
            database = try LibraryLocation.openDatabase(root: libraryRoot)
            player.root = libraryRoot
            artistInfo.open(database: database, root: libraryRoot)
            albumInfo.open(database: database)
            chartLookup.cancel()
            albumInfo.onFetched = { [weak self] in self?.rebuildCollection() }
            catalog.open(database: database)
            reloadLibrary()
            missingCovers.cancel()
            collectionImport.open(isSampleLibrary ? nil : database)
            vinyl?.libraryOpened()
            exportHandedOverSettings()
            Task { await backfillAudioFormats() }
        } catch {
            database = nil
            if AppSandbox.isActive, !FileManager.default.isReadableFile(atPath: libraryRoot.path) {
                errorMessage = "Music Library needs your permission to open the library folder \(libraryRoot.path). "
                    + "Choose it again in Settings ▸ General (Library folder: Change…)."
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    func probeAudioFormat(_ track: Track) async -> AudioFormat? {
        guard let db = database, tools.ffprobe != nil else { return nil }
        guard let url = track.resolvedFileURL(root: libraryRoot),
              let info = try? await TagReader(tools: tools).read(url), let audio = info.audio else { return nil }
        try? db.updateAudioFormat(id: track.id, audio)
        return audio
    }

    private func backfillAudioFormats() async {
        guard let db = database, tools.ffprobe != nil, let missing = try? db.tracksMissingAudioFormat(), !missing.isEmpty else { return }
        let root = libraryRoot
        let reader = TagReader(tools: tools)
        var updated = false
        for track in missing {
            guard database === db else { return }
            if let url = track.resolvedFileURL(root: root), let info = try? await reader.read(url), let audio = info.audio {
                try? db.updateAudioFormat(id: track.id, audio)
                updated = true
            }
        }
        if updated, database === db { reloadLibrary() }
    }

    func setLibraryRoot(_ url: URL) {
        player.stop()
        artistInfo.cancel()
        albumInfo.cancel()
        chartLookup.cancel()
        libraryRoot = url
        UserDefaults.standard.set(url.path, forKey: Keys.root)
        FolderBookmarks.shared.save(url, for: Keys.root)
        // A library folder the store build could only reach once the user chose it may hold the download's settings.
        if AppSandbox.isActive, !SampleLibraryCopy.isSample(url), SettingsHandoff.importIfNeeded(from: url) > 0 {
            UserDefaults.standard.set(url.path, forKey: Keys.root)
            errorMessage = "Your settings from the Music Library download were brought over from this folder. "
                + "Quit and reopen Music Library to use them."
        }
        database = nil
        tracks = []; albums = []; artists = []; playlists = []; smartPlaylists = []; likedDates = [:]; totalTracks = 0
        playTotals = [:]; artistPlayTotals = [:]; albumPlayTotals = [:]; albumAddedDates = [:]
        index = .empty; searchResults = SearchResults(); stats = nil; statsVersion = -1
        listening = nil; listeningRequest = nil; weekListening = nil; weekListeningRequest = nil
        trackPurchases = [:]
        offload.load(nil, root: url)
        collection = .empty; collectionIndex = .empty; charts = nil; chartLibraryVersion = nil; collectionStats = nil; collectionStatsRequest = nil; collectionLoaded = false
        buyList.stopRefreshing(); values.stop()
        buyList.reload(); values.reload(); cdShop.reloadFinds()
        unsettledItems = [:]; searchItems = []; searchLabelHits = []; collectionVersion += 1
        openLibrary()
    }

    func reloadLibrary() {
        guard let db = database else { return }
        do {
            let previous = tracks
            filedSongs = nil
            tracks = try db.fetchAllTracks()
            rekeyRetaggedAlbums(from: previous, to: tracks)
            albums = try db.albums()
            artists = try db.artists()
            playlists = try db.playlists()
            smartPlaylists = try db.smartPlaylists()
            likedDates = try db.likedTrackDates()
            ripChecks = try db.ripChecks()
            playTotals = try db.playTotals()
            totalTracks = tracks.count
            trackByID = Dictionary(tracks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            recomputeGroupTotals()
            loadPurchases()
            offload.load(db, root: libraryRoot)
            offload.dropMissing()
            // A sync or the iCloud inbox may have brought the phone's Buy List changes.
            buyList.reload()
            values.reload()
            cdShop.reloadFinds()
            iPhone.dropMissing()
            // What the iPhone gets depends on the collection, so not before it's built.
            if collectionLoaded { cloud.dropMissing() }
        } catch {
            errorMessage = error.localizedDescription
        }
        rebuildIndex()
    }

    /// Rebuilds the search index, Music DNA and the collection (after linking its items to the library as it is now:
    /// `CollectionLinker`) in the background.
    private func rebuildIndex() {
        indexGeneration += 1
        let generation = indexGeneration
        indexIsCurrent = false
        let all = tracks
        let root = libraryRoot
        let smart = smartPlaylists
        let albumList = albums
        let collectionRequest = startCollectionRebuild()
        Task.detached(priority: .userInitiated) {
            let covers = CoverLookup(root: root)
            let index = SearchIndex(tracks: all, hasCover: covers.hasCover)
            let ownership = Self.catalogOwnership(albums: albumList, tracks: all)
            var built: (collection: MusicCollection, index: CollectionIndex)?
            if var request = collectionRequest {
                let read = request.read.items
                let changes = CollectionLinker.changes(items: read, tracks: all)
                if !changes.isEmpty, let linked = await MainActor.run(body: { [weak self] in
                    self?.applyLinkerChanges(changes, readAt: read)
                }) {
                    request.read = linked
                }
                built = Self.buildCollection(request, tracks: all, index: index)
            }
            let current = built
            // Music DNA spans both collections: CDs and records with no digital copy add their releases' people.
            let graph = CollaborationGraph(tracks: all, physical: Self.physicalSongs(built?.collection, infos: collectionRequest?.infos))
            let counts = Dictionary(uniqueKeysWithValues: smart.map { p in
                (p.id, current.map { LibrarySearch.tracks(matching: p.query, index: index, collectionIndex: $0.index, collection: $0.collection) }?.count
                    ?? index.tracks(matching: SearchQuery.parse(p.query)).count)
            })
            await MainActor.run { [weak self] in
                guard let self, self.indexGeneration == generation else { return }
                self.index = index
                self.indexIsCurrent = true
                self.collaborations = graph
                self.catalog.ownership = ownership
                self.smartPlaylistCounts = counts
                self.libraryVersion += 1
                if let current, let request = collectionRequest, request.generation == self.collectionGeneration {
                    self.infoSyncedKeys = nil
                    self.setCollection(current, settling: request.unsettled)
                } else {
                    self.runSearch()
                    self.syncArtistInfo()
                }
            }
        }
    }

    /// Library albums by title and artist, and by the MusicBrainz release group their tracks are tagged with.
    nonisolated static func catalogOwnership(albums: [AlbumSummary], tracks: [Track]) -> CatalogOwnership {
        let byKey = Dictionary(albums.map { (SearchIndex.albumKey(album: $0.album, artist: $0.artist), $0) }, uniquingKeysWith: { a, _ in a })
        var releaseGroups: [String: AlbumSummary] = [:]
        for t in tracks {
            let rg = t.metadata.extended.mbReleaseGroupId
            guard !rg.isEmpty, releaseGroups[rg] == nil,
                  let album = byKey[SearchIndex.albumKey(album: t.album, artist: t.effectiveAlbumArtist)] else { continue }
            releaseGroups[rg] = album
        }
        return CatalogOwnership(albums: albums, releaseGroups: releaseGroups)
    }

    // MARK: Player state

    /// The play queue and position at the last quit, for the library it belongs to.
    private struct SavedPlayerState: Codable {
        var libraryRoot: String
        var queue: PlayQueue.Snapshot
    }

    static var playerStateURL: URL {
        AppCopy.supportFolder.appendingPathComponent("player-state.json")
    }

    func savePlayerState() {
        let url = Self.playerStateURL
        guard let queue = player.snapshot else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(SavedPlayerState(libraryRoot: libraryRoot.path, queue: queue)).write(to: url, options: .atomic)
        } catch {
            // Not worth interrupting anything for; the queue just won't come back.
        }
    }

    /// Puts back the queue saved at the last quit, paused at the same spot in the same song.
    private func restorePlayerState() {
        guard let data = try? Data(contentsOf: Self.playerStateURL),
              let saved = try? JSONDecoder().decode(SavedPlayerState.self, from: data),
              saved.libraryRoot == libraryRoot.path else { return }
        player.restore(saved.queue) { trackByID[$0] }
    }

    // MARK: Listening history

    private func startPlay(_ track: Track) {
        finishPlay()
        currentPlay = (track, Date(), ListenTracker(duration: track.duration))
    }

    private func advancePlay(_ track: Track, position: Double, playing: Bool) {
        guard currentPlay?.track.id == track.id else { return }
        _ = currentPlay?.tracker.advance(to: position, playing: playing)
    }

    /// Saves the play in progress, if any listening happened.
    func finishPlay() {
        guard let play = currentPlay else { return }
        currentPlay = nil
        let listened = play.tracker.listened
        guard listened >= 1, let db = database else { return }
        let counted = play.tracker.hasScrobbled
        do {
            try db.recordPlay(trackId: play.track.id, startedAt: play.startedAt, listened: listened, counted: counted)
        } catch {
            return  // e.g. the track was removed meanwhile
        }
        let delta = PlayTotal(plays: counted ? 1 : 0, listened: listened, lastPlayed: play.startedAt)
        playTotals[play.track.id] = (playTotals[play.track.id] ?? PlayTotal()) + delta
        let key = ArtistInfoStore.key(play.track.effectiveAlbumArtist)
        artistPlayTotals[key] = (artistPlayTotals[key] ?? PlayTotal()) + delta
        let albumKey = SearchIndex.albumKey(album: play.track.album, artist: play.track.effectiveAlbumArtist)
        albumPlayTotals[albumKey] = (albumPlayTotals[albumKey] ?? PlayTotal()) + delta
        historyVersion += 1
    }

    /// Per-artist and per-album aggregates of the library and its listening history.
    private func recomputeGroupTotals() {
        var artists: [String: PlayTotal] = [:], albums: [String: PlayTotal] = [:]
        var added: [String: Date] = [:]
        for t in tracks {
            let albumKey = SearchIndex.albumKey(album: t.album, artist: t.effectiveAlbumArtist)
            added[albumKey] = max(added[albumKey] ?? t.addedAt, t.addedAt)
            guard let p = playTotals[t.id] else { continue }
            let key = ArtistInfoStore.key(t.effectiveAlbumArtist)
            artists[key] = (artists[key] ?? PlayTotal()) + p
            albums[albumKey] = (albums[albumKey] ?? PlayTotal()) + p
        }
        artistPlayTotals = artists
        albumPlayTotals = albums
        albumAddedDates = added
    }

    // MARK: Artists

    func tracks(ofArtist name: String) -> [Track] {
        let key = ArtistInfoStore.key(name)
        return tracks.filter { ArtistInfoStore.key($0.effectiveAlbumArtist) == key }
    }

    func albums(forArtist name: String) -> [AlbumSummary] {
        (try? database?.albums(artist: name)) ?? []
    }

    /// MusicBrainz artist IDs from an artist's tags, most common first.
    private func taggedArtistIds(_ tracks: [Track]) -> [String] {
        var counts: [String: Int] = [:]
        for t in tracks {
            let x = t.metadata.extended
            for id in (x.mbAlbumArtistIds.isEmpty ? x.mbArtistIds : x.mbAlbumArtistIds) { counts[id, default: 0] += 1 }
        }
        return counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }

    private var artistFetcher: InfoFetcher {
        let lastfm = scrobbler.hasCredentials ? LastFMClient(apiKey: scrobbler.apiKey, secret: scrobbler.sharedSecret) : nil
        return InfoFetcher(musicBrainz: musicBrainz, discogs: discogs, lastfm: lastfm, lastfmUser: scrobbler.session?.username)
    }

    private func artistRequests(_ names: [String]) -> [(name: String, ids: [String])] {
        var byKey: [String: [Track]] = [:]
        for t in tracks { byKey[ArtistInfoStore.key(t.effectiveAlbumArtist), default: []].append(t) }
        return names.map { ($0, taggedArtistIds(byKey[ArtistInfoStore.key($0)] ?? [])) }
    }

    /// Fetches info for artists and albums that don't have it yet (when automatic downloads are on), including the
    /// collection's: artists and albums you own without songs in the library.
    func syncArtistInfo() {
        // Pictures come from Deezer, so they don't wait for an import's lookups on MusicBrainz.
        if artistInfo.autoSync, database != nil { artistInfo.syncPictures(artistNames) }
        guard artistInfo.autoSync, database != nil, !collectionImport.isLookingUp else { return }
        artistInfo.syncMissing(artistRequests(artistNames), fetcher: artistFetcher)
        // They share MusicBrainz's one request a second, and pictures are missed more than reviews: artists go first.
        if artistInfo.remaining == 0 { syncAlbumInfo() }
    }

    private func syncAlbumInfo() {
        guard artistInfo.autoSync, database != nil, !collectionImport.isLookingUp else { return }
        let keys = Set(albums.map(AlbumInfoStore.key))
        var itemRequests: [AlbumInfoStore.Request] = []
        var seen = keys
        for item in collection.items where item.origin == .stored && seen.insert(item.albumKey).inserted {
            itemRequests.append(albumRequest(for: item))
        }
        albumInfo.syncMissing(albums.map(albumRequest) + itemRequests, fetcher: artistFetcher)
    }

    /// The library's artists, then the collection's (trackless items included), once each.
    private var artistNames: [String] {
        var seen = Set<String>()
        return (artists.map(\.name) + collection.artists).filter { seen.insert(ArtistInfoStore.key($0)).inserted }
    }

    // MARK: Albums

    func tracks(of album: AlbumSummary) -> [Track] { tracks(ofAlbumKey: AlbumInfoStore.key(album)) }

    func tracks(ofAlbumKey key: String) -> [Track] { tracksByAlbumKey[key] ?? [] }

    /// The release and release group most of the album's tracks were matched to.
    private func albumRequest(_ album: AlbumSummary) -> AlbumInfoStore.Request {
        let ts = tracks(of: album)
        func mostCommon(_ values: [String?]) -> String? {
            let counts = values.compactMap { $0 }.filter { !$0.isEmpty }.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
            return counts.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }?.key
        }
        // Songs not matched on MusicBrainz go by the release of a copy you own (on MusicBrainz, else on Discogs).
        let key = AlbumInfoStore.key(album)
        let copies = collection.copies(albumKey: key).filter { $0.origin == .stored }
        let copy = copies.first { $0.releaseID != nil || $0.releaseGroupID != nil }
        return AlbumInfoStore.Request(key: key, title: album.album, artist: album.artist,
                                      releaseGroupId: mostCommon(ts.map { $0.metadata.extended.mbReleaseGroupId }) ?? copy?.releaseGroupID,
                                      releaseId: mostCommon(ts.map(\.metadata.mbReleaseId)) ?? copy?.releaseID,
                                      discogsReleaseId: copies.lazy.compactMap(\.discogsReleaseID).first)
    }

    /// The album info request for an item: its library album's, or for an item without songs, its own release.
    private func albumRequest(for item: CollectionItem) -> AlbumInfoStore.Request {
        if !collection.libraryTracks(item).isEmpty, let album = album(forKey: item.albumKey) { return albumRequest(album) }
        return AlbumInfoStore.Request(key: item.albumKey, title: item.album, artist: item.artist,
                                      releaseGroupId: item.releaseGroupID, releaseId: item.releaseID,
                                      discogsReleaseId: item.discogsReleaseID)
    }

    // MARK: Spin This

    /// Spin This is offered for a CD or record while Last.fm takes scrobbles, except in the sample library and for a
    /// record being digitized (Digitize Vinyl scrobbles what it records).
    func canSpin(_ item: CollectionItem) -> Bool {
        guard !isSampleLibrary, spins.isAvailable, item.medium == .cd || item.medium == .vinyl else { return false }
        return !(vinyl.isBusy && vinyl.session?.itemID == item.id)
    }

    /// The copy's tracks as the item page lists them: its library songs merged into the release's track list.
    func spinAlbum(for item: CollectionItem) -> SpinAlbum? {
        SpinAlbum.make(item: item, rows: AlbumTracklist.merge(library: collection.libraryTracks(item),
                                                              tracklist: albumInfo.infos[item.albumKey]?.tracklist ?? []))
    }

    /// Spin This…: the spin's popover when this copy is already spinning, else the start sheet.
    func spin(_ item: CollectionItem) {
        if spins.isSpinning(itemID: item.id) { showsSpin = true } else { collectionSheet = .spin(itemID: item.id) }
    }

    /// Fetches info (track list, genres, reviews) for an item being viewed, if it isn't cached (and downloads are on).
    func ensureAlbumInfo(for item: CollectionItem) {
        guard artistInfo.autoSync, !item.album.isEmpty else { return }
        albumInfo.ensure(albumRequest(for: item), fetcher: artistFetcher)
    }

    func refreshAlbumInfo(for item: CollectionItem) {
        albumInfo.refresh([albumRequest(for: item)], fetcher: artistFetcher)
    }

    /// Update Album Info on an item's page: its info, then where its songs charted.
    func updateFromPage(_ item: CollectionItem) {
        refreshAlbumInfo(for: item)
        chartLookup.lookUp(item, model: self)
    }

    /// The same on an album's page, whose chart positions are filed on a copy in the collection, if there is one.
    func updateFromPage(_ album: AlbumSummary) {
        refreshAlbumInfo(album)
        if let copy = chartCopy(of: album) { chartLookup.lookUp(copy, model: self) }
    }

    /// The copy an album page shows chart positions from: the one whose songs have something filed, else the first that
    /// can take it.
    func chartCopy(of album: AlbumSummary) -> CollectionItem? {
        let copies = collection.copies(albumKey: AlbumInfoStore.key(album)).filter(\.isEditable)
        return copies.first { collection.filedSongs[$0.id] != nil } ?? copies.first
    }

    /// A copy's track list, and its songs as they're filed now (`collection` may still be rebuilding).
    func chartRows(_ item: CollectionItem) -> (rows: [AlbumTracklist.Row], filed: [CollectionSong]) {
        let filed = (try? database?.collectionSongs(itemID: item.id)) ?? collection.filedSongs[item.id] ?? []
        return (AlbumTracklist.merge(library: collection.libraryTracks(item), tracklist: albumInfo.infos[item.albumKey]?.tracklist ?? []), filed)
    }

    /// After adding a copy: its album info downloaded again (when downloads are on), so its track list comes from the
    /// edition just picked rather than from info cached for the same title before.
    func updateAlbumInfo(forAdded item: CollectionItem) {
        guard artistInfo.autoSync, !item.album.isEmpty else { return }
        refreshAlbumInfo(for: item)
    }

    /// Fetches info for an album being viewed, if it isn't cached (and downloads are on).
    func ensureAlbumInfo(_ album: AlbumSummary) {
        guard artistInfo.autoSync, !album.album.isEmpty else { return }
        albumInfo.ensure(albumRequest(album), fetcher: artistFetcher)
    }

    func refreshAlbumInfo(_ album: AlbumSummary) {
        albumInfo.refresh([albumRequest(album)], fetcher: artistFetcher)
    }

    /// Gives the album a new cover (JPEG): its `cover.jpg` and, with `embed`, the art inside its files. The CDs and
    /// records its songs came from show it too: one with a cover of its own drops it (the file is removed once saved).
    /// A copy whose music came from elsewhere keeps its own art.
    func replaceCover(of album: AlbumSummary, with jpeg: Data, embed: Bool,
                      progress: @escaping @Sendable (Int, Int) -> Void) async throws -> AlbumCoverWriter.Result {
        let writer = AlbumCoverWriter(root: libraryRoot, tools: tools)
        let albumTracks = tracks(of: album)
        // The art goes inside the files, so offloaded ones come back first.
        if embed { try await offload.ensureLocal(albumTracks) }
        defer {
            coverRevision += 1
            cloud.filesChanged()
            player.reloadCover()
            reloadLibrary()
        }
        let result = try await Task.detached(priority: .userInitiated) {
            try await writer.apply(jpeg, to: albumTracks, embed: embed, progress: progress)
        }.value
        for item in collection.copies(albumKey: AlbumInfoStore.key(album)) where item.coverFile != nil && item.isEditable {
            switch collection.digitalState(item) {
            case .digitized, .partial: changeItem(id: item.id) { $0.coverFile = nil }
            case .otherCopy, .none, .missing: break
            }
        }
        return result
    }

    func album(forKey key: String) -> AlbumSummary? {
        albums.first { AlbumInfoStore.key($0) == key }
    }

    // MARK: Collection

    /// The item with this id, including one saved or removed a moment ago (before `collection` is rebuilt).
    func item(id: String) -> CollectionItem? {
        if let recent = unsettledItems[id] { return recent }
        return collection.item(id: id)
    }

    /// The number to suggest for the next label in a series, past every saved item (including ones saved a moment
    /// ago) and `pending` ones not saved yet.
    func nextNumber(in series: StickerSeries, pending: [Int] = []) -> Int {
        let recent = unsettledItems.values.compactMap { $0?.sticker?.series == series ? $0?.stickerNumber : nil }
        return collection.nextNumber(in: series, pending: pending + recent)
    }

    /// Another item with this label (not the one with id `excluding`), if any: saving it twice is refused (D7).
    func itemLabeled(_ sticker: Sticker, excluding id: String?) -> CollectionItem? {
        if let recent = unsettledItems.values.lazy.compactMap({ $0 }).first(where: { $0.sticker == sticker && $0.id != id }) {
            return recent
        }
        return collection.items(at: sticker).first { $0.id != id && unsettledItems[$0.id] == nil }
    }

    /// Saves an item (new or changed). Pass a copy of what `item(id:)` returns just now, changed only where the user
    /// changed it: every field is written as given. With `cover` (JPEG), the item gets a new cover of its own; the
    /// file it had is removed once the row is saved. Returns the item as saved, or nil (with the error shown).
    @discardableResult
    func saveItem(_ item: CollectionItem, cover jpeg: Data? = nil) -> CollectionItem? {
        guard let db = database else { return nil }
        var item = item
        let previousCover = self.item(id: item.id)?.coverFile
        var newCover: String?
        if let jpeg {
            do {
                newCover = try CollectionCovers.write(jpeg, itemID: item.id, root: libraryRoot)
                item.coverFile = newCover
            } catch {
                errorMessage = error.localizedDescription
                return nil
            }
        }
        let now = Date()
        do {
            try db.saveCollectionItem(item, at: now)
        } catch {
            if let newCover { removeCoverFile(newCover) }
            errorMessage = error.localizedDescription
            return nil
        }
        if let previousCover, previousCover != item.coverFile { removeCoverFile(previousCover) }
        item.updatedAt = now
        unsettledItems[item.id] = item
        rebuildCollection()
        return item
    }

    /// Saves several items at once (Add Library Albums…), in one transaction: all or none.
    @discardableResult
    func saveItems(_ items: [CollectionItem]) -> Bool {
        guard let db = database, !items.isEmpty else { return false }
        let now = Date()
        do {
            try db.saveCollectionItems(items, at: now)
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
        for var item in items {
            item.updatedAt = now
            unsettledItems[item.id] = item
        }
        rebuildCollection()
        return true
    }

    /// Items were added or renamed in the database, not one by one: everything about the collection is read again.
    func collectionImported() {
        filedSongs = nil
        albumInfo.reloadCached()
        rebuildCollection()
    }

    /// Imported items as saved after they were looked up.
    func importedItemsChanged(_ items: [CollectionItem]) {
        guard !items.isEmpty else { return }
        for item in items {
            if let old = self.item(id: item.id)?.albumKey, old != item.albumKey { albumInfo.rename(old, to: item.albumKey) }
            unsettledItems[item.id] = item
        }
        rebuildCollection()
    }

    /// Removes an item from the collection (the user asked to), with its own cover file. Its album's songs stay.
    func deleteItem(id: String) {
        guard let db = database else { return }
        let cover = item(id: id)?.coverFile
        do {
            try db.deleteCollectionItem(id: id)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        if let cover { removeCoverFile(cover) }
        unsettledItems[id] = .some(nil)
        rebuildCollection()
    }

    /// An item's own cover file, else its linked album's cover.jpg (when that album has songs).
    func coverURL(for item: CollectionItem) -> URL? {
        if let file = item.coverFile, let url = CollectionCovers.url(file, root: libraryRoot),
           FileManager.default.fileExists(atPath: url.path) { return url }
        var linked = item
        linked.coverFile = nil
        return collection.coverPath(linked).flatMap { LibraryPath.resolve($0, in: libraryRoot) }
    }

    /// How a library album's cover shows the copies you own.
    func copyMark(for album: AlbumSummary) -> CopyMark { collection.mark(albumKey: AlbumInfoStore.key(album)) }

    /// Opens an item's page on top of whatever is showing.
    /// The Buy List album to open on its page (set by `showBuyList`).
    var buyListFocus: String?

    /// Shows the Buy List, opened on an album when one is given.
    func showBuyList(_ id: String? = nil) {
        nowPlayingExpanded = false
        if !searchText.isEmpty { searchText = "" }
        sidebar = .buyList
        navigationPath = NavigationPath()
        buyListFocus = id
    }

    func showItem(id: String) {
        nowPlayingExpanded = false
        navigationPath.append(CollectionItemRoute(id: id))
    }

    /// Opens the Shelf (or one of its scopes) filtered by `query`, in the collection query language.
    func showShelf(query: String = "", scope: CollectionScope = .all) {
        var scope = scope
        // Downloads aren't on the Shelf: a filter that finds only downloads (an Insights row, say) opens Downloads.
        if scope == .all, !query.isEmpty {
            let found = collectionIndex.search(query)
            if !found.isEmpty, !found.contains(where: { $0.medium.isPhysical }) { scope = .downloads }
        }
        nowPlayingExpanded = false
        if !searchText.isEmpty { searchText = "" }
        if sidebar != .collection(scope) { sidebar = .collection(scope) }
        navigationPath = NavigationPath()
        shelfQuery = query
    }

    /// Add to Collection… (⇧⌘N), optionally for a medium and prefilled (e.g. from a catalog or shop listing).
    func addToCollection(medium: CollectionMedium? = nil, prefill: CollectionPrefill? = nil) {
        presentCollectionSheet(.add(medium: medium, prefill: prefill))
    }

    /// Find by Label (⌘L), optionally opened on a label.
    func findByLabel(_ sticker: Sticker? = nil) { presentCollectionSheet(.findByLabel(sticker)) }

    /// Add Library Albums…
    func addLibraryAlbums() { presentCollectionSheet(.addLibraryAlbums) }

    /// Sync to Discogs…
    func syncToDiscogs() { presentCollectionSheet(.discogsSync) }

    /// Import from Music Collector…
    func importCollection() { presentCollectionSheet(.importCollection) }

    /// Opens Import from Music Collector… on a file (dropped on the window, or opened with the app).
    func importCollection(from file: URL) {
        guard !isShowingSheet else { return }
        collectionImport.read(file)
        importCollection()
    }

    /// Restore from iCloud… (File menu, Settings ▸ iCloud).
    func restoreFromICloud() { showsCloudRestore = true }

    /// After the open library's database was restored in place: everything is read again (songs may have other ids,
    /// so the player stops), and the next backup holds the restored library.
    func databaseRestored() {
        player.stop()
        reloadLibrary()
        historyVersion += 1
        coverRevision += 1
        cloud.filesChanged()
    }

    /// A sheet is showing in a window (a collection sheet, the smart playlist editor, an export, or a page's own
    /// sheet): the collection's menu commands do nothing then, rather than replace it and lose what's entered.
    var isShowingSheet: Bool {
        collectionSheet != nil || smartPlaylistDraft != nil || exportState != nil
            || NSApp.windows.contains { $0.attachedSheet != nil }
    }

    private func presentCollectionSheet(_ sheet: CollectionSheet) {
        guard !isShowingSheet else { return }
        collectionSheet = sheet
    }

    /// Changes one stored item as it is saved now (not as some view last saw it), so only what `change` sets is
    /// written. Nothing happens for an item that's gone, read-only, or unchanged. Returns the item as saved.
    @discardableResult
    func changeItem(id: String, cover jpeg: Data? = nil, _ change: (inout CollectionItem) -> Void) -> CollectionItem? {
        guard let current = item(id: id), current.isEditable else { return nil }
        var item = current
        change(&item)
        guard item != current || jpeg != nil else { return current }
        return saveItem(item, cover: jpeg)
    }

    /// Saves where a song on an item charted and its note. `song` is the one filed for it, or a new one made from the
    /// track list.
    func saveSong(_ song: CollectionSong, itemID: String) {
        guard let db = database else { return }
        do {
            var songs = try db.collectionSongs(itemID: itemID)
            if let i = songs.firstIndex(where: { $0.disc == song.disc && $0.number == song.number && $0.title == song.title }) {
                songs[i] = song
            } else {
                songs.append(song)
            }
            saveSongs(songs, itemID: itemID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Replaces the songs filed for an item.
    func saveSongs(_ songs: [CollectionSong], itemID: String) {
        guard let db = database, item(id: itemID)?.isEditable == true else { return }
        do {
            try db.saveCollectionSongs(songs, itemID: itemID)
            // A rebuild that hasn't read them yet will find this in the database.
            filedSongs?[itemID] = songs.isEmpty ? nil : songs
            rebuildCollection()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Asks before removing an item (`collectionRemovalConfirmation`).
    func confirmItemRemoval(_ item: CollectionItem) {
        guard item.isEditable else { return }
        pendingItemRemoval = item
    }

    /// The library album an item's digital copy is, when its album key has songs.
    func linkedAlbum(for item: CollectionItem) -> AlbumSummary? {
        collection.libraryTracks(item).isEmpty ? nil : album(forKey: item.albumKey)
    }

    /// Plays an item's songs in album order (or shuffled).
    func play(item: CollectionItem, shuffled: Bool = false) {
        let songs = collection.libraryTracks(item)
        guard !songs.isEmpty else { return }
        player.play(queue: shuffled ? songs.shuffled() : songs, startAt: 0, source: item.album)
    }

    /// The disc in a drive that is this CD (by release, barcode or album key), if any.
    func discInDrive(for item: CollectionItem) -> CDDisc? {
        guard item.medium == .cd else { return nil }
        return cd.discs.first { disc in
            guard let release = disc.release else { return false }
            if let id = item.releaseID { return release.id == id }
            if let code = item.barcode, !release.barcode.isEmpty {
                return release.barcode.filter(\.isNumber).drop { $0 == "0" } == code.drop { $0 == "0" }
            }
            return disc.albumKey == item.albumKey
        }
    }

    /// The album key an item can be unlinked to: its own title and artist's, unless songs are under that key too
    /// (then it can only be linked to another album).
    func unlinkedKey(for item: CollectionItem) -> String? {
        let own = SearchIndex.albumKey(album: item.album, artist: item.artist)
        return tracks(ofAlbumKey: own).isEmpty ? own : nil
    }

    /// Whether Unlink can do anything: the item is linked, and its link can be dropped (see `unlink`).
    func canUnlink(_ item: CollectionItem) -> Bool {
        guard item.isEditable else { return false }
        if collection.libraryTracks(item).isEmpty { return item.digitalSource != nil }
        return unlinkedKey(for: item) != nil
    }

    /// Unlinks an item from its digital copy. A copy that left the library just stops being linked (a rip under the
    /// same key links it again); one whose songs are there moves to its own title and artist's key, since songs under
    /// its key are always its digital copy. The item's other details stay.
    func unlink(itemID: String) {
        guard let item = item(id: itemID), canUnlink(item) else { return }
        let key = collection.libraryTracks(item).isEmpty ? item.albumKey : unlinkedKey(for: item)
        guard let key else { return }
        changeItem(id: itemID) {
            $0.albumKey = key
            $0.digitalSource = nil
        }
    }

    /// Opens an artist's page, also for an artist you only have items by.
    func showArtist(named name: String) {
        nowPlayingExpanded = false
        if let artist = artistSummary(named: name) {
            navigationPath.append(artist)
        } else {
            navigationPath.append(ArtistRoute(name: name))
        }
    }

    /// Adds a copy of a library album you own (linked to it) with the next label in its series. Returns it as saved.
    @discardableResult
    func addCopy(of album: AlbumSummary, medium: CollectionMedium) -> CollectionItem? {
        let number = medium.series.map { nextNumber(in: $0) }
        let item = CollectionDraft.item(album: album, tracks: tracks(of: album), medium: medium, sticker: number)
        return saveItem(item)
    }

    /// The item the Import page's files are the digital copy of, preset by Import a Transfer… on an item's page.
    var importLinkItemID: String?

    /// Import Files… / Import a Transfer… for an item: chooses the files (or a folder of them), then matches each to a
    /// track of the item's release in `MatchedFileImportSheet` before importing them as its digital copy.
    func importFiles(for item: CollectionItem) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.audio, .folder]
        panel.prompt = "Choose"
        panel.message = "Choose the files or the folder with \(item.album.isEmpty ? "this copy" : "“\(item.album)”")'s tracks"
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        collectionSheet = .importFiles(itemID: item.id, urls: panel.urls)
    }

    /// The Import page instead of matching files to tracks: each file looked up on MusicBrainz on its own, with the
    /// item preset as what they're the digital copy of.
    func importOnImportPage(_ urls: [URL], for item: CollectionItem) {
        importLinkItemID = item.id
        // The queue takes it when the files are added; adding none leaves nothing preset.
        defer { importLinkItemID = nil }
        importURLs(urls)
    }

    /// The cover for songs imported as a copy's digital copy: its own cover, else the release's on the Cover Art
    /// Archive, else its Discogs release's first image.
    func coverData(for item: CollectionItem, release: ReleaseInfo?) async -> Data? {
        let own = coverURL(for: item)
        if let data = await Task.detached(operation: { own.flatMap { try? Data(contentsOf: $0) } }).value { return data }
        if let release, let data = try? await coverArt.fetchFront(releaseId: release.id, releaseGroupId: release.releaseGroupId) {
            return data
        }
        if item.releaseID == nil, let id = item.discogsReleaseID, let image = try? await discogs.release(id: id).images.first {
            return (try? await discogs.image(image)) ?? nil
        }
        return nil
    }

    /// Moves the items of an album whose album or album artist tags changed to its new key.
    func rekeyCollection(from oldKey: String, to newKey: String) {
        guard let db = database, oldKey != newKey else { return }
        do {
            try db.rekeyCollection(from: oldKey, to: newKey)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Items follow their album when its album or album artist tags change, whatever changed them (the Mac app has
    /// no tag editor of its own: tags change by re-importing, rematching or outside the app, and show up here). When
    /// none of an old key's songs is left under it, its items move to the key most of its retagged songs went to
    /// (an album split in two, by disc say, follows its bigger part and reads partly digitized there, rather than
    /// missing). An old key that still has songs keeps its items. Called with the songs before and after a reload,
    /// before the collection is read.
    private func rekeyRetaggedAlbums(from old: [Track], to new: [Track]) {
        guard database != nil, !old.isEmpty, !new.isEmpty else { return }
        let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let retagged = new.filter { t in
            before[t.id].map { $0.album != t.album || $0.effectiveAlbumArtist != t.effectiveAlbumArtist } ?? false
        }
        guard !retagged.isEmpty else { return }
        func key(_ t: Track) -> String { SearchIndex.albumKey(album: t.album, artist: t.effectiveAlbumArtist) }
        let live = Set(new.map(key))
        var moves: [String: [String: Int]] = [:]
        for t in retagged {
            guard let was = before[t.id] else { continue }
            let oldKey = key(was)
            // The old key still has songs (some weren't retagged, or others joined it): its items stay.
            guard !live.contains(oldKey) else { continue }
            moves[oldKey, default: [:]][key(t), default: 0] += 1
        }
        for (oldKey, targets) in moves.sorted(by: { $0.key < $1.key }) {
            let target = targets.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }?.key
            if let target { rekeyCollection(from: oldKey, to: target) }
        }
    }

    /// What a collection rebuild works from, read on the main actor.
    private struct CollectionRequest: Sendable {
        var read: CollectionRead
        var songs: [Int64: TrackPurchase]
        var infos: [String: AlbumInfo]
        /// The songs filed for each item; nil to read them in the background (thousands of albums take a moment).
        var filed: [String: [CollectionSong]]?
        var database: Database
        var generation: Int
        /// The changes made before the read, which the rebuilt collection includes.
        var unsettled: [String: CollectionItem?]
    }

    /// Reads the items for a rebuild. Nil when they can't be read: the collection shown stays as it is.
    private func startCollectionRebuild() -> CollectionRequest? {
        guard let db = database, let read = try? db.collectionItems() else { return nil }
        collectionGeneration += 1
        return CollectionRequest(read: read, songs: trackPurchases, infos: albumInfo.infos, filed: filedSongs, database: db,
                                 generation: collectionGeneration,
                                 unsettled: unsettledItems)
    }

    /// Rebuilds `collection` and its index in the background after a change to the items.
    private func rebuildCollection() {
        guard let request = startCollectionRebuild() else { return }
        let all = tracks
        // The library's index is reused only when it's of these tracks (not while a reload is rebuilding it).
        let index = indexIsCurrent ? self.index : nil
        Task.detached(priority: .userInitiated) {
            let built = Self.buildCollection(request, tracks: all, index: index)
            let graph = CollaborationGraph(tracks: all, physical: Self.physicalSongs(built.collection, infos: request.infos))
            await MainActor.run { [weak self] in
                guard let self, request.generation == self.collectionGeneration else { return }
                self.collaborations = graph
                self.setCollection(built, settling: request.unsettled)
            }
        }
    }

    nonisolated private static func physicalSongs(_ collection: MusicCollection?, infos: [String: AlbumInfo]?)
        -> [CollaborationGraph.PhysicalSong] {
        guard let collection else { return [] }
        return CollaborationGraph.physicalSongs(collection: collection, albumInfos: infos ?? [:])
    }

    nonisolated private static func buildCollection(_ request: CollectionRequest, tracks: [Track], index: SearchIndex?)
        -> (collection: MusicCollection, index: CollectionIndex) {
        let collection = MusicCollection(items: request.read.items, songPurchases: request.songs, tracks: tracks, unreadable: request.read.unreadable,
                                         filedSongs: request.filed ?? (try? request.database.collectionSongs()) ?? [:])
        return (collection, CollectionIndex(collection: collection, tracks: tracks, albumInfos: request.infos, index: index))
    }

    private func setCollection(_ built: (collection: MusicCollection, index: CollectionIndex), settling unsettled: [String: CollectionItem?]) {
        collection = built.collection
        filedSongs = built.collection.filedSongs
        collectionIndex = built.index
        collectionVersion += 1
        for (id, change) in unsettled where unsettledItems[id] == change { unsettledItems.removeValue(forKey: id) }
        catalog.collection = collection
        values.recompute()
        refreshCollectionPlaylistCounts()
        // The app opens on Listen Now, unless something else was picked already (a page opened or a search typed
        // while it loaded counts too). For an empty library it explains how to start and offers the sample library.
        if !appliedDefaultSidebar {
            appliedDefaultSidebar = true
            if !sidebarChosen, searchText.isEmpty, navigationPath.isEmpty {
                // With CDs and records but no music yet, there's nothing to listen to: the shelf is what's there.
                sidebar = tracks.isEmpty && !collection.items.isEmpty ? .collection(.all) : .listenNow
            }
        }
        if !collectionLoaded {
            collectionLoaded = true
            // Skipped while the collection was empty, since what Collection on iPhone adds wasn't known.
            iPhone.dropMissing()
            cloud.dropMissing()
            if !isSampleLibrary { missingCovers.resumeIfNeeded() }
        }
        // A disc looked up while the collection was loading (or changing) is matched to its items again.
        cd?.collectionChanged()
        runSearch()
        // Info is fetched after a reload, and after an edit only for albums or artists new to the collection.
        let infoKeys = Set(collection.items.filter { $0.origin == .stored }.map(\.albumKey) + collection.artists.map { "artist:" + ArtistInfoStore.key($0) })
        if infoSyncedKeys.map({ !infoKeys.isSubset(of: $0) }) ?? true {
            infoSyncedKeys = infoKeys
            syncArtistInfo()
        }
    }

    /// Persists what the linker found after a reload, keeping only what's still right for the items as they are now
    /// (one may have been edited since they were read): nothing for an item whose album key changed meanwhile, and
    /// fields only filled while still blank. Returns the items as saved.
    private func applyLinkerChanges(_ changes: [CollectionLinker.Change], readAt old: [CollectionItem]) -> CollectionRead? {
        guard let db = database, let fresh = try? db.collectionItems() else { return nil }
        let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let now = Dictionary(fresh.items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var kept: [CollectionLinker.Change] = []
        for change in changes {
            guard let was = before[change.id], let item = now[change.id], item.albumKey == was.albumKey else { continue }
            var c = CollectionLinker.Change(id: change.id, albumKey: change.albumKey)
            if item.releaseID == nil { c.releaseID = change.releaseID }
            if item.releaseGroupID == nil { c.releaseGroupID = change.releaseGroupID }
            if item.year == nil { c.year = change.year }
            if item.digitalSource == nil { c.digitalSource = change.digitalSource }
            if c != CollectionLinker.Change(id: change.id) { kept.append(c) }
        }
        guard !kept.isEmpty else { return fresh }
        do {
            try db.applyCollectionChanges(kept)
            return try db.collectionItems()
        } catch {
            errorMessage = error.localizedDescription
            return fresh
        }
    }

    /// Smart playlists with collection filters change with the collection.
    private func refreshCollectionPlaylistCounts() {
        for p in smartPlaylists where CollectionSearchQuery.parse(p.query, shorthand: false).hasCollectionFilters {
            smartPlaylistCounts[p.id] = smartPlaylistTracks(p).count
        }
    }

    private func removeCoverFile(_ file: String) {
        guard let url = CollectionCovers.url(file, root: libraryRoot) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Computes the Collection pane's stats in the background unless the library, collection and history are unchanged.
    func loadCollectionStatsIfNeeded() {
        let request = (library: libraryVersion, collection: collectionVersion, history: historyVersion)
        if let r = collectionStatsRequest, r == request, collectionStats != nil { return }
        collectionStatsRequest = request
        let current = collection, all = tracks, totals = playTotals, infos = albumInfo.infos
        collectionStatsTask?.cancel()
        collectionStatsTask = Task.detached(priority: .userInitiated) {
            let stats = CollectionStats(collection: current, tracks: all, playTotals: totals, albumInfos: infos)
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, let r = self.collectionStatsRequest, r == request else { return }
                self.collectionStats = stats
            }
        }
    }

    /// Gathers the songs that charted for the Charts pane, in the background, unless the collection is unchanged.
    func loadChartsIfNeeded() {
        guard chartLibraryVersion != collectionVersion else { return }
        let version = collectionVersion, current = collection, infos = albumInfo.infos
        chartLibraryVersion = version
        Task.detached(priority: .userInitiated) {
            let library = ChartLibrary(collection: current, albumInfos: infos)
            await MainActor.run { [weak self] in
                guard let self, self.chartLibraryVersion == version else { return }
                self.charts = library
            }
        }
    }

    // MARK: Song purchases

    /// Records what you paid for a song (with nil, forgets it).
    func setTrackPurchase(_ purchase: TrackPurchase?, for trackID: Int64) {
        guard let db = database, trackPurchases[trackID] != purchase else { return }
        do {
            try db.saveTrackPurchase(trackID: trackID, purchase)
            trackPurchases[trackID] = purchase
            rebuildCollection()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadPurchases() {
        trackPurchases = (try? database?.trackPurchases()) ?? trackPurchases
    }

    /// The artist by this name in either collection (`allArtists`), for links to their page.
    func artistSummary(named name: String) -> ArtistSummary? {
        let key = ArtistInfoStore.key(name)
        return artists.first { ArtistInfoStore.key($0.name) == key } ?? allArtists.first { ArtistInfoStore.key($0.name) == key }
    }

    /// The library's and the collection's artists to look for on the Concerts page, with their MusicBrainz IDs where
    /// known.
    func concertArtists() -> [ConcertArtist] {
        artistNames.map { ConcertArtist(name: $0, mbid: artistInfo.info(for: $0)?.mbid) }
    }

    func refreshArtistInfo(_ names: [String]) {
        artistInfo.refresh(artistRequests(names), fetcher: artistFetcher)
    }

    /// Every artist in both collections.
    func refreshAllArtistInfo() { refreshArtistInfo(artistNames) }

    /// Fetches info for an artist being viewed, if it isn't cached (and downloads are on).
    func ensureArtistInfo(_ name: String) {
        guard artistInfo.autoSync, database != nil else { return }
        artistInfo.ensure(artistRequests([name])[0], fetcher: artistFetcher)
    }

    // MARK: Music DNA

    /// Opens Music DNA centered on someone from the credits.
    func showMusicDNA(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        nowPlayingExpanded = false
        if sidebar != .musicDNA { sidebar = .musicDNA }
        if !searchText.isEmpty { searchText = "" }
        navigationPath = NavigationPath()
        guard CollaborationGraph.key(name) != dnaCenter.map(CollaborationGraph.key) else { return }
        if let current = dnaCenter {
            dnaHistory.append(current)
            if dnaHistory.count > 50 { dnaHistory.removeFirst() }
        }
        dnaCenter = name
    }

    func musicDNABack() {
        guard let previous = dnaHistory.popLast() else { return }
        dnaCenter = previous
    }

    func clearMusicDNA() {
        if let current = dnaCenter { dnaHistory.append(current) }
        dnaCenter = nil
    }

    /// Everyone credited on a track, for "Music DNA" menus.
    func people(on track: Track) -> [String] {
        let m = track.metadata, x = m.extended
        var names = CollaborationGraph.splitArtists(m.artist) + x.credits.map(\.name)
        for field in [m.composer, x.lyricist, x.writer, x.arranger, x.conductor, x.producer, x.engineer, x.mixer] {
            names += CollaborationGraph.splitNames(field)
        }
        var seen = Set<String>()
        return names.filter { collaborations.person(named: $0) != nil && seen.insert(CollaborationGraph.key($0)).inserted }
    }

    // MARK: Search

    /// Searches the library and the collection together (`LibrarySearch`).
    private func runSearch() {
        guard isSearching else {
            searchResults = SearchResults(); searchItems = []; searchLabelHits = []
            return
        }
        let results = LibrarySearch.run(searchText, index: index, collectionIndex: collectionIndex, collection: collection,
                                        autocorrect: searchAutocorrect)
        searchResults = results.library
        searchItems = results.items
        searchLabelHits = results.labelHits
    }

    var isSearching: Bool { !searchText.trimmingCharacters(in: .whitespaces).isEmpty }

    /// The library's completions, then the collection keys' (`own:`, `ripped:`, `sticker:`…).
    var searchCompletions: [SearchCompletion] {
        let library = index.completions(for: searchText)
        let labels = Set(library.map(\.label))
        return library + collectionIndex.completions(for: searchText).filter { !labels.contains($0.label) }
    }

    /// Show results for exactly what was typed, skipping spelling correction.
    func searchExactly() {
        searchAutocorrect = false
        runSearch()
    }

    /// Replaces the search with `text` (e.g. from Insights).
    func search(_ text: String) {
        nowPlayingExpanded = false
        searchText = text
        recordRecentSearch()
    }

    /// Adds a filter to the current search unless it's already there.
    func refineSearch(with term: String) {
        let current = searchText.trimmingCharacters(in: .whitespaces)
        guard !current.split(separator: " ").contains(Substring(term)) else { return }
        searchText = current.isEmpty ? term : current + " " + term
    }

    func recordRecentSearch() {
        let text = searchText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        recentSearches.removeAll { $0 == text }
        recentSearches.insert(text, at: 0)
        if recentSearches.count > 10 { recentSearches.removeLast(recentSearches.count - 10) }
        UserDefaults.standard.set(recentSearches, forKey: Keys.recentSearches)
    }

    func clearRecentSearches() {
        recentSearches = []
        UserDefaults.standard.removeObject(forKey: Keys.recentSearches)
    }

    // MARK: Insights

    /// Computes stats for the current library in the background unless they're already up to date.
    func loadStatsIfNeeded() {
        guard statsVersion != libraryVersion || stats == nil else { return }
        let version = libraryVersion
        let all = tracks
        let root = libraryRoot
        let offloaded = offload.offloaded
        statsTask?.cancel()
        statsTask = Task.detached(priority: .userInitiated) {
            let covers = CoverLookup(root: root)
            let stats = LibraryStats(tracks: all, hasCover: covers.hasCover, fileSize: { t in
                t.resolvedFileURL(root: root).flatMap(LibraryExporter.size(of:)) ?? offloaded[t.id]?.size
            })
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, self.libraryVersion == version else { return }
                self.stats = stats
                self.statsVersion = version
            }
        }
    }

    /// Computes listening stats for `period` in the background unless they're up to date. They're also refreshed
    /// after a few minutes, so "today" and the period's window move along while the app stays open.
    func loadListeningIfNeeded(_ period: ListeningStats.Period) {
        if let r = listeningRequest, r.period == period, r.library == libraryVersion, r.history == historyVersion,
           Date().timeIntervalSince(r.at) < 300 { return }
        guard let db = database else { return }
        let request = (period: period, library: libraryVersion, history: historyVersion, at: Date())
        listeningRequest = request
        let plays = (try? db.plays()) ?? []
        let all = tracks
        listeningTask?.cancel()
        listeningTask = Task.detached(priority: .userInitiated) {
            let stats = ListeningStats(plays: plays, tracks: all, period: period, now: request.at)
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, self.listeningRequest?.at == request.at else { return }
                self.listening = stats
            }
        }
    }

    /// The last 7 days' listening for Listen Now, computed in the background unless it's up to date (refreshed after
    /// a few minutes like `loadListeningIfNeeded`).
    func loadWeekListeningIfNeeded() {
        if let r = weekListeningRequest, r.library == libraryVersion, r.history == historyVersion,
           Date().timeIntervalSince(r.at) < 300 { return }
        guard let db = database else { return }
        let request = (library: libraryVersion, history: historyVersion, at: Date())
        weekListeningRequest = request
        let plays = (try? db.plays()) ?? []
        let all = tracks
        weekListeningTask?.cancel()
        weekListeningTask = Task.detached(priority: .utility) {
            let stats = ListeningStats(plays: plays, tracks: all, period: .week, now: request.at)
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, self.weekListeningRequest?.at == request.at else { return }
                self.weekListening = stats
            }
        }
    }

    /// The album Listen Now leads with: the one playing, else the one played last, else the one added last.
    var listenNowAlbum: AlbumSummary? {
        if let t = player.currentTrack, let a = album(forKey: SearchIndex.albumKey(album: t.album, artist: t.effectiveAlbumArtist)) {
            return a
        }
        if let key = albumPlayTotals.filter({ $0.value.lastPlayed != nil }).max(by: { $0.value.lastPlayed! < $1.value.lastPlayed! })?.key,
           let a = album(forKey: key) {
            return a
        }
        return albumAddedDates.max(by: { $0.value < $1.value }).flatMap { album(forKey: $0.key) }
    }

    /// Albums by when they were last played, most recent first.
    func recentlyPlayedAlbums(limit: Int, excluding key: String? = nil) -> [AlbumSummary] {
        albumPlayTotals.compactMap { k, total in total.lastPlayed.map { (k, $0) } }
            .filter { $0.0 != key }
            .sorted { $0.1 > $1.1 }
            .prefix(limit)
            .compactMap { album(forKey: $0.0) }
    }

    // MARK: Smart playlists

    func newSmartPlaylist(query: String = "") {
        smartPlaylistDraft = SmartPlaylistDraft(id: nil, name: "", query: query)
    }

    func editSmartPlaylist(_ p: SmartPlaylist) {
        smartPlaylistDraft = SmartPlaylistDraft(id: p.id, name: p.name, query: p.query)
    }

    func saveSmartPlaylist(_ draft: SmartPlaylistDraft) {
        guard let db = database else { return }
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let query = draft.query.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if let id = draft.id {
                try db.updateSmartPlaylist(id: id, name: name, query: query)
                reloadLibrary()
            } else {
                let p = try db.createSmartPlaylist(name: name, query: query)
                reloadLibrary()
                sidebar = .smartPlaylist(p.id)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        smartPlaylistDraft = nil
    }

    func deleteSmartPlaylist(_ id: Int64) {
        try? database?.deleteSmartPlaylist(id: id)
        if sidebar == .smartPlaylist(id) { sidebar = .songs }
        reloadLibrary()
    }

    /// Without collection keys, exactly what the library's index matches (as saved playlists always did).
    func smartPlaylistTracks(_ p: SmartPlaylist) -> [Track] {
        LibrarySearch.tracks(matching: p.query, index: index, collectionIndex: collectionIndex, collection: collection)
    }

    func tracks(album: String, artist: String) -> [Track] {
        (try? database?.tracks(album: album, artist: artist)) ?? []
    }

    func tracks(forArtist name: String) -> [Track] {
        guard let db = database else { return [] }
        let albums = (try? db.albums(artist: name)) ?? []
        return albums.flatMap { (try? db.tracks(album: $0.album, artist: name)) ?? [] }
    }

    /// The queue's tracks for songs on Apple Music, by row.
    func streamTracks(_ streams: [String: AppleStream], cover: URL?) -> [String: Track] {
        let list = Array(streams)
        return Dictionary(uniqueKeysWithValues: zip(list.map(\.key), self.streams.tracks(list.map(\.value), cover: cover)))
    }

    /// Plays a track list from `row` on: your own files where there are some, Apple Music's samples for the rest.
    func play(rows: [AlbumTracklist.Row], streams: [String: Track], from row: AlbumTracklist.Row, source: String) {
        let songs = rows.compactMap { r -> (id: String, track: Track)? in
            if case .owned(let t, _) = r { return (r.id, t) }
            return streams[r.id].map { (r.id, $0) }
        }
        guard let start = songs.firstIndex(where: { $0.id == row.id }) else { return }
        player.play(queue: songs.map(\.track), startAt: start, source: source)
    }

    func coverURL(forAlbum a: AlbumSummary) -> URL? {
        LibraryPath.coverURL(forTrackAt: a.firstTrackPath, root: libraryRoot)
    }

    func coverURL(for track: Track) -> URL? {
        track.isStreamed ? streams.cover(for: track) : track.coverURL(root: libraryRoot)
    }

    /// Asks (in `ContentView`) before removing `tracks` from the library; `title` names them, e.g. an album.
    func confirmRemoval(_ tracks: [Track], title: String? = nil) {
        guard !tracks.isEmpty else { return }
        pendingRemoval = RemovalRequest(tracks: tracks, title: title)
    }

    /// The items whose album would have no songs left without these: removing them keeps the items, each with its
    /// album's cover and marked not ripped (D12).
    func copiesLosingMusic(_ ids: Set<Int64>) -> [CollectionItem] {
        var keys = Set<String>()
        for id in ids { if let t = trackByID[id] { keys.insert(SearchIndex.albumKey(album: t.album, artist: t.effectiveAlbumArtist)) } }
        return keys.sorted().flatMap { key in
            collection.copies(albumKey: key).filter { item in
                item.isEditable && collection.libraryTracks(item).allSatisfy { ids.contains($0.id) }
            }
        }
    }

    /// Moves the songs' files to the Trash (with album and artist folders left empty but for a cover) and removes
    /// them from the library, their playlists, likes and listening history, and the play queue (the plays and like
    /// are kept aside: a new copy of the same song on the same album takes them back, `RetiredTrack`). Items whose album
    /// leaves the library stay in the collection: first each one without a cover of its own takes a copy of the
    /// album's cover.jpg (which goes to the Trash with the folder), then once the songs are gone it's marked not
    /// ripped (its digital source cleared).
    func removeFromLibrary(_ ids: Set<Int64>) {
        guard let db = database else { return }
        let losing = copiesLosingMusic(ids)
        var adopted: [String: String] = [:]
        for item in losing where item.coverFile == nil {
            guard let url = coverURL(for: item), FileManager.default.fileExists(atPath: url.path),
                  let file = try? CollectionCovers.adopt(albumCover: url, itemID: item.id, root: libraryRoot) else { continue }
            adopted[item.id] = file
        }
        var removed: Set<Int64> = [], trashed: [URL] = []
        for id in ids {
            do {
                guard let t = try db.track(id: id) else { continue }
                // A path leading outside the library isn't a library file: only the entry is removed.
                if let url = t.resolvedFileURL(root: libraryRoot), FileManager.default.fileExists(atPath: url.path) {
                    try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                    trashed.append(url)
                }
                try db.deleteTrack(id: id)
                removed.insert(id)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        for folder in LibraryPath.emptiedFolders(after: trashed, root: libraryRoot) {
            try? FileManager.default.trashItem(at: folder, resultingItemURL: nil)
        }
        player.removeTracks(removed)
        updateCopies(losing, adopted: adopted, removed: removed)
        reloadLibrary()
    }

    /// After removing songs: the items keep the covers they adopted, and those whose album has no songs left now are
    /// marked not ripped. Nothing else about them changes.
    private func updateCopies(_ losing: [CollectionItem], adopted: [String: String], removed: Set<Int64>) {
        guard let db = database, !losing.isEmpty else { return }
        // As saved: only the cover and the source change.
        let saved = Dictionary(((try? db.collectionItems().items) ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var changed: [CollectionItem] = []
        for old in losing {
            guard let current = saved[old.id], current.isEditable else { continue }
            var item = current
            if let file = adopted[item.id], item.coverFile == nil { item.coverFile = file }
            if collection.libraryTracks(old).allSatisfy({ removed.contains($0.id) }) { item.digitalSource = nil }
            if item != current { changed.append(item) }
        }
        let used = Set(changed.compactMap(\.coverFile))
        defer { for file in adopted.values where !used.contains(file) { removeCoverFile(file) } }
        guard !changed.isEmpty else { return }
        do {
            try db.saveCollectionItems(changed)
            for item in changed { unsettledItems[item.id] = item }
        } catch {
            for item in changed { if let file = adopted[item.id] { removeCoverFile(file) } }
            errorMessage = error.localizedDescription
        }
    }

    func showInFinder(_ ts: [Track]) {
        NSWorkspace.shared.activateFileViewerSelecting(ts.compactMap { $0.resolvedFileURL(root: libraryRoot) })
    }

    // MARK: Playlists

    @discardableResult
    func createPlaylist(name: String = "New Playlist", adding ids: [Int64] = [], rename: Bool = true) -> Playlist? {
        guard let db = database else { return nil }
        do {
            let p = try db.createPlaylist(name: name)
            if !ids.isEmpty { try db.addTracks(ids, toPlaylist: p.id) }
            reloadLibrary()
            if rename { renamingPlaylistID = p.id }
            return p
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func renamePlaylist(_ id: Int64, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        renamingPlaylistID = nil
        guard !trimmed.isEmpty else { return }
        try? database?.renamePlaylist(id: id, name: trimmed)
        reloadLibrary()
    }

    func deletePlaylist(_ id: Int64) {
        try? database?.deletePlaylist(id: id)
        if sidebar == .playlist(id) { sidebar = .songs }
        reloadLibrary()
    }

    func add(_ ids: [Int64], toPlaylist id: Int64) {
        do { try database?.addTracks(ids, toPlaylist: id) } catch { errorMessage = error.localizedDescription }
        reloadLibrary()
    }

    func playlistTracks(_ id: Int64) -> [Track] { (try? database?.playlistTracks(id)) ?? [] }

    func removeFromPlaylist(_ id: Int64, positions: [Int]) {
        try? database?.removeTracks(atPositions: positions, fromPlaylist: id)
        reloadLibrary()
    }

    func movePlaylistTracks(_ id: Int64, from offsets: [Int], to offset: Int) {
        try? database?.moveTracks(inPlaylist: id, fromOffsets: offsets, toOffset: offset)
    }

    // MARK: Liked songs

    static let likedSongsName = "Liked Songs"

    func isLiked(_ track: Track) -> Bool { likedDates[track.id] != nil }

    /// Liked songs, most recently liked first.
    var likedTracks: [Track] {
        likedDates.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .compactMap { trackByID[$0.key] }
    }

    func setLiked(_ tracks: [Track], _ liked: Bool) {
        guard let db = database, !tracks.isEmpty else { return }
        let ids = tracks.map(\.id)
        let now = Date()
        let changed = tracks.filter { isLiked($0) != liked }
        do {
            try db.setLiked(ids, liked, at: now)
            for id in ids {
                if liked { if likedDates[id] == nil { likedDates[id] = now } } else { likedDates[id] = nil }
            }
            // Likes made here only: the iPhone loves its own, which arrive through applySyncEvents, not here.
            if !isSampleLibrary, !changed.isEmpty {
                scrobbler.setLoved(changed, liked, stillLiked: liked ? [] : likedTracks, at: now)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleLike(_ track: Track) { setLiked([track], !isLiked(track)) }

    func saveRipChecks(_ checks: [RipCheck]) {
        guard let db = database, !checks.isEmpty else { return }
        do {
            try db.saveRipChecks(checks)
            for c in checks { ripChecks[c.trackId] = c }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func exportPlaylist(_ playlist: Playlist) {
        export(name: playlist.name, tracks: playlistTracks(playlist.id))
    }

    func export(name: String, tracks: [Track]) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Export Here"
        panel.message = "Choose a folder (e.g. your MP3 player) to export \"\(name)\" to"
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        let root = libraryRoot
        exportState = ExportState(title: name, total: tracks.count)
        let progress: @Sendable (Int, Int) -> Void = { [weak self] done, total in
            Task { @MainActor in self?.exportState?.done = done; self?.exportState?.total = total }
        }
        Task { [weak self] in
            // Only the copying runs off the main actor; state is updated here.
            let result = await Task.detached { () -> Result<URL, Error> in
                Result { try PlaylistExporter().export(name: name, tracks: tracks, libraryRoot: root, to: dest, progress: progress) }
            }.value
            switch result {
            case .success(let folder):
                self?.exportState = nil
                NSWorkspace.shared.activateFileViewerSelecting([folder])
            case .failure(let error):
                self?.exportState?.error = error.localizedDescription
            }
        }
    }

    // MARK: Export list

    func addToExportList(_ items: [ExportItem]) {
        let new = items.filter { !exportList.contains($0) }
        guard !new.isEmpty else { return }
        exportList += new
    }

    func removeFromExportList(_ items: Set<ExportItem>) { exportList.removeAll { items.contains($0) } }

    func clearExportList() { exportList = [] }

    func isInExportList(_ item: ExportItem) -> Bool { exportList.contains(item) }

    /// The item's tracks as they are now (playlists and smart playlists can change after being added).
    func tracks(for item: ExportItem) -> [Track] {
        switch item {
        case .library: return tracks
        case .album(let album, let artist): return tracks(ofAlbumKey: SearchIndex.albumKey(album: album, artist: artist))
        case .artist(let name): return tracks(ofArtist: name)
        case .track(let id): return trackByID[id].map { [$0] } ?? []
        case .playlist(let id): return playlistTracks(id)
        case .likedSongs: return likedTracks
        case .smartPlaylist(let id): return smartPlaylists.first { $0.id == id }.map(smartPlaylistTracks) ?? []
        }
    }

    /// Every track the iPhone selection puts on the phone, once, in list order.
    /// The songs the iPhone list puts on a phone, with what its Collection on iPhone adds; with nil, on any paired
    /// phone (the list is shared, each phone has its own scope).
    func iPhoneTracks(for phone: SyncStore.PairedPhone? = nil) -> [Track] {
        iPhone.selection.resolve(tracks(for:), implicit: iPhone.implicit(for: phone, collection: collection))
    }

    func syncIPhone(_ phone: SyncStore.PairedPhone) { iPhone.sync(phone) }

    /// What a sync with the iPhone needs: the library, and the Last.fm account, concert settings and Radio DJ to hand
    /// over.
    private var syncContext: SyncContext? {
        guard let database else { return nil }
        var lastFM: SyncLastFM?
        if case .connected = scrobbler.status, let session = scrobbler.session {
            lastFM = SyncLastFM(apiKey: scrobbler.apiKey, sharedSecret: scrobbler.sharedSecret, sessionKey: session.key, username: session.username)
        }
        var concertSettings: SyncConcertSettings?
        if concerts.isConfigured, let home = concerts.home {
            concertSettings = SyncConcertSettings(home: home, radius: concerts.radius, unit: concerts.unit,
                                                  ticketmasterKey: concerts.ticketmasterKey, jambaseKey: concerts.jambaseKey)
        }
        var radioDJSettings = radioDJ.syncSettings
        (radioDJSettings.discogsToken, radioDJSettings.discogsUsername) = discogsSync.account
        return SyncContext(libraryRoot: libraryRoot, database: database, lastFM: lastFM, concerts: concertSettings,
                           radioDJ: radioDJSettings,
                           library: tracks, tracks: { [unowned self] in self.tracks(for: $0) }, collection: collection,
                           collectionReady: collectionLoaded)
    }

    /// The collection's own covers (`Music/Collection Covers`), which go with a database backup.
    func collectionCoverPaths() -> [String] { (try? database?.collectionCoverPaths()) ?? [] }

    /// Every track in the export list once, in list order.
    var exportListTracks: [Track] {
        var seen = Set<Int64>()
        return exportList.flatMap(tracks(for:)).filter { seen.insert($0.id).inserted }
    }

    /// Playlists in the export list that get an .m3u file (when that option is on).
    var exportPlaylistsToWrite: [ExportPlaylist] {
        guard exportPlaylistFiles else { return [] }
        return exportList.compactMap { item in
            switch item {
            case .playlist(let id): return playlists.first { $0.id == id }.map { ExportPlaylist(name: $0.name, tracks: tracks(for: item)) }
            case .likedSongs: return ExportPlaylist(name: Self.likedSongsName, tracks: tracks(for: item))
            case .smartPlaylist(let id): return smartPlaylists.first { $0.id == id }.map { ExportPlaylist(name: $0.name, tracks: tracks(for: item)) }
            default: return nil
            }
        }.filter { !$0.tracks.isEmpty }
    }

    func chooseExportDestination() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use as Destination"
        panel.message = "Choose where to export to (e.g. your music player or a backup drive). Files already there are kept."
        if let current = exportDestination { panel.directoryURL = current }
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        if dest.standardizedFileURL.path == libraryRoot.standardizedFileURL.path {
            errorMessage = "Choose a folder other than the library folder itself."
            return
        }
        exportDestination = dest
    }

    func clearExportDestination() { exportDestination = nil }

    var exportDestinationAvailable: Bool {
        var isDir: ObjCBool = false
        return exportDestination.map { FileManager.default.fileExists(atPath: $0.path, isDirectory: &isDir) && isDir.boolValue } ?? false
    }

    /// Copies the export list into the destination using the library's own layout.
    func runExportList() {
        guard let dest = exportDestination else { chooseExportDestination(); return }
        guard exportDestinationAvailable else {
            errorMessage = "“\(dest.lastPathComponent)” isn't available. Connect the drive or choose another destination."
            return
        }
        let tracks = exportListTracks
        let playlistFiles = exportPlaylistsToWrite
        let backup = exportBackupDatabase ? database : nil
        let root = libraryRoot
        let volume = try? dest.resourceValues(forKeys: [.volumeURLKey, .volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsInternalKey])
        let ejectable = volume?.volumeIsEjectable == true || volume?.volumeIsRemovable == true || volume?.volumeIsInternal == false
        exportState = ExportState(title: dest.lastPathComponent, destination: dest, ejectableVolume: ejectable ? volume?.volume : nil)
        let progress: @Sendable (Int, Int) -> Void = { [weak self] done, total in
            Task { @MainActor in
                guard self?.exportState?.summary == nil else { return }
                self?.exportState?.done = done; self?.exportState?.total = total
            }
        }
        let offload = offload
        exportTask = Task { [weak self] in
            // Offloaded songs are downloaded to this Mac first (refused when they don't fit).
            do {
                try await offload.ensureLocal(tracks)
            } catch {
                if self?.exportState?.destination == dest { self?.exportState?.error = error.localizedDescription }
                self?.exportTask = nil
                return
            }
            let job = Task.detached { () -> Result<LibraryExportSummary, Error> in
                Result {
                    try LibraryExporter().export(tracks: tracks, playlists: playlistFiles, database: backup,
                                                 libraryRoot: root, to: dest, progress: progress)
                }
            }
            let result = await withTaskCancellationHandler { await job.value } onCancel: { job.cancel() }
            guard let self else { return }
            self.exportTask = nil
            self.exportRevision += 1
            guard self.exportState?.destination == dest else { return }
            switch result {
            case .success(let summary): self.exportState?.summary = summary
            case .failure(is CancellationError): self.exportState = nil
            case .failure(let error): self.exportState?.error = error.localizedDescription
            }
        }
    }

    func cancelExport() {
        exportTask?.cancel()
        if exportTask == nil { exportState = nil }
    }

    /// Ejects the drive the last export went to, if it's removable.
    func ejectExportDestination() {
        guard let volume = exportState?.ejectableVolume else { return }
        exportState = nil
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: volume)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Import entry points

    func chooseFilesToImport() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = "Choose audio files or folders to import"
        guard panel.runModal() == .OK else { return }
        importURLs(panel.urls)
    }

    func importURLs(_ urls: [URL]) {
        // A Music Collector database is a collection to import, not music.
        if let file = urls.first(where: { $0.pathExtension.lowercased() == "muc" }) {
            importCollection(from: file)
            return
        }
        importer.enqueue(urls)
        sidebar = .importQueue
    }

    // MARK: Settings handoff

    /// The store build, before anything reads a setting: takes the download's settings from the library folder it
    /// opens (the saved one, else ~/Music/MusicLibrary), if they're there and newer than the ones it took last.
    static func importHandedOverSettings() {
        guard AppSandbox.isActive else { return }
        let stored = UserDefaults.standard.string(forKey: Keys.root)
        let root = stored.map { FolderBookmarks.shared.resolve(path: $0, for: Keys.root) ?? URL(fileURLWithPath: $0, isDirectory: true) }
            ?? LibraryLocation.defaultRoot
        SettingsHandoff.importIfNeeded(from: root)
    }

    /// The download (unsandboxed): leaves its settings in the library folder for the store build. At launch and when
    /// it quits; the file is only rewritten when they changed. Never the sample library's folder.
    func exportHandedOverSettings() {
        guard !AppSandbox.isActive, !isSampleLibrary, database != nil, let id = Bundle.main.bundleIdentifier,
              let domain = UserDefaults.standard.persistentDomain(forName: id) else { return }
        SettingsHandoff.export(domain, to: libraryRoot)
    }

    // MARK: Sample library

    /// True while the built-in sample library is open (`SampleLibraryCopy`).
    var isSampleLibrary: Bool { SampleLibraryCopy.isSample(libraryRoot) }
    /// This build has the sample library to explore.
    var hasSampleLibrary: Bool { SampleLibraryCopy.bundled() != nil }
    var isPreparingSample = false

    /// Opens a fresh copy of the built-in sample library (fictional artists, CDs and records, with a listening history
    /// up to today), remembering the library folder to go back to. It's never synced, backed up or offloaded.
    func exploreSampleLibrary() {
        guard let source = SampleLibraryCopy.bundled(), !isPreparingSample else { return }
        let defaults = UserDefaults.standard
        if !isSampleLibrary {
            defaults.set(libraryRoot.path, forKey: Keys.root + "BeforeSample")
            defaults.set(defaults.data(forKey: Keys.root + "Bookmark"), forKey: Keys.root + "BeforeSampleBookmark")
        }
        isPreparingSample = true
        Task {
            let result = await Task.detached { Result { try SampleLibraryCopy.install(from: source) } }.value
            isPreparingSample = false
            switch result {
            case .success(let copy):
                setLibraryRoot(copy)
                sidebar = .listenNow
            case .failure(let error):
                errorMessage = "Couldn't open the sample library: \(error.localizedDescription)"
            }
        }
    }

    /// Leaves the sample library for the library folder that was open before it (the default one if none was).
    func leaveSampleLibrary() {
        let defaults = UserDefaults.standard
        let previous = defaults.string(forKey: Keys.root + "BeforeSample")
        let url = previous.map {
            FolderBookmarks.shared.resolve(path: $0, for: Keys.root + "BeforeSample") ?? URL(fileURLWithPath: $0, isDirectory: true)
        } ?? LibraryLocation.defaultRoot
        defaults.removeObject(forKey: Keys.root + "BeforeSample")
        setLibraryRoot(url)
        FolderBookmarks.shared.forget(Keys.root + "BeforeSample")
        try? FileManager.default.removeItem(at: SampleLibraryCopy.copyLocation)
        sidebar = .listenNow
    }

    func chooseLibraryRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use Folder"
        // Starts at the current folder, so a sandboxed build that lost access can be given it again in one click.
        panel.directoryURL = libraryRoot
        guard panel.runModal() == .OK, let url = panel.url else { return }
        setLibraryRoot(url)
    }

    // MARK: Space bar

    private func installSpaceBarMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 49,
                  event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
                  NSApp.keyWindow?.identifier?.rawValue.contains("Settings") != true,
                  NSApp.keyWindow?.title != "Settings",
                  !(NSApp.keyWindow?.firstResponder is NSText) else { return event }
            MainActor.assumeIsolated {
                guard let self else { return }
                // A vinyl recording on its page, a catalog preview while one is loaded, else the library's player.
                if self.sidebar == .digitizeVinyl, self.vinyl.recording != nil, !self.vinyl.isBusy, !self.isSearching {
                    self.vinyl.togglePreview()
                } else if self.spins.isActive {
                    self.spins.togglePause()
                } else if self.previews.current != nil { self.previews.togglePlayPause() } else { self.player.togglePlayPause() }
            }
            return nil
        }
    }
}

/// Caches whether each album folder has a cover.jpg, so checking every track costs one stat per album.
final class CoverLookup: @unchecked Sendable {
    private let root: URL
    private var cache: [String: Bool] = [:]

    init(root: URL) { self.root = root }

    func hasCover(_ track: Track) -> Bool {
        let dir = (track.path as NSString).deletingLastPathComponent
        if let known = cache[dir] { return known }
        let found = FileManager.default.fileExists(atPath: root.appendingPathComponent(dir).appendingPathComponent("cover.jpg").path)
        cache[dir] = found
        return found
    }
}
