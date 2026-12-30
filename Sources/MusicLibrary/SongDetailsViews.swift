import MusicLibraryCore
import MusicLibraryUI
import SwiftUI

/// Under a song's title: where it charted and its note.
struct SongDetailsLine: View {
    let song: CollectionSong

    var body: some View {
        if let chart = song.chartText {
            Label(chart, systemImage: "chart.bar.fill")
                .font(.caption.weight(.medium)).foregroundStyle(AppColor.accent).lineLimit(1)
                .accessibilityLabel("Chart positions: \(chart)")
                .help("Its best places on the charts, as filed on your copy")
        }
        if let note = song.note {
            Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(2).help(note)
        }
    }
}

// MARK: One song

/// Where a song charted and a note about it, from a right-click on it.
struct SongDetailsEditor: View {
    let song: CollectionSong
    let save: (CollectionSong) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var fields: ChartFields
    @State private var note: String

    init(song: CollectionSong, save: @escaping (CollectionSong) -> Void) {
        self.song = song
        self.save = save
        _fields = State(initialValue: ChartFields(song.chart))
        _note = State(initialValue: song.note ?? "")
    }

    var body: some View {
        // What was filed that way can stay.
        let problem = fields == ChartFields(song.chart) ? nil : fields.problem
        VStack(alignment: .leading, spacing: 10) {
            Text(song.title).font(.headline).lineLimit(2)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Best place").foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        Text("US")
                        TextField("US", text: $fields.us, prompt: Text("#")).frame(width: 44)
                        Text("UK").padding(.leading, 6)
                        TextField("UK", text: $fields.uk, prompt: Text("#")).frame(width: 44)
                        Text("Year").padding(.leading, 6)
                        TextField("Year", text: $fields.year, prompt: Text("1965")).frame(width: 56)
                    }
                    .labelsHidden()
                }
                GridRow {
                    Text("Other charts").foregroundStyle(.secondary)
                    TextField("Other charts", text: $fields.other, prompt: Text("1 Country 1978")).labelsHidden()
                }
                GridRow {
                    Text("Note").foregroundStyle(.secondary)
                    TextField("Note", text: $note).labelsHidden()
                }
            }
            .textFieldStyle(.roundedBorder)
            if let problem { Text(problem).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    var changed = song
                    if fields != ChartFields(song.chart) { changed.chart = fields.text }
                    let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
                    changed.note = text.isEmpty ? nil : text
                    if changed != song { save(changed) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(problem != nil)
            }
        }
        .padding(16)
        .frame(width: 400)
    }
}

// MARK: A whole album

/// An album's songs with fields for where each charted and a note: Tab goes from one to the next.
struct SongSheetEditor: View {
    @Binding var sheet: SongSheet
    @FocusState private var focused: Int?

    var body: some View {
        let discs = Set(sheet.rows.map(\.disc)).count
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Self.spacing) {
                Text("Song").frame(maxWidth: .infinity, alignment: .leading)
                Text("US").frame(width: Self.peak)
                Text("UK").frame(width: Self.peak)
                Text("Year").frame(width: Self.year)
                Text("Other charts").frame(width: Self.other, alignment: .leading)
                Text("Note").frame(width: Self.note, alignment: .leading)
            }
            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 12).padding(.vertical, 6)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    // Not lazy: Tab only reaches rows that exist.
                    VStack(spacing: 0) {
                        ForEach(sheet.rows) { row in
                            if discs > 1, row.id == sheet.rows.first(where: { $0.disc == row.disc })?.id {
                                Text("Disc \(row.disc)").font(.callout.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 2)
                            }
                            line(row).id(row.id)
                        }
                        Button {
                            let id = sheet.addSong()
                            Task { focused = id; proxy.scrollTo(id, anchor: .bottom) }
                        } label: { Label("Add Song", systemImage: "plus") }
                            .buttonStyle(.link)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .help("Add a song that isn't on this list")
                    }
                    .textFieldStyle(.roundedBorder).labelsHidden()
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 10).fill(AppColor.card))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(AppColor.separator.opacity(0.6), lineWidth: 0.5))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private static let spacing: CGFloat = 8, peak: CGFloat = 46, year: CGFloat = 56, other: CGFloat = 130, note: CGFloat = 170

    @ViewBuilder
    private func line(_ row: SongSheet.Row) -> some View {
        let wrong = sheet.problem?.row == row.id
        HStack(spacing: Self.spacing) {
            Text(row.position).monospacedDigit().foregroundStyle(.secondary).frame(width: 26, alignment: .trailing)
            if row.isOwn {
                HStack(spacing: 4) {
                    TextField("Title", text: bind(row, \.title), prompt: Text("Song title")).focused($focused, equals: row.id)
                    Button { sheet.remove(row.id) } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless).foregroundStyle(.secondary)
                        .help("Take this song off the list").accessibilityLabel("Remove \(row.title)")
                }
                .frame(maxWidth: .infinity)
            } else {
                Text(row.title).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading).help(row.title)
            }
            TextField("US place of \(row.title)", text: bind(row, \.fields.us), prompt: Text("#")).multilineTextAlignment(.center).frame(width: Self.peak)
            TextField("UK place of \(row.title)", text: bind(row, \.fields.uk), prompt: Text("#")).multilineTextAlignment(.center).frame(width: Self.peak)
            TextField("Chart year of \(row.title)", text: bind(row, \.fields.year), prompt: Text("Year")).multilineTextAlignment(.center).frame(width: Self.year)
            TextField("Other charts of \(row.title)", text: bind(row, \.fields.other), prompt: Text(row.id == sheet.rows.first?.id ? "1 Country 1978" : "")).frame(width: Self.other)
            TextField("Note on \(row.title)", text: bind(row, \.note), prompt: Text("")).frame(width: Self.note)
        }
        .font(.callout)
        .padding(.horizontal, 12).padding(.vertical, 3)
        .background(wrong ? Color.orange.opacity(0.18) : .clear)
    }

    private func bind(_ row: SongSheet.Row, _ field: WritableKeyPath<SongSheet.Row, String>) -> Binding<String> {
        Binding(get: { sheet[row.id]?[keyPath: field] ?? "" }, set: { sheet[row.id]?[keyPath: field] = $0 })
    }
}

