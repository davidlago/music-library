import AppKit
import MusicLibraryCore
import MusicLibraryUI
import SwiftUI

/// Import Files… / Import a Transfer… on a copy's page: files ripped or transferred outside the app (an external CD
/// ripper's "TRK1.WAV", "TRK2.WAV"…) matched to the tracks of the copy's release, then imported as its digital copy,
/// tagged as those tracks. The track list is the copy's MusicBrainz or Discogs release, else its album info's; with
/// none, the files are the tracks and their titles are typed. WAV and AIFF are saved as FLAC.
@MainActor @Observable
final class MatchedFileImport {
    struct FileEntry: Identifiable {
        let id: Int
        let url: URL
        var item: ImportItem?
        var error: String?
        var name: String { url.lastPathComponent }
        var duration: Double? { item?.duration }
    }

    enum TrackListSource { case musicBrainz, discogs, albumInfo, files }

    enum RowState: Equatable { case importing, done, skipped(String), failed(String) }

    let itemID: String
    private(set) var files: [FileEntry] = []
    /// The release the tracks are from (nil: typed titles for the files).
    private(set) var release: ReleaseInfo?
    private(set) var listSource: TrackListSource = .files
    /// The release's tracks, or one per file with a title to type.
    var tracks: [ReleaseTrack] = []
    /// Track index → file id.
    private(set) var assignment: [Int: Int] = [:]
    var source: DigitalSource = .rip
    private(set) var states: [Int: RowState] = [:]
    /// What's being read while the sheet loads; nil once it's ready.
    private(set) var loadingStatus: String? = "Reading the files…"
    /// Why the release's own track list isn't shown.
    private(set) var releaseNote: String?
    private(set) var isImporting = false
    private(set) var finished = false
    private(set) var summary: String?
    @ObservationIgnored private var task: Task<Void, Never>?

    init(itemID: String) { self.itemID = itemID }

    var readableFiles: [FileEntry] { files.filter { $0.item != nil } }
    var unreadableFiles: [FileEntry] { files.filter { $0.item == nil } }
    var unassignedFiles: [FileEntry] {
        let used = Set(assignment.values)
        return readableFiles.filter { !used.contains($0.id) }
    }
    var mappedCount: Int { assignment.count }
    var encodesToFLAC: Bool { assignment.values.contains { MatchedFileImporter.encodesToFLAC(files[$0].url) } }
    var discs: [Int] { Array(Set(tracks.map(\.discNo))).sorted() }
    var titlesAreTyped: Bool { listSource == .files }

    func file(for track: Int) -> FileEntry? { assignment[track].map { files[$0] } }

    // MARK: Loading

    func load(model: AppModel, urls: [URL]) async {
        guard files.isEmpty, let item = model.item(id: itemID), let service = model.importService else {
            if model.importService == nil { loadingStatus = nil; summary = "No library is open." }
            return
        }
        source = item.medium.isPhysical ? .rip : .download
        let found = ImportService.discover(urls)
        files = found.enumerated().map { FileEntry(id: $0.offset, url: $0.element) }
        async let list = trackList(for: item, model: model)
        for i in files.indices {
            loadingStatus = "Reading \(files[i].name) (\(i + 1) of \(files.count))…"
            do {
                files[i].item = try await service.prepare(files[i].url)
            } catch {
                files[i].error = error.localizedDescription
            }
        }
        loadingStatus = "Looking up the track list…"
        let (release, from, note) = await list
        self.release = release
        listSource = from
        releaseNote = note
        if let release {
            tracks = release.tracks
        } else {
            let ordered = FileTrackMapping.order(readableFiles.map(Self.mappingFile))
            let readable = readableFiles
            tracks = ordered.enumerated().map { n, index in
                let file = readable[index]
                let tagged = file.item?.tags.title.trimmingCharacters(in: .whitespaces) ?? ""
                let title = tagged.isEmpty ? FileTrackMapping.title(fromName: file.url.deletingPathExtension().lastPathComponent) ?? "" : tagged
                return ReleaseTrack(recordingId: "", title: title, artist: item.artist, discNo: 1, trackNo: n + 1,
                                    trackTotal: ordered.count, durationSeconds: file.duration)
            }
        }
        matchInOrder()
        loadingStatus = nil
    }

