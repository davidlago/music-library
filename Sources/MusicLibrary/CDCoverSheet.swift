import AppKit
import MusicLibraryCore
import MusicLibraryUI
import SwiftUI
import UniformTypeIdentifiers

/// A release whose front cover the cover sheets suggest: from the Cover Art Archive (MusicBrainz), or Discogs.
struct CoverCandidate: Identifiable, Hashable {
    var id: String { discogsRelease.map { "discogs-\($0)" } ?? "\(releaseId)|\(releaseGroupId ?? "")" }
    var releaseId = ""
    var releaseGroupId: String?
    var discogsRelease: Int?
    /// Discogs' small picture, when its search gave one.
    var thumbnail: URL?
    var title: String
    var detail: String
}

/// The search half of the cover sheets: album and artist fields, and the covers Discogs (once connected) and the Cover Art
/// Archive have of the releases found for them, after those of the album's own releases (releases without a cover are left
/// out). Picking one downloads its large version and hands it to `onPick` with a line saying where it's from.
struct CoverSearchPane: View {
    @Environment(AppModel.self) private var model
    @Binding var album: String
    @Binding var artist: String
    /// The release picked last; cleared by the sheet when the image comes from somewhere else.
    @Binding var chosen: String?
    @Binding var downloading: Bool
    /// The releases the album or copy is already matched to: most likely the right cover.
    var own: [CoverCandidate] = []
    let onPick: (Data, String) -> Void

    @State private var archive: [CoverCandidate] = []
    @State private var discogs: [CoverCandidate] = []
    @State private var thumbnails: [String: Data] = [:]
    @State private var noArt: Set<String> = []
    @State private var searching = false
    @State private var searchMessage: String?
    @State private var discogsProblem: String?
    @State private var isConnected = DiscogsToken.stored != nil
    /// The search showing: an earlier one that answers late is dropped.
    @State private var generation = 0

    private var candidates: [CoverCandidate] {
        let known = Set(own.map(\.id))
        return own + (discogs + archive).filter { !known.contains($0.id) }
    }

