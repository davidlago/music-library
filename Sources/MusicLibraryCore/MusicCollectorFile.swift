import Foundation

// Reading a CLZ Music Collector (Collectorz.com, Windows) database: a `.muc` file. The format isn't documented; this
// was worked out from a real one (file version 340). It's a stream of Delphi `TWriter` values: a type byte, then the
// value; lists run to an end marker. Text is the exception: an integer (its length) followed by the UTF-16 characters,
// with nothing to say that they follow, so `Reader` tells them apart by what comes next (type bytes are all under
// 0x16). Every record is a run of values with no names, so the fields are known by position.
//
// The file is untrusted: every read is bounds-checked, nesting is capped, and a layout that isn't the one known is
// refused (`MusicCollectorError.unsupported`) rather than guessed at.

public enum MusicCollectorError: Error, LocalizedError, Equatable {
    case notMusicCollector
    case unsupported(version: Int?)
    case damaged(offset: Int)

    public var errorDescription: String? {
        switch self {
        case .notMusicCollector: "This isn't a Music Collector database (a .muc file)."
        case .unsupported(let version):
            "This Music Collector file is from a version that can't be read yet\(version.map { " (file version \($0))" } ?? "")."
        case .damaged(let offset): "The Music Collector file is damaged or incomplete (at byte \(offset))."
        }
    }
}

/// One album in a Music Collector database, as it was entered there.
public struct MusicCollectorAlbum: Hashable, Sendable {
    public struct Track: Hashable, Sendable {
        public var title = ""
        public var artists: [String] = []
        public var seconds: Int?
        /// It points at an audio file on the PC.
        public var isFile = false
        /// Where it charted, as typed ("1 USA - 10 UK 1965"): the program's own field for it.
        public var chart = ""
        /// Its notes, who wrote it and who plays on it.
        public var note = ""

        public init(title: String = "", artists: [String] = [], seconds: Int? = nil, isFile: Bool = false, chart: String = "", note: String = "") {
            self.title = title; self.artists = artists; self.seconds = seconds; self.isFile = isFile; self.chart = chart; self.note = note
        }
    }

    public struct Disc: Hashable, Sendable {
        public var title = ""
        public var tracks: [Track] = []
        /// Where each track starts and then the lead-out, in CD frames, when the disc was read in a drive.
        public var offsets: [Int] = []

        public init(title: String = "", tracks: [Track] = [], offsets: [Int] = []) {
            self.title = title; self.tracks = tracks; self.offsets = offsets
        }

        /// The offsets as a table of contents, when they're whole: one per track, increasing, then the lead-out.
        public var toc: CDTOC? {
            guard let leadout = offsets.last, offsets.count == tracks.count + 1 else { return nil }
            return CDTOC(offsets: Array(offsets.dropLast()), leadout: leadout)
        }
    }

    /// The album's own ID in Music Collector: a lowercase UUID.
    public var id: String
    public var title = ""
    /// As displayed there ("BEATLES, THE", "VA").
    public var artists: [String] = []
    public var year: Int?
    public var genres: [String] = []
    /// The release's month and day, which come with `year`.
    public var releasedOn: ReleaseDate?
    /// The user's rating, 1…10.
    public var rating: Int?
    public var recordLabel = ""
    /// The catalog number field, which many people use for the label on their shelf ("CD 12", "LP 0361").
    public var catalogNumber = ""
    /// The format's name, in the user's own words and language ("CD", "Vinyl", "Archivos").
    public var format = ""
    public var purchasedOn: PurchaseDay?
    public var price: Decimal?
    public var barcode = ""
    public var notes = ""
    public var addedAt: Date?
    public var discs: [Disc] = []

    public init(id: String) { self.id = id }

    /// Its songs are files on the PC.
    public var hasFiles: Bool { discs.contains { $0.tracks.contains(where: \.isFile) } }
}

public struct MusicCollectorFile: Sendable {
    public var version: Int
    public var albums: [MusicCollectorAlbum]

