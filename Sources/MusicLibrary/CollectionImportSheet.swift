import AppKit
import MusicLibraryCore
import MusicLibraryUI
import SwiftUI
import UniformTypeIdentifiers

/// Import from Music Collector…: reads the file, shows the label prefixes found in it so the user says how each is
/// numbered here, and what the import would add, before anything is saved.
struct CollectionImportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let store = model.collectionImport
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Import from Music Collector").font(AppFont.display(28, weight: .heavy))
                Text("Adds the CDs and records filed in Collectorz.com's Music Collector (a .muc file). What you've already filled in never changes.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            content(store).frame(maxWidth: .infinity, maxHeight: .infinity)
            footer(store)
        }
        .padding(20)
        .frame(width: 700, height: 580)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            store.read(url)
            return true
        }
        .onChange(of: store.options) { store.updatePlan() }
        .onDisappear { store.reset() }
    }

    @ViewBuilder
    private func content(_ store: CollectionImportStore) -> some View {
        switch store.phase {
        case .choosing:
            EmptyState {
                Label("Choose the .muc file", systemImage: "square.and.arrow.down.on.square")
            } description: {
                Text("It's in the Music Collector folder in Documents on the PC. Drop it here, or choose it.")
            } actions: {
                Button("Choose File…") { choose(store) }.buttonStyle(.prominent)
                if store.notFound > 0, !store.isLookingUp {
                    Button("Look Up \(store.notFound.formatted()) Not Found Again") { store.retryNotFound(); dismiss() }
                        .help("Looks the imported albums nothing was found for up again, also on Discogs once it's connected in Settings")
                }
            }
        case .reading:
            ProgressView("Reading \(store.fileName)…")
        case .failed(let message):
            EmptyState {
                Label("Couldn't Import", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Choose Another File…") { choose(store) }
            }
        case .ready(_, let prefixes):
            ScrollView { setup(store, prefixes).padding(.trailing, 4) }
        case .imported(let added, let filled) where added == 0:
            EmptyState {
                Label("\(filled.formatted()) albums filled in", systemImage: "checkmark.circle")
            } description: {
                Text("They have what the file says and was still blank here. Nothing else about them changed.")
            }
        case .imported(let added, _):
            EmptyState {
                Label("\(added.formatted()) added", systemImage: "checkmark.circle")
            } description: {
                Text("Covers and missing details are being looked up now. A few thousand albums take an hour or two. You can go on using Music Library, or quit: it continues the next time you open it.")
            }
        }
    }

    // MARK: Options

    @ViewBuilder
    private func setup(_ store: CollectionImportStore, _ prefixes: [ImportPrefix]) -> some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: 18) {
            if !prefixes.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Shelf Labels")
                    Toggle("The Cat Number field has my shelf labels", isOn: $store.options.hasShelfLabels)
                    if store.options.hasShelfLabels {
                        Text("CDs and vinyl are each numbered in one series here. Choose what's added to each kind of label found in the file, so that no two share a number.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        VStack(spacing: 0) {
                            ForEach(prefixes) { p in
                                if p.id != prefixes.first?.id { Divider() }
                                PrefixRow(prefix: p, offset: Binding(
                                    get: { store.options.offsets[p.id] ?? .some(0) },
                                    set: { store.options.offsets.updateValue($0, forKey: p.id) }))
                            }
                        }
                        .card()
                        if let clash = store.plan?.clashes.first, let count = store.plan?.clashes.count {
                            Label("\(count.formatted()) numbers would be used by two kinds of label, like \(clash.text). Add a different amount to one of them.",
                                  systemImage: "exclamationmark.triangle.fill")
                                .font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        Text("They're kept as catalog numbers, and the items have no label.").font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Options")
                Toggle("Join the discs of a set that have the same label", isOn: $store.options.combinesSets)
                    .help("“Greatest Hits (CD 1)” and “Greatest Hits (CD 2)” with one label become one item with two discs")
                Toggle("Import what each one cost", isOn: $store.options.includesPrices)
            }
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "What’s Added")
                if let plan = store.plan { summary(plan) } else { ProgressView().controlSize(.small) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func summary(_ plan: ImportPlan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(plan.items.isEmpty ? "No new CDs or records" : "\(plan.count(.cd).formatted()) CDs and \(plan.count(.vinyl).formatted()) records").font(.headline)
            Group {
                if plan.combined > 0 { Text("\(plan.combined.formatted()) more discs join the set they're from.") }
                if !plan.skipped.isEmpty {
                    Text("Left out, not CDs or records: " + plan.skipped.map { "\($0.count.formatted()) “\($0.format)”" }.joined(separator: ", ") + ".")
                }
                if plan.chartedSongs > 0 { Text("\(plan.chartedSongs.formatted()) songs come with their chart positions.") }
                if plan.alreadyImported > 0 {
                    Text(plan.fills.isEmpty ? "\(plan.alreadyImported.formatted()) were imported before and stay as they are."
                         : "\(plan.alreadyImported.formatted()) were imported before. \(plan.fills.count.formatted()) of them get what's still blank here: \(filled(plan)). Their covers, editions and everything you've changed stay as they are.")
                }
                if plan.taken > 0 {
                    Text("\(plan.taken.formatted()) get no label, because something in your collection has their number. It's in their notes.")
                }
                if !plan.repeated.isEmpty {
                    Text("Numbers the file has on more than one album, kept that way: " + plan.repeated.prefix(8).map(\.text).joined(separator: ", ")
                         + (plan.repeated.count > 8 ? "…" : "") + ". Label Check lists them.")
                }
            }
            .font(.callout).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func filled(_ plan: ImportPlan) -> String {
        [("songs as filed", plan.fills.contains { !$0.songs.isEmpty }), ("genres", plan.fills.contains { !$0.genres.isEmpty }),
         ("ratings", plan.fills.contains { $0.rating != nil }), ("release dates", plan.fills.contains { $0.releasedOn != nil }),
         ("the rest of long notes", plan.fills.contains { $0.notes != nil })].filter(\.1).map(\.0).formatted(.list(type: .and))
    }

    private func footer(_ store: CollectionImportStore) -> some View {
        HStack {
            if case .ready = store.phase {
                Text(store.fileName).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Button("Change…") { choose(store) }.buttonStyle(.link)
            }
            Spacer()
            if case .imported = store.phase {
                Button("Show Shelf") { dismiss(); model.showShelf() }.keyboardShortcut(.defaultAction)
            } else {
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                if let plan = store.plan {
                    if plan.clashes.isEmpty {
                        Text(plan.items.isEmpty && !plan.fills.isEmpty ? "\(plan.fills.count.formatted()) to fill in" : "\(plan.items.count.formatted()) to add").font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    } else {
                        Label("Two labels share numbers", systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.red)
                    }
                }
                Button("Import") { store.importPlan() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(store.plan.map { $0.isEmpty || !$0.clashes.isEmpty } ?? true)
            }
        }
    }

    private func choose(_ store: CollectionImportStore) {
        let panel = NSOpenPanel()
        panel.title = "Import from Music Collector"
        panel.allowedContentTypes = [UTType(filenameExtension: "muc")].compactMap { $0 }
        panel.allowsOtherFileTypes = true
        if panel.runModal() == .OK, let url = panel.url { store.read(url) }
    }
}

/// One kind of label: "LP · 1,417 records, 1–1429" and the numbers they get.
private struct PrefixRow: View {
    var prefix: ImportPrefix
    @Binding var offset: Int?
    /// The amount before the labels were unticked.
    @State private var last: Int?

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(prefix.prefix.isEmpty ? "No letters" : prefix.prefix).font(.headline)
                Text("\(prefix.count.formatted()) \(prefix.series == .cd ? "CDs" : "records"), \(prefix.lowest)–\(prefix.highest)")
                    .font(.callout).foregroundStyle(.secondary)
                Text(prefix.example).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 6) {
                    if offset != nil {
                        Text("Add").foregroundStyle(.secondary)
                        TextField("Added to the number", value: Binding(get: { offset ?? 0 }, set: { offset = min(max(0, $0), Sticker.maxNumber) }), format: .number)
                            .labelsHidden().multilineTextAlignment(.trailing).frame(width: 90)
                    }
                    Toggle("Number them", isOn: Binding(get: { offset != nil }, set: { if $0 { offset = last ?? 0 } else { last = offset; offset = nil } })).toggleStyle(.checkbox)
                }
                Text(result).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .padding(12)
    }

    private var result: String {
        guard let offset else { return "No labels" }
        let name = prefix.series == .cd ? "CD" : "Vinyl"
        return "\(name) #\((prefix.lowest + offset).formatted()) to #\((prefix.highest + offset).formatted())"
    }
}

/// The Shelf's line about imported albums being looked up.
struct ImportLookupStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let store = model.collectionImport
        if store.waiting > 0 {
            let total = store.waiting + store.found + store.notFound
            HStack(spacing: 10) {
                if store.isLookingUp {
                    ProgressView(value: Double(total - store.waiting), total: Double(total)).frame(width: 140)
                }
                Text(store.problem ?? "\(store.isLookingUp ? "Finding covers and details" : "Covers and details paused"): \((total - store.waiting).formatted()) of \(total.formatted()) imported albums")
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                Button(store.isLookingUp ? "Pause" : "Continue") { store.isLookingUp ? store.pause() : store.resume() }
                    .buttonStyle(.link).font(.callout)
            }
        }
    }
}