    var body: some View {
        let groups: [(title: String, list: [CoverCandidate])] = [
            ("This album", own), ("Discogs", discogs), ("Cover Art Archive", archive),
        ].map { name, list in
            (name, list.filter { c in !noArt.contains(c.id) && (name == "This album" || !own.contains { $0.id == c.id }) })
        }.filter { !$0.1.isEmpty }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("Album", text: $album)
                TextField("Artist", text: $artist)
                Button("Search") { Task { await runSearch() } }
                    .disabled(searching || (album.isEmpty && artist.isEmpty))
            }
            .textFieldStyle(.roundedBorder)
            .onSubmit { Task { await runSearch() } }
            HStack(spacing: 6) {
                if isConnected {
                    Text(discogsProblem ?? "Covers from Discogs, and from the Cover Art Archive for releases on MusicBrainz").lineLimit(2)
                } else {
                    Text("Covers from the Cover Art Archive. Connect Discogs to search it too.")
                    SettingsLink { Text("Open Settings…") }.buttonStyle(.link)
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
                    ForEach(groups, id: \.title) { group in
                        Section {
                            ForEach(group.list) { c in candidateCell(c) }
                        } header: {
                            Text(group.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(2)
            }
            .overlay {
                if groups.isEmpty {
                    if searching {
                        ProgressView("Searching…")
                    } else if let searchMessage {
                        Text(searchMessage).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
                    } else if !candidates.isEmpty {
                        Text("None of these releases has a cover. Try fewer words, just the artist, or choose an image.")
                            .foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { await runSearch() }
    }

    private func candidateCell(_ c: CoverCandidate) -> some View {
        Button { Task { await pick(c) } } label: {
            VStack(alignment: .leading, spacing: 4) {
                DataImage(data: thumbnails[c.id], size: 128)
                    .overlay {
                        if thumbnails[c.id] == nil { ProgressView().controlSize(.small) }
                        if chosen == c.id { RoundedRectangle(cornerRadius: 6).strokeBorder(AppColor.accent, lineWidth: 3) }
                    }
                Text(c.title).font(.caption.weight(.medium)).lineLimit(1)
                Text(c.detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(width: 128, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(thumbnails[c.id] == nil)
        .task(id: c.id) { await loadThumbnail(c) }
        .help("Use this cover")
    }

    private func runSearch() async {
        guard !album.isEmpty || !artist.isEmpty else {
            searchMessage = "Type an album or an artist to find covers."
            return
        }
        generation += 1
        let mine = generation
        searching = true
        (archive, discogs, searchMessage, discogsProblem) = ([], [], nil, nil)
        isConnected = DiscogsToken.stored != nil
        async let fromDiscogs: Void = searchDiscogs(mine)
        let problem = await searchArchive(mine)
        await fromDiscogs
        guard generation == mine else { return }
        searching = false
        if candidates.isEmpty {
            searchMessage = problem.map { "Search failed: \($0)" } ?? "No releases found. Try fewer words, just the artist, or choose an image."
        }
    }

    /// Returns what went wrong, if anything did.
    private func searchArchive(_ search: Int) async -> String? {
        do {
            let found = try await model.musicBrainz.searchReleases(album: album, artist: artist)
            guard generation == search else { return nil }
            archive = found.map { r in
                CoverCandidate(releaseId: r.id, title: r.title, detail: Self.line([r.artist, r.date, r.country, r.format, r.label]))
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func searchDiscogs(_ search: Int) async {
        guard isConnected else { return }
        do {
            for text in DiscogsCoverFinder.searchTexts(album: album, artist: artist) {
                // Any format: a record's cover is mostly the CD's too.
                let found = try await model.discogs.searchEditions(CollectionReleaseQuery(text: text, medium: .download))
                guard generation == search else { return }
                discogs = found.compactMap { e in
                    guard let id = e.discogsReleaseID, let thumbnail = e.thumbnail, DiscogsCoverFinder.isPicture(thumbnail) else { return nil }
                    return CoverCandidate(discogsRelease: id, thumbnail: thumbnail, title: e.title,
                                          detail: Self.line([e.artist, e.date, e.country, e.formatDetail, e.recordLabel]))
                }
                if !discogs.isEmpty { return }
            }
        } catch {
            if generation == search { discogsProblem = error.localizedDescription }
        }
    }

    private static func line(_ parts: [String]) -> String { parts.filter { !$0.isEmpty }.joined(separator: " · ") }

    private func loadThumbnail(_ c: CoverCandidate) async {
        guard thumbnails[c.id] == nil, !noArt.contains(c.id) else { return }
        var data: Data?
        if let id = c.discogsRelease {
            var url = c.thumbnail
            if url == nil, let release = try? await model.discogs.release(id: id) { url = release.images.first }
            if let url { data = (try? await model.discogs.image(url)) ?? nil }
        } else {
            data = (try? await model.coverArt.fetchFront(releaseId: c.releaseId, releaseGroupId: c.releaseGroupId, size: 250)) ?? nil
        }
        // Scrolled away before it arrived: asked for again when it's back.
        if Task.isCancelled { return }
        if let data, NSImage(data: data) != nil { thumbnails[c.id] = data } else { noArt.insert(c.id) }
    }

    /// Downloads the large version of a candidate's cover (falling back to smaller ones).
    private func pick(_ c: CoverCandidate) async {
        chosen = c.id
        downloading = true
        defer { if chosen == c.id || chosen == nil { downloading = false } }
        if let id = c.discogsRelease {
            if let url = (try? await model.discogs.release(id: id))?.images.first,
               let data = (try? await model.discogs.image(url)) ?? nil, chosen == c.id, NSImage(data: data) != nil {
                onPick(data, "\(c.title) · \(c.detail)")
                return
            }
        } else {
            for size in [1200, 500] {
                if let data = try? await model.coverArt.fetchFront(releaseId: c.releaseId, releaseGroupId: c.releaseGroupId, size: size),
                   chosen == c.id, NSImage(data: data) != nil {
                    onPick(data, "\(c.title) · \(c.detail)")
                    return
                }
            }
        }
        if chosen == c.id, let thumb = thumbnails[c.id] { onPick(thumb, "\(c.title) (small version)") }
    }
}

/// Choose Cover… on the page of a disc MusicBrainz doesn't know: covers of releases MusicBrainz finds for the page's
/// album and artist (often another edition with the same art), or an image from a file, a drag (also from a web page)
/// or the clipboard. The cover goes to the disc (`CDController.setCover`), and to the CD in your collection once it's
/// there.
struct CDCoverSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Bindable var disc: CDDisc

    @State private var image: Data?
    @State private var source: String?
    @State private var album = ""
    @State private var artist = ""
    @State private var chosen: String?
    @State private var downloading = false
    @State private var message: String?
    @State private var dropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("CD Cover").font(AppFont.display(28, weight: .heavy))
            HStack(alignment: .top, spacing: 20) {
                preview
                Divider()
                CoverSearchPane(album: $album, artist: $artist, chosen: $chosen, downloading: $downloading) { data, source in
                    use(data, source: source)
                }
            }
            Divider()
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Use This Cover") {
                    if let image { model.cd.setCover(disc, image) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(image == nil || downloading)
            }
        }
        .padding(20)
        .frame(width: 780, height: 560)
        .onAppear {
            // The search starts from the names on the page (the disc's, or what was typed there).
            album = disc.searchAlbum
            artist = disc.searchArtist
        }
    }

    private var preview: some View {
        VStack(spacing: 10) {
            DataImage(data: image ?? disc.cover, size: 240)
                .overlay {
                    if downloading { ProgressView().controlSize(.large) }
                    if dropTargeted { RoundedRectangle(cornerRadius: 6).strokeBorder(AppColor.accent, lineWidth: 3) }
                }
                .dropDestination(for: URL.self) { urls, _ in
                    guard let url = urls.first else { return false }
                    Task { await load(url) }
                    return true
                } isTargeted: { dropTargeted = $0 }
            Text(image != nil ? (source ?? "New cover") : (disc.cover != nil ? "Current cover" : "No cover yet"))
                .font(.callout.weight(.medium)).lineLimit(2).multilineTextAlignment(.center)
            HStack {
                Button("Choose Image…", action: choose)
                Button("Paste", action: paste).help("Use an image you copied")
            }
            Text("Or drop an image here, from a file or a web page.").font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let message { Text(message).font(.caption).foregroundStyle(.red).multilineTextAlignment(.center) }
            Spacer(minLength: 0)
        }
        .controlSize(.small)
        .frame(width: 250)
    }

    private func use(_ data: Data, source: String) {
        guard NSImage(data: data) != nil else { message = "That file isn't an image."; return }
        message = nil
        image = data
        self.source = source
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await load(url) }
    }

    private func paste() {
        switch ImageInput.pasted() {
        case .file(let url): Task { await load(url) }
        case .image(let data): chosen = nil; use(data, source: "Pasted image")
        case nil: message = "There's no image on the clipboard."
        }
    }

    /// A file, or an image dragged from a web page (downloaded).
    private func load(_ url: URL) async {
        chosen = nil
        downloading = !url.isFileURL
        defer { downloading = false }
        switch await ImageInput.load(url) {
        case .success(let image): use(image.data, source: image.source)
        case .failure(let failure): message = failure.message
        }
    }
}
