import Foundation
import Observation

/// Scrobbles what the player plays to Last.fm: connects the account through Last.fm's browser
/// authorization, sends "now playing" updates, and queues scrobbles so none are lost while offline.
/// Shared by the Mac and iPhone apps; each passes how to open the authorization page in the browser.
@MainActor @Observable
public final class Scrobbler {
    private enum Keys {
        static let apiKey = "lastfmAPIKey"
        static let secret = "lastfmSharedSecret"
        static let sessionKey = "lastfmSessionKey"
        static let username = "lastfmUsername"
        static let enabled = "lastfmScrobble"
        static let nowPlaying = "lastfmNowPlaying"
        static let digitizedVinyl = "lastfmScrobbleDigitizedVinyl"
        static let loveLiked = "lastfmLoveLikedSongs"
    }

    public enum Status: Equatable {
        case notConfigured
        case disconnected
        case authorizing
        case connected(String)
        case needsReauthorization(String)
    }

    public var apiKey: String { didSet { keychain.set(apiKey, for: Keys.apiKey); credentialsChanged() } }
    public var sharedSecret: String { didSet { keychain.set(sharedSecret, for: Keys.secret); credentialsChanged() } }
    public var scrobblingEnabled: Bool { didSet { UserDefaults.standard.set(scrobblingEnabled, forKey: Keys.enabled) } }
    public var sendsNowPlaying: Bool { didSet { UserDefaults.standard.set(sendsNowPlaying, forKey: Keys.nowPlaying) } }
    /// Digitize Vinyl (Mac): scrobble each track when it's saved, at the time it was recorded (and heard). Off by default.
    public var scrobblesDigitizedVinyl: Bool { didSet { UserDefaults.standard.set(scrobblesDigitizedVinyl, forKey: Keys.digitizedVinyl) } }
    /// Liking a song on this device loves it on Last.fm, and unliking it unloves it. On by default: connecting an account
    /// is the opt-in, and only changes made from then on are sent (Love All Liked Songs sends earlier likes, on request).
    public var lovesLikedSongs: Bool { didSet { UserDefaults.standard.set(lovesLikedSongs, forKey: Keys.loveLiked) } }

    public private(set) var session: LastFMSession?
    public private(set) var isAuthorizing = false
    public private(set) var sessionInvalid = false
    public private(set) var lastError: String?
    public private(set) var pendingCount = 0
    public private(set) var isSending = false
    /// Most recent first; only scrobbles sent during this run.
    public private(set) var recent: [Scrobble] = []
    /// The track currently playing has been scrobbled.
    public private(set) var currentPlayScrobbled = false
    /// Love and unlove changes waiting to be sent.
    public private(set) var pendingLoveCount = 0
    public private(set) var isSendingLoves = false

    @ObservationIgnored private let keychain = KeychainStore.app
    @ObservationIgnored private let queue: ScrobbleQueue
    @ObservationIgnored private var client: LastFMClient
    @ObservationIgnored private var tracker: ListenTracker?
    @ObservationIgnored private var currentPlay: (trackID: Int64, startedAt: Date)?
    @ObservationIgnored private var authTask: Task<Void, Never>?
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    @ObservationIgnored private var retryDelay: TimeInterval = 30
    @ObservationIgnored private let loves: LoveQueue
    @ObservationIgnored private var loveTask: Task<Void, Never>?
    @ObservationIgnored private var loveRetryTask: Task<Void, Never>?
    @ObservationIgnored private var loveRetryDelay: TimeInterval = 30
    @ObservationIgnored public private(set) var pendingAuthURL: URL?
    @ObservationIgnored private let openURL: @MainActor (URL) -> Void

    public var hasCredentials: Bool {
        !apiKey.trimmingCharacters(in: .whitespaces).isEmpty && !sharedSecret.trimmingCharacters(in: .whitespaces).isEmpty
    }

    public var status: Status {
        if !hasCredentials { return .notConfigured }
        if isAuthorizing { return .authorizing }
        guard let session else { return .disconnected }
        return sessionInvalid ? .needsReauthorization(session.username) : .connected(session.username)
    }