    public init(version: Int, albums: [MusicCollectorAlbum]) { self.version = version; self.albums = albums }

    public static func read(_ url: URL) throws -> MusicCollectorFile {
        try read(try Data(contentsOf: url, options: .mappedIfSafe))
    }

    public static func read(_ data: Data) throws -> MusicCollectorFile {
        try data.withUnsafeBytes { try parse($0) }
    }

    // MARK: Layout

    /// Which of the file's lists is which, counted in order, and how many values a record of each has.
    private enum Section {
        static let trackField = 2, labels = 4, genres = 5, formats = 10, years = 11, musicians = 22, artists = 24, trackValues = 25, albums = 30
    }
    private static let albumFields = 80, discFields = 51, trackFields = 47
    private static let maxAlbums = 1_000_000

    private static func parse(_ bytes: UnsafeRawBufferPointer) throws -> MusicCollectorFile {
        var reader = Reader(bytes: bytes)
        guard case .text("Collectorz.com")? = try? reader.value(), case .text("Music")? = try? reader.value() else {
            throw MusicCollectorError.notMusicCollector
        }
        let version = (try reader.value()).int ?? 0
        let unsupported = MusicCollectorError.unsupported(version: version)
        var section = 0
        var labels: [Int: Name] = [:], genres: [Int: Name] = [:], formats: [Int: Name] = [:], years: [Int: Name] = [:]
        var artists: [Int: Name] = [:], musicians: [Int: Name] = [:], trackValues: [Int: Name] = [:], trackField = ""
        while section < Section.albums {
            guard case .list(let list) = try reader.value() else { continue }
            switch section {
            case Section.labels: labels = try table(list, or: unsupported)
            case Section.genres: genres = try table(list, or: unsupported)
            case Section.formats: formats = try table(list, or: unsupported)
            case Section.years: years = try table(list, or: unsupported)
            case Section.artists: artists = try table(list, or: unsupported)
            // Extras: a file whose lists are something else is still read, without them.
            case Section.trackField: trackField = list.count > 1 ? list[1].text : ""
            case Section.musicians: musicians = (try? table(list, or: unsupported)) ?? [:]
            case Section.trackValues: trackValues = (try? table(list, or: unsupported)) ?? [:]
            default: break
            }
            section += 1
        }
        guard try reader.beginList() else { throw unsupported }
        // A field for songs that the user names and fills in ("Posicion en listas"): chart positions when most of its
        // values read as such, else a note under its name.
        let values = trackValues.values.map(\.name).filter { $0.contains { $0.isLetter || $0.isNumber } }
        let hasCharts = !values.isEmpty && values.lazy.filter { ChartPosition.parse($0) != nil }.count * 2 > values.count

        var albums: [MusicCollectorAlbum] = []
        while true {
            var record: [Value] = []
            record.reserveCapacity(albumFields)
            while record.count < albumFields {
                let v = try reader.value()
                if case .end = v { break }
                record.append(v)
            }
            if record.isEmpty { break }
            guard record.count == albumFields, let id = guid(record[2]), albums.count < maxAlbums,
                  case .list(let discs) = record[62], discs.count % discFields == 0 else { throw unsupported }
            var a = MusicCollectorAlbum(id: id)
            a.title = record[6].text
            a.artists = record[14].ids.compactMap { artists[$0]?.best }.filter { !$0.isEmpty }
            a.year = record[8].int.flatMap { years[$0] }.flatMap { year($0.name) }
            if let year = a.year, let month = record[9].int, (1...12).contains(month) {
                let day = record[10].int.flatMap { (1...31).contains($0) ? $0 : nil }
                a.releasedOn = ReleaseDate(year: year, month: month, day: day) ?? ReleaseDate(year: year, month: month)
            }
            a.rating = record[22].int.flatMap { (1...10).contains($0) ? $0 : nil }
            a.genres = record[15].ids.compactMap { genres[$0]?.name }
            a.recordLabel = record[24].int.flatMap { labels[$0]?.name } ?? ""
            a.catalogNumber = record[25].text
            a.format = record[35].int.flatMap { formats[$0]?.name } ?? ""
            if let y = record[38].int.flatMap({ years[$0] }).flatMap({ year($0.name) }), let m = record[39].int, let d = record[40].int {
                a.purchasedOn = PurchaseDay(year: y, month: m, day: d)
            }
            if let p = record[41].double, p > 0, p < 1_000_000 {
                a.price = Decimal(string: String(format: "%.2f", p), locale: Locale(identifier: "en_US_POSIX"))
            }
            a.barcode = record[53].text
            a.notes = record[21].text.replacingOccurrences(of: "\\n", with: "\n")
            a.addedAt = record[74].double.flatMap(date)
            for start in stride(from: 0, to: discs.count, by: discFields) {
                guard case .list(let tracks) = discs[start + 41], tracks.count % trackFields == 0 else { throw unsupported }
                var disc = MusicCollectorAlbum.Disc(title: discs[start + 6].text)
                disc.offsets = discs[start + 46].text.split(separator: " ").prefix(101).compactMap { Int($0) }
                for t in stride(from: 0, to: tracks.count, by: trackFields) {
                    let own = tracks[t + 32].ids.compactMap { trackValues[$0]?.name }.filter { $0.contains { $0.isLetter || $0.isNumber } }
                        .joined(separator: " - ")
                    var notes = [tracks[t + 22].text.replacingOccurrences(of: "\\n", with: "\n")]
                    if !hasCharts, !own.isEmpty { notes.append(trackField.isEmpty ? own : "\(trackField): \(own)") }
                    let writers = tracks[t + 29].ids.compactMap { artists[$0]?.best }.filter { !$0.isEmpty }
                    if !writers.isEmpty { notes.append("Written by " + writers.joined(separator: ", ")) }
                    let players = tracks[t + 31].ids.compactMap { musicians[$0]?.name }.filter { !$0.isEmpty }
                    if !players.isEmpty { notes.append("With " + players.joined(separator: ", ")) }
                    disc.tracks.append(MusicCollectorAlbum.Track(
                        title: tracks[t + 7].text, artists: tracks[t + 15].ids.compactMap { artists[$0]?.best }.filter { !$0.isEmpty },
                        seconds: tracks[t + 43].int.flatMap { (1...86_400).contains($0) ? $0 : nil },
                        isFile: !tracks[t + 39].text.isEmpty, chart: hasCharts ? own : "", note: notes.filter { !$0.isEmpty }.joined(separator: "\n")))
                }
                a.discs.append(disc)
            }
            albums.append(a)
        }
        return MusicCollectorFile(version: version, albums: albums)
    }

