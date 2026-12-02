import MusicLibraryCore
import MusicLibraryUI
import SwiftUI

/// Spin This on an item page: put the CD or record on now (followed in the mini player), or scrobble a listen that's over.
struct SpinStartSheet: View {
    @Environment(PhoneModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let item: CollectionItem

    var body: some View {
        NavigationStack {
            Group {
                if let album = model.spinAlbum(for: item) {
                    SpinStartView(album: album, onStart: { index in
                        model.spins.start(album, at: index)
                        dismiss()
                    }, onScrobble: { tracks, end in
                        model.spins.scrobble(album, tracks: tracks, endingAt: end)
                        dismiss()
                    }) {
                        CopyArt(mark: model.collection.mark(item: item), url: model.library?.coverURL(item: item), width: 72, title: item.album)
                    }
                } else {
                    EmptyState("No Track List", systemImage: "list.bullet",
                               description: Text("Spin This needs the copy's tracks. Update its album info in Music Library on your Mac, then sync."))
                }
            }
            .pageBackground()
            .navigationTitle("Spin This")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }
}

/// The mini player while a CD or record spins on your own player; tap for Now Spinning.
struct SpinMiniPlayer: View {
    @Environment(PhoneModel.self) private var model

    var body: some View {
        let spins: SpinController = model.spins
        if let spin = spins.spin {
            let item = model.item(id: spin.album.itemID)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let line = SpinLine(spin: spin, now: context.date)
                HStack(spacing: 10) {
                    CoverImage(url: item.flatMap { model.library?.coverURL(item: $0) }, size: 32)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(line.title).font(.subheadline).lineLimit(1)
                        Text(line.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    SpinTransport(controller: spins, line: line, compact: true)
                }
                .padding(.horizontal, 12)
                .contentShape(Rectangle())
                .onTapGesture { model.showsSpin = true }
                .accessibilityHint("Shows Now Spinning")
            }
        }
    }
}

/// Now Spinning: the copy playing on your own player, its transport, the flip, and its tracks.
struct SpinNowSheet: View {
    @Environment(PhoneModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SpinNowView(controller: model.spins, onClose: { dismiss() }) { size in
                if let id = model.spins.spin?.album.itemID, let item = model.item(id: id) {
                    CopyArt(mark: model.collection.mark(item: item), url: model.library?.coverURL(item: item), width: size, title: item.album)
                } else {
                    CoverImage(url: nil, size: size)
                }
            }
            .pageBackground()
            .navigationTitle("Now Spinning")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
