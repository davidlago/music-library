import AppKit
import MusicLibraryCore
import MusicLibraryUI
import SwiftUI

/// Change Cover… for an item: a front from Discogs or the Cover Art Archive (`CoverSearchPane`: its own releases first,
/// then those found by name), a file, a dragged image or the clipboard, saved as the item's own cover in
/// `Music/Collection Covers` (`AppModel.changeItem(id:cover:)`, a new file each time). An item with a cover of its own
/// can go back to its library album's. When the item's album is in the digital collection, the new cover can go to that
/// album instead (`AppModel.replaceCover`: its cover.jpg and, as on the album page, the art in its files), and the item
/// then shows the album's: on by default when this copy is where the music came from, off when it came from another
/// copy (a record whose music is the CD's rip may have different art).
struct CollectionCoverSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let itemID: String
    let request: CoverSheetRequest

    @State private var current: Data?
    @State private var image: Data?
    @State private var source: String?
    @State private var searchAlbum = ""
    @State private var searchArtist = ""
    @State private var chosen: String?
    @State private var downloading = false
    @State private var message: String?
    @State private var dropTargeted = false
    @State private var alsoAlbum: Bool?
    @State private var applying = false
    @State private var progress: (done: Int, total: Int)?
    @AppStorage("embedCoverInFiles") private var embed = true

    /// The releases the item is matched to.
    private var own: [CoverCandidate] {
        guard let item = model.item(id: itemID) else { return [] }
        var own: [CoverCandidate] = []
        if let release = item.releaseID {
            own.append(CoverCandidate(releaseId: release, title: item.album, detail: "The edition you own"))
        }
        if let group = item.releaseGroupID {
            own.append(CoverCandidate(releaseGroupId: group, title: item.album, detail: "This album’s main cover on MusicBrainz"))
        }
        if let release = item.discogsReleaseID {
            own.append(CoverCandidate(discogsRelease: release, title: item.album, detail: "The edition you own, on Discogs"))
        }
        return own
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Cover").font(AppFont.display(28, weight: .heavy))
            HStack(alignment: .top, spacing: 20) {
                preview
                Divider()
                CoverSearchPane(album: $searchAlbum, artist: $searchArtist, chosen: $chosen, downloading: $downloading, own: own) { data, source in
                    use(data, source: source)
                }
            }
            Divider()
            footer
        }
        .padding(20)
        .frame(width: 780, height: 560)
        .onAppear {
            searchAlbum = model.item(id: itemID)?.album ?? ""
            searchArtist = model.item(id: itemID)?.artist ?? ""
        }
        .task { await start() }
    }

    // MARK: Preview

    private var preview: some View {
        VStack(spacing: 10) {
            DataImage(data: image ?? current, size: 240)
                .overlay {
                    if downloading { ProgressView().controlSize(.large) }
                    if dropTargeted { RoundedRectangle(cornerRadius: 6).strokeBorder(AppColor.accent, lineWidth: 3) }
                }
                .dropDestination(for: URL.self) { urls, _ in
                    guard let url = urls.first else { return false }
                    Task { await load(url) }
                    return true
                } isTargeted: { dropTargeted = $0 }
            Text(image != nil ? (source ?? "New cover") : (current != nil ? "Current cover" : "No cover yet"))
                .font(.callout.weight(.medium)).lineLimit(2).multilineTextAlignment(.center)
            HStack {
                Button("Choose Image…", action: choose)
                Button("Paste", action: paste).help("Use an image you copied")
            }
            if image != nil { Button("Keep Current Cover") { image = nil; source = nil; chosen = nil }.buttonStyle(.link) }
            if let item = model.item(id: itemID), item.coverFile != nil, model.linkedAlbum(for: item) != nil {
                Button("Use the Album's Cover") { useAlbumCover() }
                    .buttonStyle(.link)
                    .help("Show the cover of its album in your digital collection instead of its own")
            }
            Text("Or drop an image file here.").font(.caption).foregroundStyle(.secondary)
            if let message { Text(message).font(.caption).foregroundStyle(.red).multilineTextAlignment(.center) }
            Spacer(minLength: 0)
        }
        .controlSize(.small)
        .frame(width: 250)
    }

    // MARK: Footer

    /// The album in the digital collection the cover can also go to, and whether this copy is where its music came from.
    private var digitalAlbum: (album: AlbumSummary, fromThisCopy: Bool)? {
        guard let item = model.item(id: itemID), let album = model.linkedAlbum(for: item) else { return nil }
        switch model.collection.digitalState(item) {
        case .digitized, .partial: return (album, true)
        case .otherCopy: return (album, false)
        case .none, .missing: return nil
        }
    }

    private var footer: some View {
        let target = digitalAlbum
        let updatesAlbum = target.map { alsoAlbum ?? $0.fromThisCopy } ?? false
        let embeddable = target.map { AlbumCoverWriter.embeddable(model.tracks(of: $0.album)).count } ?? 0
        return HStack(alignment: .center, spacing: 14) {
            if let target {
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Also use it for “\(target.album.album)” in your digital collection",
                           isOn: Binding(get: { updatesAlbum }, set: { alsoAlbum = $0 }))
                        .help(target.fromThisCopy ? "Its songs came from this copy: give the album the same cover"
                                                  : "Its songs came from another copy, whose cover may differ")
                    if updatesAlbum, embeddable > 0 {
                        Toggle("Also embed it in the album’s \(embeddable == 1 ? "file" : "\(embeddable) files")", isOn: $embed)
                            .padding(.leading, 20)
                    }
                }
                .controlSize(.small)
            }
            Spacer()
            if applying {
                if let progress, progress.total > 0 {
                    ProgressView(value: Double(progress.done), total: Double(progress.total)).frame(width: 120)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction).disabled(applying)
            Button("Use This Cover") { Task { await apply(toAlbum: updatesAlbum ? target?.album : nil, embedFiles: embed && embeddable > 0) } }
                .keyboardShortcut(.defaultAction)
                .disabled(image == nil || downloading || applying)
        }
    }

    // MARK: Actions

    private func start() async {
        guard let item = model.item(id: itemID) else { return }
        if let url = model.coverURL(for: item) {
            current = await Task.detached { try? Data(contentsOf: url) }.value
        }
        if let data = request.image { use(data, source: request.source ?? "Dropped image") }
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

    private func load(_ url: URL) async {
        chosen = nil
        downloading = !url.isFileURL
        defer { downloading = false }
        switch await ImageInput.load(url) {
        case .success(let image): use(image.data, source: image.source)
        case .failure(let failure): message = failure.message
        }
    }

    private func apply(toAlbum album: AlbumSummary?, embedFiles: Bool) async {
        guard let image, let jpeg = CoverImage.jpeg(from: image) else {
            message = "That image couldn't be converted to JPEG."
            return
        }
        guard let album else {
            guard model.changeItem(id: itemID, cover: jpeg, { _ in }) != nil else {
                message = "Couldn't save the cover."
                return
            }
            dismiss()
            return
        }
        // The album gets the cover, as from its own page; the item then shows the album's instead of a copy of it.
        applying = true
        defer { applying = false; progress = nil }
        if embedFiles { progress = (0, AlbumCoverWriter.embeddable(model.tracks(of: album)).count) }
        do {
            let result = try await model.replaceCover(of: album, with: jpeg, embed: embedFiles) { done, total in
                Task { @MainActor in progress = (done, total) }
            }
            if !result.failures.isEmpty {
                let names = result.failures.prefix(3).map(\.file).joined(separator: ", ")
                model.errorMessage = "The cover was saved, but \(result.failures.count) file\(result.failures.count == 1 ? "" : "s") kept the old embedded art (\(names)\(result.failures.count > 3 ? "…" : "")): \(result.failures[0].message)"
            }
        } catch {
            message = "Couldn't save the album's cover: \(error.localizedDescription)"
            return
        }
        if model.item(id: itemID)?.coverFile != nil { model.changeItem(id: itemID) { $0.coverFile = nil } }
        dismiss()
    }

    /// Drops the item's own cover (its file is removed once saved): it shows its library album's again.
    private func useAlbumCover() {
        model.changeItem(id: itemID) { $0.coverFile = nil }
        dismiss()
    }
}