/// The editor in a sheet of its own. `load` gets the album's track list (from the network for one being added).
struct SongChartsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let album: String
    let artist: String
    let filed: [CollectionSong]
    var saveTitle = "Save"
    let load: () async throws -> [AlbumTracklist.Row]
    let save: ([CollectionSong]) -> Void
    @State private var sheet: SongSheet?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Chart Positions").font(AppFont.display(28, weight: .heavy))
                Text([album, artist].filter { !$0.isEmpty }.joined(separator: " · ")).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                Text("The highest place each song reached. Leave the ones that didn't chart blank.").font(.callout).foregroundStyle(.secondary)
            }
            if let problem { Label(problem, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.orange) }
            if let sheet {
                SongSheetEditor(sheet: Binding(get: { self.sheet ?? sheet }, set: { self.sheet = $0 }))
            } else {
                ProgressView("Getting the track list…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack {
                if let text = sheet?.problem?.text {
                    Text(text).font(.callout).foregroundStyle(.orange).lineLimit(2)
                } else if let n = sheet?.chartedCount, n > 0 {
                    Text(n == 1 ? "1 song charted" : "\(n) songs charted").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(saveTitle) {
                    if let sheet, sheet.hasChanges { save(sheet.songs) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(sheet == nil || sheet?.problem != nil)
            }
        }
        .padding(20)
        .frame(width: 860, height: 580)
        .task {
            guard sheet == nil else { return }
            var rows: [AlbumTracklist.Row] = []
            do { rows = try await load() } catch {
                guard !Task.isCancelled else { return }
                problem = "Couldn't get the track list, so type the songs yourself. \(error.localizedDescription)"
            }
            var made = SongSheet(tracks: rows, filed: filed)
            if made.rows.isEmpty { made.addSong() }
            sheet = made
        }
    }
}

/// Chart Positions… for a copy in the collection.
struct ItemChartsSheet: View {
    @Environment(AppModel.self) private var model
    let itemID: String

    var body: some View {
        if let item = model.item(id: itemID) {
            SongChartsSheet(album: item.album, artist: item.artist, filed: model.collection.filedSongs[itemID] ?? []) {
                AlbumTracklist.merge(library: model.collection.libraryTracks(item), tracklist: model.albumInfo.infos[item.albumKey]?.tracklist ?? [])
            } save: { model.saveSongs($0, itemID: itemID) }
        }
    }
}

/// Opens the album-wide editor from a Tracks header.
struct ChartPositionsButton: View {
    let model: AppModel
    let itemID: String

    var body: some View {
        Button { model.collectionSheet = .charts(itemID: itemID) } label: { Label("Chart Positions…", systemImage: "chart.bar.fill") }
            .controlSize(.small)
            .help("Enter where this album's songs charted")
    }
}