    public var isActive: Bool {
        if case .connected = status { return scrobblingEnabled }
        return false
    }

    public init(queueURL: URL = Scrobbler.defaultQueueURL, loveQueueURL: URL = Scrobbler.defaultLoveQueueURL,
                openURL: @escaping @MainActor (URL) -> Void) {
        self.openURL = openURL
        let d = UserDefaults.standard
        let keychain = KeychainStore.app
        let storedKey = keychain.migratedString(for: Keys.apiKey, from: d, key: Keys.apiKey) ?? ""
        let storedSecret = keychain.migratedString(for: Keys.secret, from: d, key: Keys.secret) ?? ""
        apiKey = storedKey
        sharedSecret = storedSecret
        scrobblingEnabled = d.object(forKey: Keys.enabled) == nil ? true : d.bool(forKey: Keys.enabled)
        sendsNowPlaying = d.object(forKey: Keys.nowPlaying) == nil ? true : d.bool(forKey: Keys.nowPlaying)
        scrobblesDigitizedVinyl = d.bool(forKey: Keys.digitizedVinyl)
        lovesLikedSongs = d.object(forKey: Keys.loveLiked) == nil ? true : d.bool(forKey: Keys.loveLiked)
        if let key = keychain.migratedString(for: Keys.sessionKey, from: d, key: Keys.sessionKey),
           let user = d.string(forKey: Keys.username) {
            session = LastFMSession(key: key, username: user)
        }
        queue = ScrobbleQueue(url: queueURL)
        loves = LoveQueue(url: loveQueueURL)
        pendingLoveCount = loves.count
        client = LastFMClient(apiKey: storedKey, secret: storedSecret)
        queue.dropExpired()
        pendingCount = queue.count
        flush()
    }