    private struct Name {
        var name: String
        /// Artists have a sort name too ("Denver, John").
        var sort: String

        /// The name, with the sort name's capitals when the name is all capitals and they're the same words:
        /// "JOHN DENVER" and "Denver, John" make "John Denver".
        var best: String {
            guard !sort.isEmpty, name == name.uppercased(), sort != sort.uppercased() else { return name }
            var candidates = [sort]
            if let comma = sort.range(of: ", ") {
                candidates.append(sort[comma.upperBound...] + " " + sort[..<comma.lowerBound])
            }
            let wanted = [name, MusicCollectorNames.articleFirst(name)].map { $0.lowercased() }
            return candidates.first { wanted.contains($0.lowercased()) } ?? name
        }
    }

    /// A lookup list: records of the same length, each with its ID first, a flag fifth and its name seventh.
    private static func table(_ list: [Value], or error: MusicCollectorError) throws -> [Int: Name] {
        guard !list.isEmpty else { return [:] }
        let length = (7...24).first { n in
            list.count % n == 0 && stride(from: 0, to: list.count, by: n).allSatisfy { list[$0].int != nil && list[$0 + 4].isBool }
        }
        guard let length else { throw error }
        var out: [Int: Name] = [:]
        for i in stride(from: 0, to: list.count, by: length) {
            guard let id = list[i].int else { continue }
            out[id] = Name(name: list[i + 6].text, sort: length > 9 ? list[i + 9].text : "")
        }
        return out
    }

