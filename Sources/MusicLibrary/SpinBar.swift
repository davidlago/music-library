import MusicLibraryCore
import MusicLibraryUI
import SwiftUI

/// Spin This… (`CollectionSheet.spin`): the copy's tracks, to put it on now or scrobble a listen that's over.
struct SpinSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let itemID: String

    var body: some View {
        Group {
            if let item = model.item(id: itemID) {
                if let album = model.spinAlbum(for: item) {
                    SpinStartView(album: album, onStart: { index in
                        model.spins.start(album, at: index)
                        dismiss()
                    }, onScrobble: { tracks, end in
                        model.spins.scrobble(album, tracks: tracks, endingAt: end)
                        dismiss()
                    }, onCancel: { dismiss() }) {
                        CopyArt(mark: model.collection.mark(item: item), url: model.coverURL(for: item), width: 72,
                                revision: model.coverRevision, title: item.album)
                    }
                } else {
                    noTracks(item)
                }
            } else {
                EmptyState("Copy Not Found", systemImage: "books.vertical",
                           description: Text("This copy was removed from what you own."))
            }
        }
        .frame(width: 540, height: 660)
        .task(id: itemID) { if let item = model.item(id: itemID) { model.ensureAlbumInfo(for: item) } }
    }

    private func noTracks(_ item: CollectionItem) -> some View {
        VStack(spacing: 16) {
            if model.albumInfo.current == item.albumKey {
                ProgressView("Looking up the track list…")
            } else {
                EmptyState("No Track List", systemImage: "list.bullet",
                           description: Text(item.releaseID == nil && item.releaseGroupID == nil && item.discogsReleaseID == nil
                                             ? "Spin This needs the copy's tracks. Match it to a release with Change Edition… on its page."
                                             : "Spin This needs the copy's tracks. Update its album info to download them."))
                Button("Update Album Info") { model.refreshAlbumInfo(for: item) }
                    .disabled(item.album.isEmpty)
            }
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        }
        .padding(24)
    }
}

/// The floating player while a CD or record spins on your own player: what's playing, its transport and progress, and
/// the Now Spinning popover with the whole copy.
struct SpinBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let spins: SpinController = model.spins
        if let spin = spins.spin {
            let item = model.item(id: spin.album.itemID)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let line = SpinLine(spin: spin, now: context.date)
                HStack(spacing: 16) {
                    Button { model.showsSpin = true } label: {
                        HStack(spacing: 10) {
                            CoverThumb(url: item.flatMap { model.coverURL(for: $0) }, size: 46, revision: model.coverRevision)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(spin.album.spinningKicker.uppercased())
                                    .font(AppFont.label(9)).tracking(1.6).foregroundStyle(AppColor.accent)
                                Text(line.title).font(.headline).lineLimit(1)
                                Text(line.subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(width: 300, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Show Now Spinning")
                    .popover(isPresented: $model.showsSpin, arrowEdge: .top) {
                        SpinNowView(controller: spins, onClose: { model.showsSpin = false }) { size in
                            CopyArt(mark: item.map { model.collection.mark(item: $0) }, url: item.flatMap { model.coverURL(for: $0) },
                                    width: size, revision: model.coverRevision, title: spin.album.album)
                        }
                        .frame(width: 420, height: 640)
                        .pageBackground()
                    }
                    SpinTransport(controller: spins, line: line)
                        .font(.title2)
                    SpinProgressBar(line: line)
                    if line.state == .playing || line.state == .paused || line.state == .waiting {
                        Button { spins.stop() } label: { Image(systemName: "stop.fill").font(.title3) }
                            .buttonStyle(.borderless)
                            .help("Stop: tracks that count are scrobbled and the spin ends")
                            .accessibilityLabel("Stop")
                    }
                }
                .playerCapsule()
            }
        }
    }
}