    private static func mappingFile(_ file: FileEntry) -> FileTrackMapping.File {
        FileTrackMapping.File(name: file.name, duration: file.duration, disc: file.item?.tags.discNo, track: file.item?.tags.trackNo)
    }

    private func trackList(for item: CollectionItem, model: AppModel) async -> (ReleaseInfo?, TrackListSource, String?) {
        var note: String?
        if let id = item.releaseID {
            do { return (try await model.musicBrainz.fetchRelease(id: id), .musicBrainz, nil) } catch {
                note = "The track list couldn't be downloaded from MusicBrainz: \(error.localizedDescription)"
            }
        } else if let id = item.discogsReleaseID {
            do { return (try await model.discogs.release(id: id).releaseInfo, .discogs, nil) } catch {
                note = "The track list couldn't be downloaded from Discogs: \(error.localizedDescription)"
            }
        }
        if let list = model.albumInfo.infos[item.albumKey]?.tracklist, !list.isEmpty {
            return (Self.release(item: item, tracklist: list), .albumInfo, note.map { $0 + " The album info's track list is used instead." })
        }
        return (nil, .files, note ?? (item.releaseID == nil && item.discogsReleaseID == nil
            ? "This copy has no edition, so there's no track list: type the titles, or pick its edition with Change Edition… on its page first."
            : nil))
    }

    /// The album info's track list as a release without IDs, named as the copy.
    static func release(item: CollectionItem, tracklist: [TracklistEntry]) -> ReleaseInfo {
        let counts = Dictionary(grouping: tracklist, by: \.disc).mapValues(\.count)
        let tracks = tracklist.map { e in
            ReleaseTrack(recordingId: e.recordingId, title: e.title, artist: e.artist.isEmpty ? item.artist : e.artist,
                         discNo: e.disc, trackNo: e.number, trackTotal: counts[e.disc] ?? tracklist.count,
                         durationSeconds: e.duration, numberLabel: e.position ?? "")
        }
        return ReleaseInfo(id: "", releaseGroupId: item.releaseGroupID, album: item.album, albumArtist: item.artist,
                           date: nil, year: item.year, originalYear: nil, discTotal: counts.keys.max() ?? 1, tracks: tracks)
    }

    // MARK: Matching

    /// The files in order (by their track tags, else by name) onto the tracks, lined up by length when the counts differ.
    func matchInOrder() {
        let readable = readableFiles
        let map = FileTrackMapping.map(files: readable.map(Self.mappingFile), trackDurations: tracks.map(\.durationSeconds))
        assignment = map.mapValues { readable[$0].id }
    }

    func clearMatches() { assignment = [:] }

    /// Gives a track a file (nil: none); a file is only ever one track's.
    func assign(_ fileID: Int?, to track: Int) {
        if let fileID {
            for (t, f) in assignment where f == fileID && t != track { assignment[t] = nil }
            assignment[track] = fileID
        } else {
            assignment[track] = nil
        }
    }

    /// "TRK3.WAV is 0:42 longer than this track", when the lengths are too far apart for it to be its rip.
    func lengthWarning(for track: Int) -> String? {
        guard let file = file(for: track), FileTrackMapping.lengthsDiffer(tracks[track].durationSeconds, file.duration),
              let a = tracks[track].durationSeconds, let b = file.duration else { return nil }
        return "\(file.name) is \(formatTime(abs(b - a))) \(b > a ? "longer" : "shorter") than this track"
    }

    /// "1", "A1", "2-3".
    func position(of track: Int) -> String {
        let t = tracks[track]
        if !t.numberLabel.isEmpty { return t.numberLabel }
        return discs.count > 1 ? "\(t.discNo)-\(t.trackNo)" : "\(t.trackNo)"
    }

    // MARK: Importing