    private static func guid(_ v: Value) -> String? {
        let s = v.text
        guard s.count == 38, s.hasPrefix("{"), s.hasSuffix("}") else { return nil }
        return UUID(uuidString: String(s.dropFirst().dropLast()))?.uuidString.lowercased()
    }

    /// The four-digit year a name is or has in it: years are typed by hand there ("1994", "`05").
    private static func year(_ s: String) -> Int? {
        s.split(whereSeparator: { !("0"..."9").contains($0) }).lazy.compactMap { $0.count == 4 ? Int($0) : nil }
            .first { (1900...2100).contains($0) }
    }

    /// Days since 1899-12-30, in local time (Delphi's `TDateTime`).
    private static func date(_ days: Double) -> Date? {
        guard days.isFinite, (20_000...80_000).contains(days),
              let start = Calendar(identifier: .gregorian).date(from: DateComponents(year: 1899, month: 12, day: 30)) else { return nil }
        return start.addingTimeInterval(days * 86_400)
    }

    // MARK: Values

    indirect enum Value {
        case int(Int), bool(Bool), double(Double), text(String), list([Value]), none, end

        var int: Int? { if case .int(let n) = self { n } else { nil } }
        var isBool: Bool { if case .bool = self { true } else { false } }
        /// Empty text is written as the number 0.
        var text: String {
            if case .text(let s) = self { s.trimmingCharacters(in: .whitespacesAndNewlines) } else { "" }
        }
        var double: Double? {
            switch self {
            case .double(let d): d.isFinite ? d : nil
            case .int(let n): Double(n)
            default: nil
            }
        }
        var ids: [Int] { if case .list(let l) = self { l.compactMap(\.int) } else { [] } }
    }

    struct Reader {
        let bytes: UnsafeRawBufferPointer
        var at = 0
        private static let maxDepth = 24

        init(bytes: UnsafeRawBufferPointer) { self.bytes = bytes }

        private mutating func take(_ n: Int) throws -> Int {
            guard n >= 0, n <= bytes.count - at else { throw MusicCollectorError.damaged(offset: at) }
            defer { at += n }
            return at
        }

        private mutating func number<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
            T(littleEndian: bytes.loadUnaligned(fromByteOffset: try take(MemoryLayout<T>.size), as: T.self))
        }

        /// Starts reading the next list value by value; false when the next value isn't one. Skips other values first.
        mutating func beginList() throws -> Bool {
            while at < bytes.count {
                if bytes[at] == 1 { at += 1; return true }
                if case .end = try value() { return false }
            }
            return false
        }

        mutating func value(depth: Int = 0) throws -> Value {
            let start = at
            switch bytes[try take(1)] {
            case 0: return .end
            case 1:
                guard depth < Self.maxDepth else { throw MusicCollectorError.damaged(offset: start) }
                var list: [Value] = []
                while true {
                    let v = try value(depth: depth + 1)
                    if case .end = v { return .list(list) }
                    list.append(v)
                }
            case 2: return try integerOrText(Int(try number(Int8.self)))
            case 3: return try integerOrText(Int(try number(Int16.self)))
            case 4: return try integerOrText(Int(try number(Int32.self)))
            case 5:
                // 80-bit extended: a 64-bit significand, then the sign and a 15-bit exponent.
                let significand = try number(UInt64.self), top = try number(UInt16.self)
                let exponent = Int(top & 0x7fff)
                guard significand != 0 else { return .double(0) }
                guard exponent < 0x7fff else { return .none }
                let magnitude = scalbn(Double(significand), exponent - 16383 - 63)
                return .double(top & 0x8000 != 0 ? -magnitude : magnitude)
            case 6, 7:
                let n = Int(try number(UInt8.self))
                return .text(String(decoding: bytes[try range(n)], as: UTF8.self))
            case 8: return .bool(false)
            case 9: return .bool(true)
            case 10: _ = try take(Int(try number(UInt32.self))); return .none
            case 12, 20:
                let n = Int(try number(UInt32.self))
                return .text(String(decoding: bytes[try range(n)], as: UTF8.self))
            case 13: return .none
            case 15: return .double(Double(Float(bitPattern: try number(UInt32.self))))
            case 16: return .double(Double(try number(Int64.self)) / 10_000)
            case 17, 21: return .double(Double(bitPattern: try number(UInt64.self)))
            case 18: return .text(try utf16(Int(try number(UInt32.self))))
            case 19: return .int(Int(try number(Int64.self)))
            default: throw MusicCollectorError.damaged(offset: start)
            }
        }

