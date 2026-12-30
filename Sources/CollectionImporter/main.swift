// Imports a Music Collector (.muc) file into a library folder without the app, to try an import on a library of its own:
//
//     swift run -c release CollectionImporter <file.muc> [<library folder>] [--offset OR=10000]… [--no-lookup] [--limit N]
//
// Without a folder it only says what's in the file and what an import would do. Offsets are the import sheet's: added to
// that prefix's numbers ("none" leaves its albums unnumbered); the others keep the suggested ones. Run it again on the
// same folder to go on looking up what's left. It never opens the app's default library.
#if os(macOS)
import Foundation
import MusicLibraryCore

func fail(_ s: String) -> Never { FileHandle.standardError.write(Data((s + "\n").utf8)); exit(1) }
func say(_ s: String) { print(s); fflush(stdout) }

var paths: [String] = [], offsets: [String: Int?] = [:], lookUp = true, limit = Int.max
var arguments = CommandLine.arguments.dropFirst()
while let a = arguments.popFirst() {
    switch a {
    case "--no-lookup": lookUp = false
    case "--limit":
        guard let n = arguments.popFirst().flatMap({ Int($0) }) else { fail("--limit needs a number") }
        limit = n
    case "--offset":
        guard let pair = arguments.popFirst()?.split(separator: "=", maxSplits: 1), pair.count == 2,
              pair[1] == "none" || Int(pair[1]) != nil else { fail("--offset needs PREFIX=NUMBER or PREFIX=none") }
        offsets[pair[0].uppercased()] = .some(Int(pair[1]))
    default: paths.append(a)
    }
}
guard (1...2).contains(paths.count) else {
    fail("usage: CollectionImporter <file.muc> [<library folder>] [--offset PREFIX=NUMBER|none]… [--no-lookup] [--limit N]")
}

let file = try MusicCollectorFile.read(URL(fileURLWithPath: paths[0]))
let prefixes = CollectionImporter.prefixes(file)
var options = CollectionImporter.suggestedOptions(for: prefixes)
for (prefix, offset) in offsets {
    let matching = prefixes.filter { $0.prefix == prefix }
    if matching.isEmpty { fail("No label starts with \(prefix).") }
    for p in matching { options.offsets[p.id] = .some(offset) }
}
say("\(file.albums.count) albums (file version \(file.version))")
for p in prefixes {
    let offset = (options.offsets[p.id] ?? .some(0)).map { "+\($0)" } ?? "no numbers"
    say("  \(p.series.rawValue) \"\(p.prefix)\": \(p.count) labels, \(p.lowest)–\(p.highest), \(offset)")
}

func summarize(_ plan: ImportPlan) {
    say("\(plan.count(.cd)) CDs and \(plan.count(.vinyl)) records to add; \(plan.combined) discs joined to their sets; "
        + "\(plan.alreadyImported) imported before; \(plan.taken) numbers already taken")
    if !plan.fills.isEmpty {
        say("  filled in on \(plan.fills.count) of them: \(plan.fills.filter { !$0.songs.isEmpty }.count) with songs, "
            + "\(plan.fills.filter { !$0.genres.isEmpty }.count) with genres, \(plan.fills.filter { $0.rating != nil }.count) ratings, "
            + "\(plan.fills.filter { $0.releasedOn != nil }.count) release dates, \(plan.fills.filter { $0.notes != nil }.count) notes")
    }
    say("  songs with chart positions: \(plan.chartedSongs)")
    for s in plan.skipped { say("  skipped \(s.count): \(s.format)") }
    say("  numbers used more than once in the file: \(plan.repeated.count)")
}

guard paths.count == 2 else {
    summarize(CollectionImporter.plan(file, options: options, existing: []))
    exit(0)
}
let root = URL(fileURLWithPath: paths[1], isDirectory: true)
guard root.resolvingSymlinksInPath().standardizedFileURL.path.lowercased()
        != LibraryLocation.defaultRoot.resolvingSymlinksInPath().standardizedFileURL.path.lowercased() else {
    fail("That's the app's own library. Import into it from the app.")
}
let db = try LibraryLocation.openDatabase(root: root)
let plan = CollectionImporter.plan(file, options: options, existing: try db.collectionItems().items, existingSongs: try db.collectionSongIDs())
summarize(plan)
guard plan.clashes.isEmpty else { fail("\(plan.clashes.count) numbers would be shared by two prefixes; choose other offsets.") }
say("Added \(try db.saveImport(plan)) items to \(root.path)")
guard lookUp else { exit(0) }

// `--limit` takes a sample from all over the collection.
let left = try db.importLookups().filter { $0.state == .waiting }
let waiting = left.count <= limit ? left : stride(from: 0, to: left.count, by: left.count / max(limit, 1)).prefix(limit).map { left[$0] }
let matcher = CollectionImportMatcher(sources: .init(musicBrainz: MusicBrainzClient(), coverArt: CoverArtClient(), discogs: nil))
say("Looking up \(waiting.count)…")
actor Progress {
    var done = 0, found = 0, covers = 0
    let started = Date()
    func add(_ matches: [ImportMatch], of total: Int) -> String {
        done += matches.count
        found += matches.filter { $0.edition != nil }.count
        covers += matches.filter { $0.cover != nil }.count
        return "\(done)/\(total): \(found) found, \(covers) covers, \(Int(Date().timeIntervalSince(started))) s"
    }
}
let progress = Progress()
try await matcher.run(waiting, items: try db.collectionItems().items) { matches in
    try db.applyImportMatches(matches, root: root)
    if !matches.isEmpty { say(await progress.add(matches, of: waiting.count)) }
}
if limit == .max { say("Artist names tidied on \(try db.adoptImportedArtistNames()) items") }
#endif
