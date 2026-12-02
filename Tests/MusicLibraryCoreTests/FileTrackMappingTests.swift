import Foundation
import Testing
@testable import MusicLibraryCore

@Suite struct FileTrackMappingTests {
    typealias File = FileTrackMapping.File

    @Test func filesSortAsFinderDoes() {
        let files = ["TRK10.WAV", "TRK2.WAV", "TRK1.WAV", "TRK11.WAV", "TRK3.WAV"].map { File(name: $0) }
        #expect(FileTrackMapping.order(files).map { files[$0].name } == ["TRK1.WAV", "TRK2.WAV", "TRK3.WAV", "TRK10.WAV", "TRK11.WAV"])
    }

    @Test func trackTagsWinWhenEveryFileHasADistinctOne() {
        let tagged = [File(name: "b.flac", track: 1), File(name: "a.flac", track: 2), File(name: "c.flac", disc: 2, track: 1)]
        #expect(FileTrackMapping.order(tagged) == [0, 1, 2])
        // A file without a number, or two sharing one: by name.
        let partly = [File(name: "b.flac", track: 1), File(name: "a.flac")]
        #expect(FileTrackMapping.order(partly) == [1, 0])
        let shared = [File(name: "b.flac", track: 1), File(name: "a.flac", track: 1)]
        #expect(FileTrackMapping.order(shared) == [1, 0])
    }

    @Test func filesMapInOrderOntoTheTracks() {
        let files = (1...15).map { File(name: "TRK\($0).WAV", duration: Double(100 + $0)) }.shuffled()
        let tracks: [Double?] = (1...15).map { Double(100 + $0) }
        let map = FileTrackMapping.map(files: files, trackDurations: tracks)
        #expect(map.count == 15)
        for (track, file) in map { #expect(files[file].name == "TRK\(track + 1).WAV") }
    }

    @Test func oneDiscOfASetLinesUpByLength() {
        // Disc 2 of a two-disc set: its four files belong to tracks 5–8, not the first four.
        let tracks: [Double?] = [200, 310, 180, 240, 95, 400, 260, 330]
        let files = [95.4, 399.8, 260.2, 330.0].enumerated().map { File(name: "TRK\($0.offset + 1).WAV", duration: $0.element) }
        let map = FileTrackMapping.map(files: files, trackDurations: tracks)
        #expect(map == [4: 0, 5: 1, 6: 2, 7: 3])
        // Without lengths to compare, from the start.
        #expect(FileTrackMapping.map(files: files.map { File(name: $0.name) }, trackDurations: tracks) == [0: 0, 1: 1, 2: 2, 3: 3])
    }

    @Test func anExtraFileIsLeftOver() {
        // A short lead-in file the ripper saved before the album's three tracks.
        let files = [File(name: "TRK1.WAV", duration: 4), File(name: "TRK2.WAV", duration: 200),
                     File(name: "TRK3.WAV", duration: 180), File(name: "TRK4.WAV", duration: 240)]
        #expect(FileTrackMapping.map(files: files, trackDurations: [200, 180, 240]) == [0: 1, 1: 2, 2: 3])
        #expect(FileTrackMapping.map(files: [], trackDurations: [200]).isEmpty)
        #expect(FileTrackMapping.map(files: files, trackDurations: []).isEmpty)
    }

    @Test func lengthsDifferBeyondThreeSecondsAndTwoPercent() {
        #expect(!FileTrackMapping.lengthsDiffer(200, 202.5))
        #expect(!FileTrackMapping.lengthsDiffer(600, 610)) // under 2% of a long track
        #expect(FileTrackMapping.lengthsDiffer(200, 210))
        #expect(!FileTrackMapping.lengthsDiffer(nil, 210))
    }

    @Test func numberOnlyNamesGiveNoTitle() {
        #expect(FileTrackMapping.title(fromName: "TRK1") == nil)
        #expect(FileTrackMapping.title(fromName: "Track 01") == nil)
        #expect(FileTrackMapping.title(fromName: "07") == nil)
        #expect(FileTrackMapping.title(fromName: "Audio Track-3") == nil)
        #expect(FileTrackMapping.title(fromName: "03 - Culper Ring") == "Culper Ring")
        #expect(FileTrackMapping.title(fromName: "Culper Ring") == "Culper Ring")
    }

    @Test func wavFilesAreSavedAsFLAC() async throws {
        let (root, db, service) = try TestSupport.makeLibrary()
        let source = try await TestSupport.makeAudio(in: try TestSupport.tempDir(), name: "TRK1", ext: "wav")
        let item = try await service.prepare(source)
        var metadata = TrackMetadata.unmatchedDisc(album: "Greatest Hits", artist: "Herbie Hancock", title: "Chameleon", track: 1, of: 9)
        metadata.discNo = 1
        let importer = MatchedFileImporter(tools: TestSupport.tools)
        let work = root.deletingLastPathComponent().appendingPathComponent("work")
        let track = try await importer.importFile(item, metadata: metadata, cover: nil, service: service, workDir: work)
        #expect(track.path == "Music/Herbie Hancock/Greatest Hits/01 - Chameleon.flac")
        #expect(track.format == "flac")
        #expect(abs(track.duration - 1) < 0.05)
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent(track.path).path))
        #expect(FileManager.default.fileExists(atPath: source.path)) // the source is never touched
        // The same file again is a duplicate.
        await #expect(throws: ImportError.self) {
            _ = try await importer.importFile(item, metadata: metadata, cover: nil, service: service, workDir: work)
        }
        #expect(try db.fetchAllTracks().count == 1)
    }

    @Test func otherFormatsAreImportedAsTheyAre() async throws {
        let (_, _, service) = try TestSupport.makeLibrary()
        let source = try await TestSupport.makeAudio(in: try TestSupport.tempDir(), name: "01", ext: "flac")
        let item = try await service.prepare(source)
        let metadata = TrackMetadata.unmatchedDisc(album: "A", artist: "B", title: "C", track: 1, of: 1)
        let track = try await MatchedFileImporter(tools: TestSupport.tools).importFile(
            item, metadata: metadata, cover: nil, service: service, workDir: try TestSupport.tempDir())
        #expect(track.sha256 == item.sha256)
    }
}