        private mutating func range(_ n: Int) throws -> Range<Int> {
            let start = try take(n)
            return start..<(start + n)
        }

        private mutating func utf16(_ n: Int) throws -> String {
            guard n <= bytes.count / 2 else { throw MusicCollectorError.damaged(offset: at) }
            let start = try take(n * 2)
            var units: [UInt16] = []
            units.reserveCapacity(n)
            for i in 0..<n { units.append(unit(start + i * 2)) }
            return String(decoding: units, as: UTF16.self)
        }

        private func unit(_ offset: Int) -> UInt16 {
            UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
        }

        private mutating func integerOrText(_ n: Int) throws -> Value {
            isText(n) ? .text(try utf16(n)) : .int(n)
        }

        /// Whether the integer just read is the length of text that follows. A byte of 0x16 or more can't start a
        /// value, so it's text. A lower one usually is a value, but also the low half of a line break or of letters
        /// like "Č" or "Д": text then only if all of it reads as such.
        private func isText(_ n: Int) -> Bool {
            guard n > 0, n <= (bytes.count - at) / 2 else { return false }
            if bytes[at] >= 0x16 { return true }
            let first = unit(at)
            if [9, 10, 13].contains(first) { return n > 1 && bytes[at + 3] == 0 && bytes[at + 2] >= 9 }
            guard bytes[at + 1] != 0, n > 2, !(0x2000...0x200f).contains(first) else { return false }
            for i in 0..<n {
                let u = unit(at + i * 2)
                let plain = (0x20..<0x600).contains(u) || (0x1e00..<0x2200).contains(u) || [9, 10, 13].contains(u)
                if !plain || (u >= 0x100 && u & 0xff == 0) { return false }
            }
            return true
        }
    }
}

/// Artist names as they're filed in Music Collector.
enum MusicCollectorNames {
    private static let articles: Set<String> = ["the", "a", "an", "los", "las", "la", "el", "le", "les", "die", "der", "das", "os", "as",
                                                "gli", "il", "i"]

    /// "BEATLES, THE" → "THE BEATLES".
    static func articleFirst(_ name: String) -> String {
        guard let comma = name.range(of: ", ", options: .backwards) else { return name }
        let last = name[comma.upperBound...].trimmingCharacters(in: .whitespaces)
        guard articles.contains(last.lowercased()) else { return name }
        return last + " " + name[..<comma.lowerBound]
    }

    static func isVarious(_ name: String) -> Bool {
        ["va", "v.a.", "v/a", "various", "various artists", "varios", "varios artistas", "various interpreters"]
            .contains(name.trimmingCharacters(in: .whitespaces).lowercased())
    }

    /// The credit as this app writes it: articles first, "Various Artists" for "VA", several artists joined.
    static func credit(_ artists: [String]) -> String {
        if artists.contains(where: isVarious) { return "Various Artists" }
        return CreditDerivation.dedupe(artists.map(articleFirst)).joined(separator: " & ")
    }
}
