import Foundation
import Testing
@testable import MusicLibraryCore

@Suite struct ArtistPictureTests {
    private func search(_ artists: [(String, Int, Bool)]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["data": artists.enumerated().map { i, a in
            ["id": i + 1, "name": a.0, "nb_fan": a.1, "nb_album": 3, "link": "https://www.deezer.com/artist/\(i + 1)",
             "picture_medium": "https://cdn-images.dzcdn.net/images/artist/\(a.2 ? "abc" : "")/250x250.jpg",
             "picture_xl": "https://cdn-images.dzcdn.net/images/artist/\(a.2 ? "abc\(i + 1)" : "")/1000x1000-80.jpg"] as [String: Any]
        }])
    }
    private func match(_ name: String, _ artists: [(String, Int, Bool)]) throws -> Int? {
        try ArtistPhotoParser.deezerMatch(try search(artists), name: name)?.id
    }

    @Test func takesOnlyTheNameItself() throws {
        #expect(try match("CIUDAD JARDÍN", [("Ciudad Jardin", 191, true)]) == 1)
        #expect(try match("Alisha’s Attic", [("Alisha's Attic", 1374, true)]) == 1)
        #expect(try match("Bruce Hornsby and the Range", [("Bruce Hornsby & The Range", 6655, true)]) == 1)
        #expect(try match("Bangles", [("The Bangles", 119_284, true), ("Cyndi Lauper", 1_068_418, true)]) == 1)
        #expect(try match("BJ Thomas", [("B. J. Thomas", 2377, true), ("B.J. Thomas", 7069, true)]) == 2)
        #expect(try match("The The", [("The The", 9, true)]) == 1)
        #expect(try match("Henry Mancini", [("Henry Mancini & His Orchestra", 12378, true)]) == nil)
        #expect(try match("Prince", []) == nil && match("!!!", [("???", 9, true)]) == nil)
    }

    @Test func namesakesNeedAClearWinner() throws {
        #expect(try match("Sade", [("Sade", 351, true), ("Sade", 1_478_752, true)]) == 2)
        // Two spelled the same are two artists until one is far better known; so are two spelled another way.
        #expect(try match("Jr. Walker", [("Jr. Walker", 13, true), ("JR. Walker", 7, true)]) == nil)
        #expect(try match("J.R. Walker", [("Jr. Walker", 13, true), ("JR Walker", 7, true)]) == nil)
        #expect(try match("Nobody", [("Nobody", 0, true), ("Nobody", 0, true)]) == nil)
        // The same band listed twice: the spelling asked for wins, unless the other is better known.
        let maniacs = [("10,000 Maniacs", 8380, true), ("10000 Maniacs", 4451, true)]
        #expect(try match("10,000 MANIACS", maniacs) == 1 && match("10000 Maniacs", maniacs) == nil)
        // The one meant has no picture: never the namesake's.
        #expect(try match("Sade", [("Sade", 351, true), ("Sade", 1_478_752, false)]) == nil)
    }

    @Test func aBusyDeezerIsAskedAgain() throws {
        let busy = Data(#"{"error":{"type":"Exception","message":"Quota limit exceeded","code":4}}"#.utf8)
        #expect { try ArtistPhotoParser.deezerMatch(busy, name: "ABBA") } throws: { InfoRetry.isPassing($0) }
        let odd = Data(#"{"error":{"type":"ParameterException","message":"Wrong parameter","code":500}}"#.utf8)
        #expect { try ArtistPhotoParser.deezerMatch(odd, name: "ABBA") } throws: { !InfoRetry.isPassing($0) }
    }

    @Test func findsAndDownloadsThePicture() async throws {
        let found = try search([("ABBA", 5, true)])
        let finder = ArtistPhotoFinder { url in url.host == "api.deezer.com" ? found : Data(url.path.utf8) }
        let p = try #require(try await finder.picture(named: "Abba"))
        #expect(p.data == Data("/images/artist/abc1/500x500-80.jpg".utf8) && p.pageURL?.absoluteString == "https://www.deezer.com/artist/1")
        for name in ["Various Artists", ""] {
            let none = try await finder.picture(named: name)
            #expect(none == nil)
        }
    }

    @Test func aRefusedPictureIsNotNoPicture() async throws {
        let found = try search([("ABBA", 10, true)])
        func finder(image code: Int) -> ArtistPhotoFinder {
            ArtistPhotoFinder(get: { url in
                if url.host == "api.deezer.com" { return found }
                throw NetworkError.http(code, url.absoluteString)
            })
        }
        await #expect(throws: ArtistPhotoFinder.PictureRefused.self) { try await finder(image: 403).picture(named: "ABBA") }
        await #expect(throws: NetworkError.self) { try await finder(image: 503).picture(named: "ABBA") }
        // Deezer's search refusing is not the image server's doing.
        await #expect(throws: NetworkError.self) {
            try await ArtistPhotoFinder(get: { throw NetworkError.http(403, $0.absoluteString) }).picture(named: "ABBA")
        }
    }

    @Test func refusalsWaitThenGiveUpUntilTheNextSync() {
        var r = PictureRefusals()
        for _ in 1..<PictureRefusals.maxInARow { #expect(r.refused() == PictureRefusals.wait) }
        #expect(r.refused() == nil)
        r.gotPicture()
        #expect(r.refused() == PictureRefusals.wait)
    }

    @Test func infoKeepsThePictureItDidNotBring() throws {
        var old = ArtistInfo.pictureOnly(name: "ABBA")
        old.imageURL = URL(string: "https://cdn-images.dzcdn.net/a.jpg")
        old.imageCreditURL = URL(string: "https://www.deezer.com/artist/1")
        old.pictureCheckedAt = Date()
        #expect(old.isPictureOnly && !old.needsPictureCheck() && ArtistInfo(name: "x").needsPictureCheck())
        let bare = ArtistInfo(name: "ABBA").keepingPicture(of: old)
        #expect(!bare.isPictureOnly && bare.imageURL == old.imageURL && bare.imageCredit?.label == "Deezer" && bare.pictureCheckedAt != nil)
        var own = ArtistInfo(name: "ABBA")
        own.imageURL = URL(string: "https://upload.wikimedia.org/b.jpg")
        own.imageCreditURL = URL(string: "https://commons.wikimedia.org/wiki/File:b.jpg")
        #expect(own.keepingPicture(of: old).imageCredit?.label == "Wikimedia Commons")
    }

    /// Info saved by earlier versions has no picture date.
    @Test func readsInfoSavedBefore() throws {
        var o = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(ArtistInfo(name: "ABBA"))) as? [String: Any])
        o["pictureCheckedAt"] = nil
        let info = try JSONDecoder().decode(ArtistInfo.self, from: JSONSerialization.data(withJSONObject: o))
        #expect(info.name == "ABBA" && info.needsPictureCheck())
    }
}
