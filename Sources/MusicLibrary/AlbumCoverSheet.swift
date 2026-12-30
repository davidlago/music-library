import AppKit
import MusicLibraryCore
import MusicLibraryUI
import SwiftUI

/// Image data turned into the JPEG saved as a cover: any format AppKit reads, scaled down to at most 1600 px.
enum CoverImage {
    static let maxPixels = 1600

    static func jpeg(from data: Data) -> Data? {
        guard let rep = NSBitmapImageRep(data: data) ?? NSImage(data: data).flatMap({ $0.tiffRepresentation }).flatMap(NSBitmapImageRep.init(data:)),
              rep.pixelsWide > 0, rep.pixelsHigh > 0 else { return nil }
        let longest = max(rep.pixelsWide, rep.pixelsHigh)
        if ImageTools.isJPEG(data), longest <= maxPixels { return data }
        guard let cg = rep.cgImage else { return nil }
        let scale = min(1, Double(maxPixels) / Double(longest))
        let w = max(1, Int(Double(rep.pixelsWide) * scale)), h = max(1, Int(Double(rep.pixelsHigh) * scale))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(.white)  // transparent PNGs get a white background, as JPEG has no alpha
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let scaled = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: scaled).representation(using: .jpeg, properties: [.compressionFactor: 0.9])
    }
}

/// Images the user brings to the cover and artist photo sheets: a file, a picture dragged from a web page (downloaded),
/// or the clipboard.
enum ImageInput {
    struct Failure: Error { let message: String }

    enum Pasted {
        case file(URL)
        case image(Data)
    }

    static func load(_ url: URL) async -> Result<(data: Data, source: String), Failure> {
        if url.isFileURL {
            let data = await Task.detached { try? Data(contentsOf: url) }.value
            guard let data else { return .failure(Failure(message: "Couldn't read \(url.lastPathComponent).")) }
            return .success((data, url.lastPathComponent))
        }
        guard let link = url.webLink else { return .failure(Failure(message: "Couldn't open that.")) }
        var request = URLRequest(url: link)
        request.setValue(AppInfo.userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request), NSImage(data: data) != nil else {
            return .failure(Failure(message: "Couldn't download that image."))
        }
        return .success((data, "Image from \(link.host() ?? "the web")"))
    }

    /// A copied file, else a copied image; nil when the clipboard has neither.
    static func pasted() -> Pasted? {
        let pb = NSPasteboard.general
        if let url = (pb.readObjects(forClasses: [NSURL.self]) as? [URL])?.first, url.isFileURL { return .file(url) }
        if let img = NSImage(pasteboard: pb), let data = img.tiffRepresentation { return .image(data) }
        return nil
    }
}

/// What the album page opens the cover sheet with: nothing, or an image dropped on the cover. The artist page opens
/// the photo sheet the same way.
struct CoverSheetRequest: Identifiable {
    let id = UUID()
    var image: Data?
    var source: String?
}

/// Find or upload a new cover for an album, like the cover column of the import screen: covers of matching releases on
/// the Cover Art Archive (the album's tagged release first), or an image from a file, a drag or the clipboard.
struct AlbumCoverSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let album: AlbumSummary
    let tracks: [Track]
    let request: CoverSheetRequest

    @AppStorage("embedCoverInFiles") private var embed = true
    @State private var current: Data?
    @State private var image: Data?
    @State private var source: String?
    @State private var searchAlbum = ""
    @State private var searchArtist = ""
    /// The album's own release and release group, kept first whatever is searched.
    @State private var chosen: String?
    @State private var downloading = false
    @State private var message: String?
    @State private var progress: (done: Int, total: Int)?
    @State private var applying = false
    @State private var dropTargeted = false

    private var embeddableCount: Int { AlbumCoverWriter.embeddable(tracks).count }
    /// The album's own release and release group.
    private var tagged: [CoverCandidate] {
        func mostCommon(_ values: [String?]) -> String? {
            let counts = values.compactMap { MBID.validated($0) }.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
            return counts.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }?.key
        }
        var tagged: [CoverCandidate] = []
        if let release = mostCommon(tracks.map(\.metadata.mbReleaseId)) {
            tagged.append(CoverCandidate(releaseId: release, title: album.album, detail: "The release your files are tagged with"))
        }
        if let group = mostCommon(tracks.map { $0.metadata.extended.mbReleaseGroupId }) {
            tagged.append(CoverCandidate(releaseGroupId: group, title: album.album, detail: "This album’s main cover on MusicBrainz"))
        }
        return tagged
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Album Cover").font(AppFont.display(28, weight: .heavy))
            HStack(alignment: .top, spacing: 20) {
                preview
                Divider()
                CoverSearchPane(album: $searchAlbum, artist: $searchArtist, chosen: $chosen, downloading: $downloading, own: tagged) { data, source in
                    use(data, source: source)
                }
            }
            Divider()
            footer
        }
        .padding(20)
        .frame(width: 780, height: 560)
        .onAppear {
            searchAlbum = album.album
            searchArtist = album.artist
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
            if let size = pixelSize(image ?? current) {
                Text(size).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Choose Image…", action: choose)
                Button("Paste", action: paste).help("Use an image you copied")
            }
            if image != nil { Button("Keep Current Cover") { image = nil; source = nil; chosen = nil }.buttonStyle(.link) }
            Text("Or drop an image file here.").font(.caption).foregroundStyle(.secondary)
            if let message { Text(message).font(.caption).foregroundStyle(.red).multilineTextAlignment(.center) }
            Spacer(minLength: 0)
        }
        .controlSize(.small)
        .frame(width: 250)
    }

    private func pixelSize(_ data: Data?) -> String? {
        guard let data, let rep = NSBitmapImageRep(data: data) else { return nil }
        return "\(rep.pixelsWide) × \(rep.pixelsHigh)"
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 12) {
            if let progress {
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1))).frame(width: 160)
                Text("Updating files… \(progress.done) of \(progress.total)").font(.callout).foregroundStyle(.secondary)
            } else if embeddableCount > 0 {
                Toggle("Also embed it in the album’s \(embeddableCount == 1 ? "file" : "\(embeddableCount) files")", isOn: $embed)
                    .help("Writes the cover into the album's mp3, flac and m4a files in your digital collection, so other players and exported copies show it too")
            }
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
                .disabled(applying)
            Button("Use This Cover") { Task { await apply() } }
                .keyboardShortcut(.defaultAction)
                .disabled(image == nil || applying || downloading)
        }
    }

    // MARK: Actions

    private func start() async {
        if let url = model.coverURL(forAlbum: album) {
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

    private func apply() async {
        guard let image, let jpeg = CoverImage.jpeg(from: image) else {
            message = "That image couldn't be converted to JPEG."
            return
        }
        applying = true
        defer { applying = false; progress = nil }
        let embedFiles = embed && embeddableCount > 0
        if embedFiles { progress = (0, embeddableCount) }
        do {
            let result = try await model.replaceCover(of: album, with: jpeg, embed: embedFiles) { done, total in
                Task { @MainActor in progress = (done, total) }
            }
            if !result.failures.isEmpty {
                let names = result.failures.prefix(3).map(\.file).joined(separator: ", ")
                model.errorMessage = "The cover was saved, but \(result.failures.count) file\(result.failures.count == 1 ? "" : "s") kept the old embedded art (\(names)\(result.failures.count > 3 ? "…" : "")): \(result.failures[0].message)"
            }
            dismiss()
        } catch {
            message = "Couldn't save the cover: \(error.localizedDescription)"
        }
    }
}