    public static var defaultQueueURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("MusicLibrary/lastfm-queue.json")
    }

    public static var defaultLoveQueueURL: URL {
        defaultQueueURL.deletingLastPathComponent().appendingPathComponent("lastfm-loves.json")
    }

    private func credentialsChanged() {
        client = LastFMClient(apiKey: apiKey, secret: sharedSecret)
        cancelAuthorization()
    }

    // MARK: Account

    /// Gets a token, opens Last.fm in the browser for the user to allow access, and waits for approval.
    public func connect() {
        cancelAuthorization()
        lastError = nil
        isAuthorizing = true
        let client = client
        authTask = Task { [weak self] in
            do {
                let token = try await client.getToken()
                let url = await client.authorizationURL(token: token)
                guard let self, !Task.isCancelled else { return }
                self.pendingAuthURL = url
                self.openURL(url)
                // Tokens are valid for 60 minutes; stop asking well before that.
                for _ in 0..<200 {
                    try await Task.sleep(for: .seconds(3))
                    do {
                        let session = try await client.getSession(token: token)
                        self.didConnect(session)
                        return
                    } catch let e as LastFMError where e.isUnauthorizedToken {
                        continue
                    }
                }
                self.lastError = "Timed out waiting for Last.fm authorization. Try connecting again."
                self.isAuthorizing = false
            } catch is CancellationError {
            } catch {
                self?.lastError = error.localizedDescription
                self?.isAuthorizing = false
            }
        }
    }

    public func reopenAuthorizationPage() {
        if let pendingAuthURL { openURL(pendingAuthURL) }
    }

    public func cancelAuthorization() {
        authTask?.cancel()
        authTask = nil
        isAuthorizing = false
        pendingAuthURL = nil
    }

    private func didConnect(_ s: LastFMSession) {
        session = s
        sessionInvalid = false
        isAuthorizing = false
        pendingAuthURL = nil
        lastError = nil
        keychain.set(s.key, for: Keys.sessionKey)
        UserDefaults.standard.set(s.username, forKey: Keys.username)
        retryDelay = 30
        loveRetryDelay = 30
        flush()
    }

    /// Uses an account connected elsewhere (the Mac app hands its own to the iPhone app when syncing).
    public func adopt(apiKey: String, sharedSecret: String, session: LastFMSession) {
        cancelAuthorization()
        self.apiKey = apiKey
        self.sharedSecret = sharedSecret
        didConnect(session)
    }

    public func disconnect() {
        cancelAuthorization()
        session = nil
        sessionInvalid = false
        keychain.remove(Keys.sessionKey)
        UserDefaults.standard.removeObject(forKey: Keys.username)
    }

    // MARK: Player events

    public func trackStarted(_ track: Track) {
        tracker = ListenTracker(duration: track.duration)
        currentPlay = (track.id, Date())
        currentPlayScrobbled = false
        sendNowPlaying(Scrobble(track: track, startedAt: Date()))
    }

    /// Tells Last.fm what's playing now (when the account is connected and Now Playing is on).
    public func sendNowPlaying(_ nowPlaying: Scrobble) {
        guard isActive, sendsNowPlaying, let key = session?.key, nowPlaying.isSubmittable else { return }
        let client = client
        Task { [weak self] in
            do {
                try await client.updateNowPlaying(nowPlaying, sessionKey: key)
            } catch let e as LastFMError {
                self?.handleAccountError(e)
            } catch {}
        }
    }

    public func progress(_ track: Track, position: Double, playing: Bool) {
        guard let play = currentPlay, play.trackID == track.id, tracker != nil else { return }
        guard tracker!.advance(to: position, playing: playing) else { return }
        currentPlayScrobbled = true
        // Plays are kept while the account waits for a reconnect.
        guard scrobblingEnabled, session != nil else { return }
        let scrobble = Scrobble(track: track, startedAt: play.startedAt)
        guard scrobble.isSubmittable else { return }
        queue.append(scrobble)
        pendingCount = queue.count
        flush()
    }

    // MARK: Listens heard elsewhere

    /// Whether `add(_:)` takes listens now: scrobbling is on and an account is connected (or waits for a reconnect).
    public var takesListens: Bool { scrobblingEnabled && session != nil }

    /// Whether `add(_:)` takes listens of records digitized on this Mac now.
    public var takesDigitizedVinyl: Bool { scrobblingEnabled && scrobblesDigitizedVinyl && session != nil }

    /// Queues listens the player didn't play (a record heard while it was digitized) and sends them. Kept while
    /// the account waits for a reconnect, like the player's.
    @discardableResult
    public func add(_ scrobbles: [Scrobble]) -> Int {
        guard scrobblingEnabled, session != nil else { return 0 }
        let new = scrobbles.filter(\.isSubmittable)
        guard !new.isEmpty else { return 0 }
        for s in new { queue.append(s) }
        pendingCount = queue.count
        flush()
        return new.count
    }

    // MARK: Sending

    /// Sends queued scrobbles and love changes; temporary failures are retried with backoff.
    public func flush() {
        flushScrobbles()
        flushLoves()
    }

    /// Sends queued scrobbles in batches.
    private func flushScrobbles() {
        guard !isSending, !sessionInvalid, hasCredentials, let key = session?.key else { return }
        queue.dropExpired()
        let batch = Array(queue.pending.prefix(LastFMClient.maxBatch))
        pendingCount = queue.count
        guard !batch.isEmpty else { return }
        isSending = true
        retryTask?.cancel()
        let client = client
        Task { [weak self] in
            do {
                let response = try await client.scrobble(batch, sessionKey: key)
                guard let self else { return }
                self.queue.remove(Set(batch.map(\.id)))
                self.recent.insert(contentsOf: batch.reversed(), at: 0)
                if self.recent.count > 20 { self.recent.removeLast(self.recent.count - 20) }
                self.lastError = response.ignoredMessages.first.map { "Last.fm ignored a scrobble: \($0)" }
                self.retryDelay = 30
                self.isSending = false
                self.pendingCount = self.queue.count
                if self.pendingCount > 0 { self.flushScrobbles() }
            } catch {
                guard let self else { return }
                self.isSending = false
                let e = error as? LastFMError ?? .http(0)
                if e.isRetryable {
                    self.lastError = "Couldn't reach Last.fm (\(error.localizedDescription)); will retry."
                    self.scheduleRetry()
                } else if e.requiresReauthorization || e.isConfigurationError {
                    self.handleAccountError(e)
                } else {
                    // A request Last.fm will never accept; drop it rather than block the queue.
                    self.queue.remove(Set(batch.map(\.id)))
                    self.pendingCount = self.queue.count
                    self.lastError = error.localizedDescription
                }
            }
        }
    }

    private func scheduleRetry() {
        let delay = retryDelay
        retryDelay = min(retryDelay * 2, 15 * 60)
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.flushScrobbles()
        }
    }

    // MARK: Loved tracks

    /// Whether liking and unliking songs on this device is sent to Last.fm now: the setting is on and an account is
    /// connected (changes wait while it needs reconnecting, like plays).
    public var takesLoves: Bool { lovesLikedSongs && session != nil }

    /// Loves (or unloves) `tracks` on Last.fm, after the user liked (or unliked) them on this device. Never call it for
    /// likes that came from another device (the iPhone sends its own) or from the sample library. `stillLiked` is every
    /// liked song after the change, so unliking one copy of a song keeps it loved while another copy is still liked.
    /// Returns how many changes were queued.
    @discardableResult
    public func setLoved(_ tracks: [Track], _ loved: Bool, stillLiked: [Track] = [], at date: Date = Date()) -> Int {
        guard takesLoves else { return 0 }
        return queueLoves(LoveChange.changes(for: tracks, loved: loved, at: date, stillLiked: stillLiked))
    }

    /// Love All Liked Songs: loves every liked song on Last.fm, for likes made before the account or the setting was
    /// on. Only when the user asks; sent one at a time, `LoveSender.spacing` apart.
    @discardableResult
    public func loveAll(_ liked: [Track], at date: Date = Date()) -> Int {
        guard takesLoves else { return 0 }
        return queueLoves(LoveChange.changes(for: liked, loved: true, at: date))
    }

    private func queueLoves(_ changes: [LoveChange]) -> Int {
        guard !changes.isEmpty else { return 0 }
        loves.set(changes)
        pendingLoveCount = loves.count
        flushLoves()
        return changes.count
    }

    /// Sends queued love changes one at a time; a change made while sending goes out after the rest.
    private func flushLoves() {
        guard loveTask == nil, !sessionInvalid, hasCredentials, let key = session?.key else { return }
        pendingLoveCount = loves.count
        guard pendingLoveCount > 0 else { return }
        isSendingLoves = true
        loveRetryTask?.cancel()
        let client = client, loves = loves
        loveTask = Task { [weak self] in
            let outcome = await LoveSender.run(loves, client: client, sessionKey: key, onSent: { _ in
                await MainActor.run { self?.pendingLoveCount = loves.count }
            })
            guard let self else { return }
            self.loveTask = nil
            self.isSendingLoves = false
            self.pendingLoveCount = loves.count
            switch outcome {
            case .done(_, let refused):
                self.loveRetryDelay = 30
                if let refused { self.lastError = "Last.fm refused to love a song: \(refused.localizedDescription)" }
                // Changes queued after the sender's last look.
                if self.pendingLoveCount > 0 { self.flushLoves() }
            case .retryLater(let e, _):
                self.lastError = "Couldn't reach Last.fm (\(e.localizedDescription)); will retry."
                self.scheduleLoveRetry()
            case .account(let e, _):
                self.handleAccountError(e)
            case .cancelled:
                break
            }
        }
    }

    private func scheduleLoveRetry() {
        let delay = loveRetryDelay
        loveRetryDelay = min(loveRetryDelay * 2, 15 * 60)
        loveRetryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.flushLoves()
        }
    }

    private func handleAccountError(_ e: LastFMError) {
        if e.requiresReauthorization {
            sessionInvalid = true
            lastError = "Last.fm no longer accepts this session. Connect again to resume scrobbling; plays are kept until then."
        } else if e.isConfigurationError {
            lastError = "Last.fm rejected the API key or secret: \(e.localizedDescription)"
        }
    }
}
