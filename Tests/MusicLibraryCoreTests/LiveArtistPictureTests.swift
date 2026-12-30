import Foundation
import Testing
@testable import MusicLibraryCore

/// Opt-in (`MUSICLIB_LIVE_TESTS=1 swift test --filter LiveArtistPictureTests`): real pictures from Deezer.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["MUSICLIB_LIVE_TESTS"] == "1"))
struct LiveArtistPictureTests {
    /// Deezer's image server refuses some connections: that has to come out as a refusal, never as "no picture".
    @Test func downloadsPictures() async throws {
        let finder = ArtistPhotoFinder.reconnecting()
        for name in ["ABBA", "Aerosmith", "Bee Gees", "Barry Manilow"] {
            do {
                let picture = try #require(try await finder.picture(named: name))
                #expect(picture.data.count > 5_000)
                print("live: \(name) \(picture.data.count) bytes")
            } catch is ArtistPhotoFinder.PictureRefused { print("live: \(name) refused") }
        }
    }
}
