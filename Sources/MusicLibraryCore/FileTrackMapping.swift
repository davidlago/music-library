import Foundation

/// Import Files… on a copy's page: files ripped or transferred outside the app (an external CD ripper's "TRK1.WAV",
/// "TRK2.WAV"…, a record's transfer), each matched to a track of the copy's release before they're imported.
public enum FileTrackMapping {
    public struct File: Hashable, Sendable {
        public var name: String
        public var duration: Double?
        /// The disc and track number the file's tags give, if any.
        public var disc: Int?
        public var track: Int?

        public init(name: String, duration: Double? = nil, disc: Int? = nil, track: Int? = nil) {
            self.name = name; self.duration = duration; self.disc = disc; self.track = track
        }
    }

    /// The order the files play in (indices into `files`): by their disc and track tags when every file has a
    /// track number and no two share one, else by name as Finder sorts it ("TRK2" before "TRK10").
    public static func order(_ files: [File]) -> [Int] {
        let numbered = files.allSatisfy { $0.track != nil }
            && Set(files.map { "\($0.disc ?? 1)-\($0.track ?? 0)" }).count == files.count
        return files.indices.sorted { a, b in
            let x = files[a], y = files[b]
            if numbered, (x.disc ?? 1, x.track ?? 0) != (y.disc ?? 1, y.track ?? 0) {
                return (x.disc ?? 1, x.track ?? 0) < (y.disc ?? 1, y.track ?? 0)
            }
            let byName = x.name.localizedStandardCompare(y.name)
            return byName == .orderedSame ? a < b : byName == .orderedAscending
        }
    }

    /// Each track's file (track index → file index; tracks without one are left out): the files in `order` onto the
    /// tracks in order. With fewer files than tracks (one disc of a set, say) or more (a hidden track), the shorter
    /// list lines up with the run of the longer whose lengths are closest; with no lengths to compare, from the start.
    public static func map(files: [File], trackDurations: [Double?]) -> [Int: Int] {
        let ordered = order(files)
        guard !ordered.isEmpty, !trackDurations.isEmpty else { return [:] }
        let fewerFiles = ordered.count <= trackDurations.count
        let short = fewerFiles ? ordered.count : trackDurations.count
        let long = fewerFiles ? trackDurations.count : ordered.count
        func pair(_ i: Int, offset: Int) -> (track: Int, file: Int) {
            fewerFiles ? (offset + i, ordered[i]) : (i, ordered[offset + i])
        }
        var best = 0, bestCost = Double.infinity
        for offset in 0...(long - short) {
            var total = 0.0, compared = 0
            for i in 0..<short {
                let p = pair(i, offset: offset)
                guard let a = trackDurations[p.track], let b = files[p.file].duration else { continue }
                total += abs(a - b)
                compared += 1
            }
            guard compared > 0 else { continue }
            let cost = total / Double(compared)
            if cost < bestCost { best = offset; bestCost = cost }
        }
        var result: [Int: Int] = [:]
        for i in 0..<short {
            let p = pair(i, offset: best)
            result[p.track] = p.file
        }
        return result
    }

    /// Whether a file is too far from a track's length to be its rip or transfer: more than 3 seconds and more than 2%
    /// apart. Unknown lengths never differ.
    public static func lengthsDiffer(_ a: Double?, _ b: Double?) -> Bool {
        guard let a, let b, a.isFinite, b.isFinite else { return false }
        let gap = abs(a - b)
        return gap > 3 && gap > 0.02 * max(a, b)
    }

    /// A title for a file with no title tag, from its name: nil for a name that's only a track number ("TRK1",
    /// "Track 01", "01"), which says nothing about the song.
    public static func title(fromName stem: String) -> String? {
        let parsed = FilenameParser.parse(stem: stem).title.trimmingCharacters(in: .whitespaces)
        let generic = #"^(?i)(trk|track|audio ?track|piste|titel)?[\s_\-.]*\d{1,3}$"#
        if parsed.isEmpty || parsed.range(of: generic, options: .regularExpression) != nil
            || stem.range(of: generic, options: .regularExpression) != nil { return nil }
        return parsed
    }
}

#if os(macOS)
/// Imports a file matched to a track: WAV and AIFF (which can't hold the library's tags) are encoded to FLAC first,
/// like the app's own rips; other formats are imported as they are.
public struct MatchedFileImporter: Sendable {
    public let tools: ToolLocator
    public init(tools: ToolLocator = ToolLocator()) { self.tools = tools }

    public static func encodesToFLAC(_ url: URL) -> Bool {
        ["wav", "aif", "aiff"].contains(url.pathExtension.lowercased())
    }

    public func importFile(_ item: ImportItem, metadata: TrackMetadata, cover: Data?, service: ImportService,
                           workDir: URL) async throws -> Track {
        guard Self.encodesToFLAC(item.sourceURL) else {
            return try await service.commit(item, metadata: metadata, cover: cover)
        }
        let ffmpeg = try tools.require("ffmpeg")
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        let number = metadata.trackNo.map { String(format: "%02d", $0) } ?? "00"
        let flac = workDir.appendingPathComponent("\(number) \(UUID().uuidString).flac")
        defer { try? FileManager.default.removeItem(at: flac) }
        do {
            _ = try await ProcessRunner.run(ffmpeg, ["-nostdin", "-v", "error", "-y", "-i", item.sourceURL.path,
                                                     "-map", "0:a:0", "-c:a", "flac", "-compression_level", "8", flac.path])
        } catch {
            // Audio FLAC can't hold (floating-point samples, say): imported as it is.
            try Task.checkCancellation()
            return try await service.commit(item, metadata: metadata, cover: cover)
        }
        try Task.checkCancellation()
        let encoded = try await service.prepare(flac)
        return try await service.commit(encoded, metadata: metadata, cover: cover ?? item.embeddedCover)
    }
}
#endif