    func start(model: AppModel) {
        guard !isImporting, !finished, let item = model.item(id: itemID), let service = model.importService else { return }
        isImporting = true
        summary = nil
        states = [:]
        let jobs = assignment.sorted { $0.key < $1.key }
        let release = self.release
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("MusicLibrary-Files-\(UUID().uuidString)")
        let importer = MatchedFileImporter(tools: model.tools)
        task = Task {
            let cover = await model.coverData(for: item, release: release)
            var imported = 0, already = 0, failed = 0
            for (index, fileID) in jobs {
                if Task.isCancelled { break }
                guard let prepared = files[fileID].item else { continue }
                if let existing = prepared.duplicateOf {
                    states[index] = .skipped("Already in your digital collection")
                    already += 1
                    link(model, existing)
                    continue
                }
                states[index] = .importing
                do {
                    let track = try await importer.importFile(prepared, metadata: metadata(for: index, item: item, tags: prepared.tags),
                                                              cover: cover, service: service, workDir: work)
                    states[index] = .done
                    imported += 1
                    link(model, track)
                } catch is CancellationError {
                    states[index] = nil
                    break
                } catch ImportError.duplicate {
                    states[index] = .skipped("Already in your digital collection")
                    already += 1
                } catch {
                    states[index] = .failed(error.localizedDescription)
                    failed += 1
                }
            }
            try? FileManager.default.removeItem(at: work)
            if imported > 0 { model.reloadLibrary() }
            isImporting = false
            finished = !Task.isCancelled
            var parts = ["Imported \(imported) \(imported == 1 ? "track" : "tracks")"]
            if already > 0 { parts.append("\(already) already in your digital collection") }
            if failed > 0 { parts.append("\(failed) failed") }
            summary = parts.joined(separator: ", ") + (Task.isCancelled ? ". Stopped." : ".")
        }
    }

    func stop() { task?.cancel() }

    private func metadata(for index: Int, item: CollectionItem, tags: TrackMetadata) -> TrackMetadata {
        let track = tracks[index]
        if let release {
            var m = tags
            release.apply(track, to: &m)
            return m
        }
        var m = TrackMetadata.unmatchedDisc(album: item.album, artist: item.artist,
                                            title: track.title.trimmingCharacters(in: .whitespaces),
                                            track: track.trackNo, of: tracks.count)
        m.year = item.year
        m.genre = tags.genre
        return m
    }

    /// The copy is digitized once a track is imported: its digital copy is that album, made from it (or, for a
    /// download, the download itself). Only when the song is under its album key, or it has no music of its own yet.
    private func link(_ model: AppModel, _ track: Track) {
        guard let current = model.item(id: itemID), current.isEditable else { return }
        let key = SearchIndex.albumKey(album: track.album, artist: track.effectiveAlbumArtist)
        guard current.albumKey == key || model.collection.libraryTracks(current).isEmpty else { return }
        let source: DigitalSource = current.medium.isPhysical ? self.source : .download
        guard current.albumKey != key || current.digitalSource != source else { return }
        model.changeItem(id: itemID) {
            $0.albumKey = key
            $0.digitalSource = source
        }
    }
}

