import Foundation

// Artist pictures found by name on Deezer, which needs no account and answers when MusicBrainz is turning requests
// away. A name is all there is to go on, so a picture is taken only when it's clear whose it is.

extension ArtistPhotoParser {
    /// The artist a name means in a Deezer search: named exactly that (ignoring case, accents, punctuation, spacing
    /// and a leading "The"), and with at least twice the fans of any namesake. Nil when there's none, when it could be either of two, or when the one
    /// meant has no picture (never a namesake's instead).
    public static func deezerMatch(_ data: Data, name: String) throws -> DeezerArtist? {
        guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NetworkError.badResponse("Deezer search is not a JSON object")
        }
        if let error = o["error"] as? [String: Any] {
            // Code 4 is "Quota limit exceeded" (50 requests in 5 seconds) and 700 "Service busy", both answered with a 200.
            if let code = error["code"] as? Int, code == 4 || code == 700 { throw NetworkError.http(429, "api.deezer.com") }
            throw NetworkError.badResponse("Deezer: \(error["message"] as? String ?? "error")")
        }
        let wanted = pictureKey(name)
        guard !wanted.isEmpty else { return nil }
        func fans(_ a: [String: Any]) -> Int { max(0, a["nb_fan"] as? Int ?? 0) }
        let named = (o["data"] as? [[String: Any]] ?? [])
            .filter { ($0["name"] as? String).map(pictureKey) == wanted }
            .sorted { fans($0) > fans($1) }
        guard let best = named.first else { return nil }
        // Deezer lists some artists twice ("10,000 Maniacs", "10000 Maniacs"): the one spelled as asked is meant, unless
        // another has more fans.
        let spelled = named.filter { ($0["name"] as? String).map(spelling) == spelling(name) }
        if spelled.count == 1, fans(spelled[0]) == fans(best), fans(best) > 0 { return deezerArtist(spelled[0]) }
        if named.count > 1, fans(named[1]) * 2 > fans(best) || fans(best) == 0 { return nil }
        return deezerArtist(best)
    }

    private static func spelling(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).trimmingCharacters(in: .whitespaces)
    }

    /// "Bruce Hornsby & the Range" and "BRUCE HORNSBY AND THE RANGE" are the same name, as are "B.J. Thomas" and
    /// "BJ Thomas", and "Bangles" and "The Bangles".
    static func pictureKey(_ name: String) -> String {
        var words = TextNormalizer.normalize(name.replacingOccurrences(of: "&", with: " and ")).split(separator: " ")
        if words.count > 1, words[0] == "the" { words.removeFirst() }
        return words.joined()
    }

    /// The 500 px picture of the same artist: a quarter of the large one's size, for thousands of artists.
    static func mediumPicture(_ xl: URL) -> URL {
        URL(string: xl.absoluteString.replacingOccurrences(of: "/1000x1000-", with: "/500x500-")) ?? xl
    }

    /// Credits that aren't an artist, though Deezer has "artists" by these names.
    public static func isArtistName(_ name: String) -> Bool {
        !["", "various", "variousartists", "variosartistas", "varios", "unknownartist", "unknown", "soundtrack",
          "originalsoundtrack", "originalcast"].contains(pictureKey(name))
    }
}

extension ArtistPhotoFinder {
    public struct Picture: Sendable {
        public var data: Data
        public var imageURL: URL
        public var pageURL: URL?
    }

    /// The artist's picture on Deezer; nil when it has none that is surely theirs. Throws when Deezer can't be asked.
    public func picture(named name: String) async throws -> Picture? {
        guard ArtistPhotoParser.isArtistName(name), let url = ArtistPhotoParser.deezerSearchURL(name: name),
              let found = try await get(url), let artist = try ArtistPhotoParser.deezerMatch(found, name: name) else { return nil }
        let image = ArtistPhotoParser.mediumPicture(artist.pictureXL)
        do {
            guard let data = try await get(image) else { return nil }
            return Picture(data: data, imageURL: image, pageURL: artist.link)
        } catch NetworkError.http(403, _) { throw PictureRefused() }
    }

    /// Deezer knows the artist, but its image server refused the picture. That says nothing about the artist: Deezer
    /// hands its pictures out through two networks, DNS choosing one for a couple of minutes, and one of them refuses
    /// some connections (seen on a VPN) whatever they ask for.
    public struct PictureRefused: Error {
        public init() {}
    }

    /// A finder with connections of its own, so a refusing server isn't kept: a new one looks the address up again.
    public static func reconnecting() -> ArtistPhotoFinder {
        let own = OwnSession()
        return ArtistPhotoFinder(get: { try await InfoFetcher.download($0, session: own.session) })
    }

    private final class OwnSession: Sendable {
        let session = URLSession(configuration: .ephemeral)
        deinit { session.finishTasksAndInvalidate() }
    }
}

/// How long the picture queue waits when the image server refuses, before it asks again on a new connection.
public struct PictureRefusals: Sendable {
    static let wait: TimeInterval = 30
    static let maxInARow = 40

    private var inARow = 0

    public init() {}

    public mutating func gotPicture() { inARow = 0 }

    /// Seconds to wait; nil after about 20 minutes of nothing else, when the rest is left for the next sync.
    public mutating func refused() -> TimeInterval? {
        inARow += 1
        return inARow < Self.maxInARow ? Self.wait : nil
    }
}

extension ArtistInfo {
    /// How long an artist Deezer had no picture of is left alone.
    public static let pictureRetry: TimeInterval = 90 * 86_400

    /// Holds a picture (or that there was none) until the rest is fetched: dated 1970, so it still counts as missing.
    public static func pictureOnly(name: String) -> ArtistInfo {
        var info = ArtistInfo(name: name)
        info.fetchedAt = Date(timeIntervalSince1970: 0)
        return info
    }

    public var isPictureOnly: Bool { fetchedAt.timeIntervalSince1970 <= 0 }

    public func needsPictureCheck(now: Date = Date()) -> Bool {
        pictureCheckedAt.map { now.timeIntervalSince($0) > Self.pictureRetry } ?? true
    }

    /// Newly fetched info, keeping the picture already there (and its credit) when it brought none of its own.
    public func keepingPicture(of old: ArtistInfo?) -> ArtistInfo {
        guard let old else { return self }
        var info = self
        info.pictureCheckedAt = old.pictureCheckedAt
        if info.imageURL == nil { (info.imageURL, info.imageCreditURL) = (old.imageURL, old.imageCreditURL) }
        return info
    }

    /// Who the downloaded photo is from ("Photo: …").
    public var imageCredit: (label: String, url: URL?)? {
        guard let url = imageCreditURL else { return nil }
        let host = url.host?.lowercased() ?? ""
        return (host == "deezer.com" || host.hasSuffix(".deezer.com") ? "Deezer" : "Wikimedia Commons", url)
    }
}
