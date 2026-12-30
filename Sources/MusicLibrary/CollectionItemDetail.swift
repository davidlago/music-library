import AppKit
import MusicLibraryCore
import MusicLibraryUI
import SwiftUI

/// An item's page: its case or sleeve with the label, its digital copy, the release's tracks (from the album info
/// cache, the library's songs playable, a record's sides shown), the details of your copy, your other copies of the
/// album and what's known about it. It works for every item, with or without songs in the library, and never
/// dismisses itself for lack of tracks.
struct CollectionItemDetail: View {
    @Environment(AppModel.self) private var model
    let id: String
    @State private var cover: NSImage?
    @State private var hoveringCover = false
    @State private var coverDropTargeted = false
    @State private var descriptionExpanded = false

    var body: some View {
        if let item = model.item(id: id) {
            page(item)
        } else {
            EmptyState("Copy Not Found", systemImage: "books.vertical",
                                   description: Text("This copy was removed from what you own."))
        }
    }

    private func page(_ item: CollectionItem) -> some View {
        let info = model.albumInfo.infos[item.albumKey]
        let coverURL = model.coverURL(for: item)
        return GeometryReader { geo in
            ZStack {
                AlbumBackdrop(image: cover)
                if geo.size.width >= 920 {
                    HStack(alignment: .top, spacing: 0) {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 24) {
                                hero(item, info, coverSize: min(340, geo.size.width * 0.42 - 56))
                                digitalCopy(item)
                                worth(item)
                                yourCopy(item)
                                otherCopies(item)
                            }
                            .padding(28)
                        }
                        .frame(width: min(480, geo.size.width * 0.44))
                        ScrollView {
                            VStack(alignment: .leading, spacing: 26) {
                                tracks(item, info)
                                about(item, info)
                            }
                            .padding(.vertical, 28).padding(.trailing, 28).padding(.leading, 4)
                        }
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            hero(item, info, coverSize: min(300, geo.size.width - 48))
                            digitalCopy(item)
                            worth(item)
                            tracks(item, info)
                            yourCopy(item)
                            otherCopies(item)
                            about(item, info)
                        }
                        .padding(24)
                    }
                }
            }
        }
        .radioDJ { [model, item] in model.radioDJSubject(item: item) }
        .navigationTitle(item.album.isEmpty ? "Unknown Album" : item.album)
        .toolbar {
            ToolbarItem {
                Button { model.updateFromPage(item) } label: { Label("Update Album Info", systemImage: "arrow.clockwise") }
                    .disabled(item.album.isEmpty || model.albumInfo.current == item.albumKey || model.chartLookup.isLooking(item.id))
                    .help("Download the latest description, rating, links, track list and chart positions")
            }
        }
        .task(id: item.id) { model.ensureAlbumInfo(for: item) }
        // What it's worth, read again when it's more than a day old or the copy's grade changed.
        .task(id: "\(item.id)|\(item.mediaGrade?.rawValue ?? "")|\(item.discogsReleaseID ?? 0)") { model.values.price(item) }
        .task(id: "\(coverURL?.path ?? "")|\(model.coverRevision)") {
            guard let coverURL else { cover = nil; return }
            let data = await Task.detached { try? Data(contentsOf: coverURL) }.value
            cover = data.flatMap(NSImage.init(data:))
        }
    }

    // MARK: Hero

    private func hero(_ item: CollectionItem, _ info: AlbumInfo?, coverSize: CGFloat) -> some View {
        let state = model.collection.digitalState(item)
        let album = model.linkedAlbum(for: item)
        return VStack(alignment: .leading, spacing: 10) {
            coverArt(item, size: coverSize).padding(.bottom, 10)
            Kicker(item.sticker.map { "\(item.medium.name) #\($0.number)" } ?? item.medium.name)
            PageTitle(item.album.isEmpty ? "Unknown Album" : item.album, size: 46, lineLimit: 4)
                .textSelection(.enabled)
            artistButton(item)
            if let meta = metaLine(item) { Text(meta).font(.callout).foregroundStyle(AppColor.muted).textSelection(.enabled) }
            if let info, let rating = info.rating { RatingView(rating: rating, votes: info.ratingVotes) }
            let genres = CollectionGenres.merged(item.genres, info?.genres ?? [])
            if !genres.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(genres, id: \.self) { g in
                        TagChip(g.capitalized, tint: AppColor.tag(g))
                    }
                }
            }
            HStack(spacing: 10) {
                if state.hasMusic {
                    Button { model.play(item: item) } label: { Label("Play", systemImage: "play.fill").frame(minWidth: 70) }
                        .buttonStyle(.prominent)
                    Button { model.play(item: item, shuffled: true) } label: { Label("Shuffle", systemImage: "shuffle") }
                        .buttonStyle(.outline)
                } else {
                    sampleButtons(item, info)
                }
                if let album {
                    Button("Open Album") { model.navigationPath.append(album) }
                        .buttonStyle(.outline)
                        .help("Go to the album in your digital collection")
                }
                moreMenu(item, album: album)
            }
            .controlSize(.large)
            .padding(.top, 6)
            HStack(spacing: 18) {
                if model.canSpin(item) {
                    SpinThisLink(isVinyl: item.medium == .vinyl, spinning: model.spins.isSpinning(itemID: item.id)) { model.spin(item) }
                }
                if !model.isSampleLibrary, !item.album.isEmpty {
                    AppleMusicAlbumLink(pages: model.appleMusic, query: appleMusicQuery(item, info))
                }
            }
            shelfNeighbors(item).padding(.top, 4)
        }
    }

    /// The case or sleeve, with "Change Cover…" on hover; dropping an image on it opens the cover sheet with it.
    private func coverArt(_ item: CollectionItem, size: CGFloat) -> some View {
        CopyArt(mark: model.collection.mark(item: item), url: model.coverURL(for: item), width: size,
                revision: model.coverRevision, title: item.album, iCloud: model.offload.placement(model.collection.libraryTracks(item)))
            .overlay(alignment: .bottomTrailing) {
                if hoveringCover, item.isEditable {
                    Button { changeCover(item) } label: { Label("Change Cover…", systemImage: "photo") }
                        .controlSize(.small)
                        .padding(14)
                }
            }
            .overlay {
                if coverDropTargeted {
                    RoundedRectangle(cornerRadius: JewelCase<EmptyView>.cornerRadius(width: size)).strokeBorder(AppColor.accent, lineWidth: 3)
                }
            }
            .onHover { hoveringCover = $0 }
            .contextMenu {
                if item.isEditable { Button("Change Cover…") { changeCover(item) } }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard item.isEditable, let url = urls.first, url.isFileURL,
                      let data = try? Data(contentsOf: url), NSImage(data: data) != nil else { return false }
                model.collectionSheet = .cover(itemID: item.id, request: CoverSheetRequest(image: data, source: url.lastPathComponent))
                return true
            } isTargeted: { coverDropTargeted = $0 }
    }

    private func changeCover(_ item: CollectionItem) {
        model.collectionSheet = .cover(itemID: item.id, request: CoverSheetRequest())
    }

    @ViewBuilder
    private func artistButton(_ item: CollectionItem) -> some View {
        let name = item.artist.isEmpty ? "Unknown Artist" : item.artist
        if item.artist.isEmpty {
            Text(name).font(AppFont.serif(22).italic()).foregroundStyle(AppColor.accent)
        } else {
            Button { model.showArtist(named: item.artist) } label: {
                HStack(spacing: 8) {
                    ArtistPhoto(name: item.artist, size: 26)
                    Text(name).font(AppFont.serif(22).italic()).foregroundStyle(AppColor.accent)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(AppColor.muted)
                }
            }
            .buttonStyle(.plain)
            .help("Go to \(name)")
        }
    }

    /// "1959 · 12″ Vinyl · Columbia CL 1355 · US · VG+ / VG".
    private func metaLine(_ item: CollectionItem) -> String? {
        let label = [item.recordLabel, item.catalogNumber].compactMap { $0 }.joined(separator: " ")
        let parts = [item.releasedOn?.text ?? item.year.map(String.init), item.formatDetail, label.isEmpty ? nil : label,
                     item.country.map(LabelsCard.countryName),
                     GradeText.pair(media: item.mediaGrade, sleeve: item.sleeveGrade), item.rating.map { "Rated \($0)/10" }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func moreMenu(_ item: CollectionItem, album: AlbumSummary?) -> some View {
        Menu {
            if item.isEditable {
                Button("Change Cover…") { changeCover(item) }
                Button("Link Digital Copy…") { model.collectionSheet = .link(itemID: item.id) }
                Menu("Digital Copy") {
                    Picker("Digital Copy", selection: Binding(get: { item.digitalSource }, set: { source in
                        model.changeItem(id: item.id) { $0.digitalSource = source }
                    })) {
                        ForEach(LinkAlbumPicker.sources(for: item.medium), id: \.0) { Text($0.1).tag(Optional($0.0)) }
                    }
                    .pickerStyle(.inline)
                    .disabled(model.collection.libraryTracks(item).isEmpty)
                    Divider()
                    Button("Unlink") { model.unlink(itemID: item.id) }.disabled(!model.canUnlink(item))
                }
            }
            if let album {
                Divider()
                QueueMenuButtons(player: model.player) { model.collection.libraryTracks(item) }
                AddToExportListButton(album: album)
            }
            if item.medium == .vinyl, item.isEditable {
                Divider()
                Button("Digitize This Record…", systemImage: "waveform.badge.mic") { model.vinyl.show(item) }
            }
            if let format = ShopFormat(medium: item.medium) {
                Divider()
                Button(format == .cd ? "Shop for This CD" : "Shop for This Record", systemImage: "cart") {
                    model.cdShop.shop(releaseId: item.releaseID, album: item.album, artist: item.artist, format: format)
                    model.sidebar = .cdShop
                }
            }
            if item.isEditable {
                Divider()
                Button(item.medium.isPhysical ? "Remove from Physical Collection…" : "Remove from Downloads…", role: .destructive) { model.confirmItemRemoval(item) }
            }
        } label: { Image(systemName: "ellipsis") }
            .menuStyle(.button).buttonStyle(.outline).menuIndicator(.hidden).fixedSize()
            .help("Cover, link to the digital collection, the digital copy, the queue, digitizing, shopping and removing")
    }

    /// ‹ Previous on Shelf / Next on Shelf › (⌘[ / ⌘]): the labeled items either side in the same series.
    @ViewBuilder
    private func shelfNeighbors(_ item: CollectionItem) -> some View {
        if let sticker = item.sticker {
            let n = model.collection.neighbors(of: sticker)
            HStack(spacing: 10) {
                Button { if let p = n.previous { go(to: p) } } label: {
                    Label(n.previous?.sticker.map { "Previous on Shelf · \($0.text)" } ?? "Previous on Shelf", systemImage: "chevron.left")
                }
                .disabled(n.previous == nil)
                .keyboardShortcut("[", modifiers: .command)
                .help(n.previous.map { "“\($0.album)” by \($0.artist)" } ?? "Nothing before \(sticker.text)")
                Button { if let next = n.next { go(to: next) } } label: {
                    HStack(spacing: 4) {
                        Text(n.next?.sticker.map { "Next on Shelf · \($0.text)" } ?? "Next on Shelf")
                        Image(systemName: "chevron.right")
                    }
                }
                .disabled(n.next == nil)
                .keyboardShortcut("]", modifiers: .command)
                .help(n.next.map { "“\($0.album)” by \($0.artist)" } ?? "Nothing after \(sticker.text)")
            }
            .buttonStyle(.link)
            .font(.callout)
        }
    }

    /// Replaces this page with another item's.
    private func go(to other: CollectionItem) {
        if !model.navigationPath.isEmpty { model.navigationPath.removeLast() }
        model.navigationPath.append(CollectionItemRoute(id: other.id))
    }

    // MARK: Digital copy

    private func digitalCopy(_ item: CollectionItem) -> some View {
        let state = model.collection.digitalState(item)
        let songs = model.collection.libraryTracks(item)
        let album = model.linkedAlbum(for: item)
        let disc = model.discInDrive(for: item)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Digital Copy")
            VStack(alignment: .leading, spacing: 10) {
                switch state {
                case .digitized:
                    status("checkmark.circle.fill", "In your digital collection · \(songsLine(songs))")
                    albumButton(album)
                case .partial(let have, let of):
                    status("circle.lefthalf.filled", "\(have) of \(of) songs in your digital collection · \(formatLongDuration(songs.reduce(0) { $0 + $1.duration }))")
                    HStack {
                        albumButton(album)
                        if let disc { Button("Rip the Rest") { model.cd.show(disc, for: item) } }
                        if item.medium == .vinyl, item.isEditable {
                            Button("Digitize the Rest…") { model.vinyl.show(item) }
                                .help("Record the songs that aren't in your digital collection yet")
                        }
                    }
                case .otherCopy(_, let fromID):
                    let from = fromID.flatMap { model.item(id: $0) }
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.secondary)
                        Text("Same album in your digital collection, from").fixedSize()
                        if let from {
                            Button(from.sticker.map { "your \($0.text)" } ?? "your \(from.medium.name.lowercased())") {
                                go(to: from)
                            }
                            .buttonStyle(.link)
                        } else {
                            Text("elsewhere")
                        }
                    }
                    .font(.callout)
                    Text(songsLine(songs)).font(.caption).foregroundStyle(.secondary)
                    albumButton(album)
                case .none:
                    noCopy(item, disc: disc)
                case .missing:
                    status("exclamationmark.triangle.fill", "The linked album is no longer in your digital collection")
                    if item.isEditable {
                        HStack {
                            Button("Unlink") { model.unlink(itemID: item.id) }
                                .help("Mark it as never digitized")
                            if item.medium == .cd {
                                Button("Rip Again") { if let disc { model.cd.show(disc, for: item) } }
                                    .disabled(disc == nil)
                                    .help(disc == nil ? "Insert this CD to rip it again" : "Rip the CD in the drive")
                            }
                            if item.medium == .vinyl {
                                Button("Digitize Again…") { model.vinyl.show(item) }
                                    .help("Record this record and save its tracks again")
                            }
                            Button("Link…") { model.collectionSheet = .link(itemID: item.id) }
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(AppColor.card.opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(AppColor.separator.opacity(0.6), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    private func noCopy(_ item: CollectionItem, disc: CDDisc?) -> some View {
        switch item.medium {
        case .cd:
            if let disc {
                status("opticaldisc.fill", "This CD is in the drive")
                HStack {
                    Button("Rip Now") { model.cd.show(disc, for: item) }.buttonStyle(.prominent)
                    actions(item, importTitle: "Import Files…")
                }
            } else {
                status("waveform.slash", "Not ripped yet. Insert this CD to rip it.")
                actions(item, importTitle: "Import Files…")
            }
        case .vinyl:
            status("waveform.slash", "No digital copy yet")
            HStack {
                if item.isEditable {
                    Button("Digitize…") { model.vinyl.show(item) }
                        .buttonStyle(.prominent)
                        .help("Record this record from your turntable and save its tracks as FLAC")
                }
                actions(item, importTitle: "Import a Transfer…")
            }
        case .other:
            status("waveform.slash", "No digital copy yet")
            actions(item, importTitle: "Import a Transfer…")
        case .download:
            status("arrow.down.circle", "Not in your digital collection yet")
            actions(item, importTitle: "Import Files…")
        }
    }

    @ViewBuilder
    private func actions(_ item: CollectionItem, importTitle: String) -> some View {
        if item.isEditable {
            HStack {
                Button(importTitle) { model.importFiles(for: item) }
                    .help("Import the files of this \(item.medium == .vinyl ? "record's transfer" : "album"), linked to this copy")
                Button("Link…") { model.collectionSheet = .link(itemID: item.id) }
                    .help("It's already in your digital collection: link it to that album")
            }
        }
    }

    private func status(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol).font(.callout)
    }

    @ViewBuilder
    private func albumButton(_ album: AlbumSummary?) -> some View {
        if let album { Button("Open Album") { model.navigationPath.append(album) } }
    }

    /// "12 songs · 46 min · FLAC 16/44.1".
    private func songsLine(_ songs: [Track]) -> String {
        var parts = [songCount(songs.count), formatLongDuration(songs.reduce(0) { $0 + $1.duration })]
        let formats = songs.compactMap(\.audioFormat)
        if let common = Dictionary(grouping: formats, by: \.compact).max(by: { $0.value.count < $1.value.count }) {
            parts.append(common.key)
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Tracks

    /// The release's tracks, else the ones filed on the copy, with the library's songs filled in.
    private func rows(_ item: CollectionItem, _ info: AlbumInfo?) -> [AlbumTracklist.Row] {
        let list = info?.tracklist ?? []
        return AlbumTracklist.merge(library: model.collection.libraryTracks(item),
                                    tracklist: list.isEmpty ? (model.collection.filedSongs[item.id] ?? []).map(\.entry) : list)
    }

    private func appleMusicQuery(_ item: CollectionItem, _ info: AlbumInfo?) -> AppleMusicAlbumQuery {
        AppleMusicAlbumQuery(title: item.album, artist: item.artist, year: item.year, tracks: model.collection.libraryTracks(item),
                             copies: [item] + model.collection.copies(albumKey: item.albumKey).filter { $0.id != item.id }, info: info)
    }

    /// The tracks you have no file of, as songs on Apple Music for the player's queue, by row.
    private func streams(_ item: CollectionItem, _ info: AlbumInfo?, _ rows: [AlbumTracklist.Row]) -> [String: Track] {
        guard !model.isSampleLibrary else { return [:] }
        let filed = CollectionSong.lineUp(model.collection.filedSongs[item.id] ?? [], with: rows).byRow
        return model.streamTracks(AppleStream.streams(item: item, rows: rows, filed: filed, album: appleMusicQuery(item, info)),
                                  cover: model.coverURL(for: item))
    }

    /// Play Samples and its queue menu, for a copy with nothing digitized.
    @ViewBuilder
    private func sampleButtons(_ item: CollectionItem, _ info: AlbumInfo?) -> some View {
        let rows = rows(item, info)
        let streams = streams(item, info, rows)
        let songs = rows.compactMap { streams[$0.id] }
        if !songs.isEmpty {
            Button { model.player.play(queue: songs, startAt: 0, source: item.album) } label: {
                Label("Play Samples", systemImage: "play.fill")
            }
            .buttonStyle(.prominent)
            .help("Play a 30-second sample of each song from Apple Music")
            Menu { QueueMenuButtons(player: model.player) { songs } } label: { Label("Queue", systemImage: "text.badge.plus") }
                .buttonStyle(.outline)
                .fixedSize()
                .help("Play the album's samples next, or after what's in the queue")
        }
    }

    @ViewBuilder
    private func tracks(_ item: CollectionItem, _ info: AlbumInfo?) -> some View {
        let filed = model.collection.filedSongs[item.id] ?? []
        let rows = rows(item, info)
        let streams = streams(item, info, rows)
        let details = CollectionSong.lineUp(filed, with: rows)
        let unplaced = details.rest.filter { $0.chart != nil || $0.note != nil }
        let discs = Array(Set(rows.map(\.disc))).sorted()
        let missing = rows.filter { if case .missing = $0 { true } else { false } }.count
        let playable = rows.compactMap { if case .owned(let t, _) = $0 { t } else { nil } }
        let positions = item.medium == .vinyl
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader(title: "Tracks")
                Spacer()
                if missing > 0, !playable.isEmpty {
                    Text("\(playable.count) of \(rows.count) in your digital collection").font(.callout).foregroundStyle(.secondary)
                }
                if item.isEditable { ChartPositionsButton(model: model, itemID: item.id) }
            }
            ChartLookupLine(model: model, itemID: item.id)
            if rows.isEmpty {
                Group {
                    if model.albumInfo.current == item.albumKey {
                        Label("Looking up the track list…", systemImage: "arrow.down.circle")
                    } else if item.releaseID == nil && item.releaseGroupID == nil && item.discogsReleaseID == nil {
                        Text("No track list: this item isn't matched to a release on MusicBrainz or Discogs. Use Change Edition… below.")
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(model.albumInfo.lastError.map { "No track list yet. \($0)" } ?? "No track list yet.")
                            Button("Update Album Info") { model.updateFromPage(item) }
                                .buttonStyle(.link)
                                .disabled(item.album.isEmpty)
                        }
                    }
                }
                .font(.callout).foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(discs, id: \.self) { disc in
                        if discs.count > 1 {
                            HStack {
                                Image(systemName: positions ? "record.circle" : "opticaldisc").foregroundStyle(.secondary)
                                Text("\(positions ? "Record" : "Disc") \(disc)").font(.callout.weight(.semibold))
                                Spacer()
                            }
                            .padding(.horizontal, 14).padding(.top, disc == discs.first ? 10 : 18).padding(.bottom, 4)
                        }
                        ForEach(rows.filter { $0.disc == disc }) { row in
                            AlbumTrackRow(row: row, albumArtist: item.artist, total: playTotal(row), showsPositions: positions,
                                          song: details.byRow[row.id], saveSong: item.isEditable ? { model.saveSong($0, itemID: item.id) } : nil, stream: streams[row.id],
                                          marksMissing: !playable.isEmpty) {
                                if case .owned(let t, _) = row, let i = playable.firstIndex(of: t) {
                                    model.player.play(queue: playable, startAt: i, source: item.album)
                                } else {
                                    model.play(rows: rows, streams: streams, from: row, source: item.album)
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 14).fill(AppColor.card.opacity(0.72)))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(AppColor.separator.opacity(0.5), lineWidth: 0.5))
                if missing > 0 {
                    Text(playable.isEmpty ? "The release's tracks. None of them is in your digital collection yet."
                         : "Greyed-out tracks are on this release but not in your digital collection.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !unplaced.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Also filed on your copy, under titles that aren't in this track list").font(.caption).foregroundStyle(.secondary)
                        ForEach(unplaced, id: \.self) { song in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(song.title).font(.callout)
                                SongDetailsLine(song: song)
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            }
        }
    }

    private func playTotal(_ row: AlbumTracklist.Row) -> PlayTotal? {
        if case .owned(let t, _) = row { return model.playTotals[t.id] }
        return nil
    }

    // MARK: What it's worth

    @ViewBuilder
    private func worth(_ item: CollectionItem) -> some View {
        if CollectionValue.canValue(item) {
            let values = model.values
            CollectionValueSection(value: values.values[item.id], guide: values.guide(for: item), paid: item.price,
                                   grade: item.mediaGrade, pricing: values.pricing.contains(item.id)) { values.price(item, force: true) }
        }
    }

    // MARK: Your copy, other copies

    private func yourCopy(_ item: CollectionItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Your Copy")
            CollectionItemEditor(item: item)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(AppColor.card.opacity(0.85)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(AppColor.separator.opacity(0.6), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    private func otherCopies(_ item: CollectionItem) -> some View {
        let others = model.collection.copies(albumKey: item.albumKey).filter { $0.id != item.id }
        if !others.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: others.count == 1 ? "Your Other Copy" : "Your Other Copies")
                VStack(spacing: 0) {
                    ForEach(others) { other in
                        NavigationLink(value: CollectionItemRoute(id: other.id)) { CopyRow(item: other) }
                            .buttonStyle(.plain)
                        if other.id != others.last?.id { Divider().opacity(0.5) }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(AppColor.card.opacity(0.85)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(AppColor.separator.opacity(0.6), lineWidth: 0.5))
            }
        }
    }

    // MARK: About

    @ViewBuilder
    private func about(_ item: CollectionItem, _ info: AlbumInfo?) -> some View {
        if let info, let text = info.description {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "About")
                Text(text).lineSpacing(3).lineLimit(descriptionExpanded ? nil : 6).textSelection(.enabled)
                HStack(spacing: 14) {
                    if text.count > 350 {
                        Button(descriptionExpanded ? "Show Less" : "Read More") { withAnimation(.snappy) { descriptionExpanded.toggle() } }
                            .buttonStyle(.link)
                    }
                    if let source = info.descriptionSource {
                        if let url = info.descriptionURL?.webLink { Link("From \(source)", destination: url).font(.caption) }
                        else { Text("From \(source)").font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
        }
        if let reviews = info?.reviews.filter(\.url.isWebLink), !reviews.isEmpty { linkChips("Reviews", reviews) }
        if let links = info?.links.filter({ $0.kind != .review && $0.url.isWebLink }), !links.isEmpty { linkChips("Links", links) }
    }

    private func linkChips(_ title: String, _ links: [ArtistLink]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: title)
            FlowLayout(spacing: 8) {
                ForEach(links) { link in
                    if let url = link.url.webLink {
                        Link(destination: url) {
                            Label(link.title, systemImage: ArtistDetail.icon(link.kind))
                                .font(.callout)
                                .padding(.horizontal, 11).padding(.vertical, 6)
                                .overlay(Capsule().strokeBorder(AppColor.text.opacity(0.3), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .help(url.absoluteString)
                    }
                }
            }
        }
    }
}

/// One copy in a list of copies: its small case or sleeve, label, medium, purchase and digital copy.
struct CopyRow: View {
    @Environment(AppModel.self) private var model
    let item: CollectionItem
    @State private var hovering = false

    var body: some View {
        let state = model.collection.digitalState(item)
        HStack(spacing: 12) {
            CopyArt(mark: model.collection.mark(item: item), url: model.coverURL(for: item), width: 56,
                    revision: model.coverRevision, title: item.album, iCloud: model.offload.placement(model.collection.libraryTracks(item)))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if let s = item.sticker { StickerPill(sticker: s, size: 10) }
                    Text(item.formatDetail ?? item.medium.name).font(.callout.weight(.medium)).lineLimit(1)
                }
                if let line = LabelLookupCard.purchaseLine(item) { Text(line).font(.caption).foregroundStyle(.secondary) }
                DigitalStatusLabel(state: state, medium: item.medium, collection: model.collection).font(.caption)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(hovering ? AppColor.fill : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}