struct MatchedFileImportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let itemID: String
    let urls: [URL]
    @State private var session: MatchedFileImport

    init(itemID: String, urls: [URL]) {
        self.itemID = itemID
        self.urls = urls
        _session = State(initialValue: MatchedFileImport(itemID: itemID))
    }

    var body: some View {
        Group {
            if let item = model.item(id: itemID) {
                VStack(spacing: 0) {
                    header(item)
                    Divider()
                    content
                    Divider()
                    footer(item)
                }
            } else {
                EmptyState("Copy Not Found", systemImage: "books.vertical",
                           description: Text("This copy was removed from what you own."))
            }
        }
        .frame(width: 800, height: 660)
        .task { await session.load(model: model, urls: urls) }
        .onDisappear { session.stop() }
    }

    // MARK: Header

    private func header(_ item: CollectionItem) -> some View {
        HStack(alignment: .top, spacing: 14) {
            CopyArt(mark: model.collection.mark(item: item), url: model.coverURL(for: item), width: 64,
                    revision: model.coverRevision, title: item.album)
            VStack(alignment: .leading, spacing: 4) {
                Kicker(item.medium == .vinyl ? "Import a Transfer" : "Import Files")
                HStack(spacing: 8) {
                    Text(item.album.isEmpty ? "Unknown Album" : item.album)
                        .font(AppFont.display(22, weight: .heavy)).lineLimit(1)
                    if let s = item.sticker { StickerPill(sticker: s, size: 10) }
                }
                if !item.artist.isEmpty { Text(item.artist).foregroundStyle(.secondary).lineLimit(1) }
                if session.loadingStatus == nil, !session.files.isEmpty {
                    Text(intro).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if let note = session.releaseNote {
                    Label(note, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
    }

    private var intro: String {
        let files = session.readableFiles.count
        let fileText = files == 1 ? "1 file" : "\(files) files"
        switch session.listSource {
        case .files:
            return "\(fileText), in order. Type each track's title; the album and artist are this copy's."
        case .musicBrainz, .discogs, .albumInfo:
            let from = session.listSource == .musicBrainz ? "MusicBrainz" : session.listSource == .discogs ? "Discogs" : "the album info"
            let tracks = session.tracks.count == 1 ? "1 track" : "\(session.tracks.count) tracks"
            return "\(fileText) for \(tracks) from \(from), matched in order. Pick a different file for any track the lengths don't agree on."
        }
    }

    // MARK: Rows

    @ViewBuilder
    private var content: some View {
        if let status = session.loadingStatus {
            VStack { Spacer(); ProgressView(status).controlSize(.small); Spacer() }.frame(maxWidth: .infinity)
        } else if session.readableFiles.isEmpty {
            EmptyState("No Audio Files", systemImage: "waveform.slash",
                       description: Text(session.summary ?? "None of the chosen files could be read as audio."))
        } else {
            VStack(spacing: 0) {
                columnHeaders
                List {
                    ForEach(session.discs, id: \.self) { disc in
                        let rows = session.tracks.indices.filter { session.tracks[$0].discNo == disc }
                        if session.discs.count > 1 {
                            Section { ForEach(rows, id: \.self) { row($0) } } header: { ListHeader("Disc \(disc)") }
                        } else {
                            ForEach(rows, id: \.self) { row($0) }
                        }
                    }
                    leftovers
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
        }
    }

    private enum Width {
        static let position: CGFloat = 36
        static let length: CGFloat = 52
        static let file: CGFloat = 230
        static let status: CGFloat = 22
    }

    private var columnHeaders: some View {
        HStack(spacing: 10) {
            Text("#").frame(width: Width.position, alignment: .trailing)
            Text("TRACK").frame(maxWidth: .infinity, alignment: .leading)
            Text("TIME").frame(width: Width.length, alignment: .trailing)
            Text("FILE").frame(width: Width.file, alignment: .leading)
            Text("TIME").frame(width: Width.length, alignment: .trailing)
            Spacer().frame(width: Width.status, height: 1)
        }
        .font(AppFont.label(10)).tracking(1).foregroundStyle(.secondary)
        .lineLimit(1)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 28).padding(.top, 10).padding(.bottom, 4)
    }

    private func row(_ index: Int) -> some View {
        @Bindable var session = session
        let track = session.tracks[index]
        let file = session.file(for: index)
        let locked = session.isImporting || session.finished
        return HStack(spacing: 10) {
            Text(session.position(of: index)).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: Width.position, alignment: .trailing)
            Group {
                if session.titlesAreTyped {
                    TextField("Title", text: $session.tracks[index].title, prompt: Text("Track \(track.trackNo)"))
                        .textFieldStyle(.roundedBorder).disabled(locked)
                } else {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title).lineLimit(1)
                        if let artist = session.release?.albumArtist, !track.artist.isEmpty, track.artist != artist {
                            Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(track.durationSeconds.map(formatTime) ?? "—").monospacedDigit().foregroundStyle(.secondary)
                .frame(width: Width.length, alignment: .trailing)
            Picker("File", selection: Binding(get: { session.assignment[index] }, set: { session.assign($0, to: index) })) {
                Text("None").tag(Int?.none)
                Divider()
                ForEach(session.readableFiles) { f in
                    Text("\(f.name)  \(f.duration.map(formatTime) ?? "")").tag(Optional(f.id))
                }
            }
            .labelsHidden()
            .disabled(locked)
            .frame(width: Width.file)
            Text(file?.duration.map(formatTime) ?? "").monospacedDigit()
                .foregroundStyle(session.lengthWarning(for: index) == nil ? Color.secondary : Color.orange)
                .frame(width: Width.length, alignment: .trailing)
            // A fixed slot, so a row with a mark lines up with the rows without one.
            Color.clear.frame(width: Width.status, height: 16).overlay { status(index, file: file) }
        }
        .padding(.vertical, 2)
        .opacity(file == nil && !locked ? 0.6 : 1)
    }

    @ViewBuilder
    private func status(_ index: Int, file: MatchedFileImport.FileEntry?) -> some View {
        switch session.states[index] {
        case .importing:
            ProgressView().controlSize(.small)
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).help("Imported")
        case .skipped(let why):
            Image(systemName: "minus.circle").foregroundStyle(.secondary).help(why)
        case .failed(let why):
            Image(systemName: "xmark.octagon.fill").foregroundStyle(.red).help(why)
        case nil:
            if file?.item?.duplicateOf != nil {
                Image(systemName: "doc.on.doc").foregroundStyle(.secondary).help("Already in your digital collection: it won't be imported again")
            } else if let warning = session.lengthWarning(for: index) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).help(warning)
            }
        }
    }

    @ViewBuilder
    private var leftovers: some View {
        let unassigned = session.unassignedFiles
        let unreadable = session.unreadableFiles
        if !unassigned.isEmpty || !unreadable.isEmpty {
            Section {
                if !unassigned.isEmpty {
                    Text("Not imported: " + unassigned.map(\.name).joined(separator: ", "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(unreadable) { f in
                    Label("\(f.name) couldn't be read: \(f.error ?? "unknown error")", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange)
                }
            } header: { ListHeader("Other Files") }
        }
    }

    // MARK: Footer

    private func footer(_ item: CollectionItem) -> some View {
        @Bindable var session = session
        return VStack(alignment: .leading, spacing: 10) {
            if item.medium.isPhysical, session.loadingStatus == nil, !session.finished {
                Picker("These files were", selection: $session.source) {
                    Text(item.medium == .cd ? "Ripped from this CD" : item.medium == .vinyl ? "Digitized from this record" : "Digitized from this copy")
                        .tag(DigitalSource.rip)
                    Text("Came with it as a download").tag(DigitalSource.download)
                }
                .pickerStyle(.radioGroup).horizontalRadioGroupLayout()
                .disabled(session.isImporting)
            }
            HStack(spacing: 10) {
                if let summary = session.summary {
                    Text(summary).font(.callout).foregroundStyle(.secondary)
                } else if session.isImporting {
                    ProgressView().controlSize(.small)
                    Text(progressText).font(.callout).foregroundStyle(.secondary)
                } else if session.loadingStatus == nil, !session.readableFiles.isEmpty {
                    Button("Use the Import Page") {
                        let urls = self.urls
                        dismiss()
                        model.importOnImportPage(urls, for: item)
                    }
                    .help("Look up each file on MusicBrainz on its own instead, on the Import page")
                    Button("Match in Order") { session.matchInOrder() }
                        .help("Match the files to the tracks again, in order")
                    Button("Clear") { session.clearMatches() }.disabled(session.mappedCount == 0)
                    if session.encodesToFLAC {
                        Text("WAV and AIFF are saved as FLAC.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if session.finished {
                    Button("Done") { dismiss() }.buttonStyle(.prominent).keyboardShortcut(.defaultAction)
                } else if session.isImporting {
                    Button("Stop") { session.stop() }.keyboardShortcut(.cancelAction)
                } else {
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button(importTitle) { session.start(model: model) }
                        .buttonStyle(.prominent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(session.loadingStatus != nil || session.mappedCount == 0)
                }
            }
        }
        .padding(16)
    }

    private var importTitle: String {
        if session.loadingStatus != nil { return "Import" }
        return session.mappedCount == 1 ? "Import 1 Track" : "Import \(session.mappedCount) Tracks"
    }

    private var progressText: String {
        let done = session.states.values.filter { $0 != .importing }.count
        return "Importing \(min(done + 1, session.mappedCount)) of \(session.mappedCount)…"
    }
}
