import Charts
import MusicLibraryCore
import MusicLibraryUI
import SwiftUI

// The Charts pane of Insights: the songs on your CDs, records and downloads that charted (`ChartStats`). The filters at the
// top apply to everything below, and what's below sets them: a year, decade, artist or genre clicked narrows the page to it.

struct ChartsContent: View {
    @Environment(AppModel.self) private var model
    let library: ChartLibrary
    @State private var filter = ChartFilter()
    /// The artist filtered to, as shown.
    @State private var artistName = ""
    @State private var stats: ChartStats?

    private struct Request: Hashable { var filter: ChartFilter; var version: Int }

    var body: some View {
        if library.songs.isEmpty {
            VStack(spacing: 14) {
                EmptyState("No Chart Positions Yet", systemImage: "chart.bar.fill",
                           description: Text("Enter where songs charted when you add a CD or record, or with Chart Positions… on its page, and this fills in with your hits: number ones, the years they're from, the artists and albums with most of them, and the US against the UK."))
                Button("Add to Physical Collection…") { model.addToCollection() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                ChartFilterBar(library: library, filter: $filter, artistName: artistName)
                Divider()
                if let stats { page(stats) } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .task(id: Request(filter: filter, version: model.collectionVersion)) {
                let library = library, filter = filter
                let made = await Task.detached(priority: .userInitiated) { ChartStats(library: library, filter: filter) }.value
                if !Task.isCancelled { stats = made }
            }
            // `library` arrives a moment after the version it's of.
            .onChange(of: library.songs) {
                let library = library, filter = filter
                Task {
                    let made = await Task.detached(priority: .userInitiated) { ChartStats(library: library, filter: filter) }.value
                    if filter == self.filter { stats = made }
                }
            }
        }
    }

    private func page(_ stats: ChartStats) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if stats.hits.isEmpty {
                    EmptyState("No Songs Match", systemImage: "line.3.horizontal.decrease.circle",
                               description: Text("None of your charted songs fit these filters together."))
                        .frame(height: 300)
                } else {
                    tiles(stats)
                    ChartYearsCard(stats: stats) { filter.years = $0 }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 400), spacing: 18, alignment: .top)], alignment: .leading, spacing: 18) {
                        ChartGroupsCard(title: "Artists", subtitle: "Who your hits are by", sorts: filter.height != .one, groups: stats.artists, help: "Show only their hits") {
                            artistName = $0.name
                            filter.artistKey = filter.artistKey == $0.id ? nil : $0.id
                        }
                        ChartGroupsCard(title: "Albums", subtitle: "The CDs, records and downloads with most hits", sorts: filter.height != .one, groups: stats.albums, help: "Open it") {
                            model.showItem(id: $0.id)
                        }
                        ChartRivalryCard(rivalry: stats.rivalry)
                        ChartBandsCard(stats: stats)
                        ChartGroupsCard(title: "Decades", subtitle: "With the artist who has most hits in each", sorts: filter.height != .one, groups: stats.decades, ranks: false, help: "Show only this decade") {
                            guard let decade = Int($0.id) else { return }
                            filter.years = filter.years == decade...(decade + 9) ? nil : decade...(decade + 9)
                        }
                        if !stats.genres.isEmpty {
                            ChartGroupsCard(title: "Genres", subtitle: "A song counts in each of its album's genres", sorts: filter.height != .one, groups: stats.genres, help: "Show only this genre") {
                                filter.genre = filter.genre == $0.name ? nil : $0.name
                            }
                        }
                        if stats.charts.count > 1 {
                            ChartGroupsCard(title: "Charts", subtitle: "Where they charted", sorts: filter.height != .one, groups: stats.charts, help: "Show only this chart") {
                                guard !$0.id.isEmpty else { return }
                                filter.chart = filter.chart == $0.id ? nil : $0.id
                            }
                        }
                    }
                    ChartSongsCard(stats: stats)
                    if stats.facts.count > 1 {
                        InsightCard(title: "Fun Facts") {
                            FactsGrid(facts: stats.facts.map { FunFact(icon: $0.icon, title: $0.title, value: $0.value, detail: $0.detail, itemID: $0.itemID) })
                        }
                    }
                }
                rest
            }
            .padding(20)
        }
    }

    private func tiles(_ stats: ChartStats) -> some View {
        let t = stats.total
        func share(_ n: Int) -> String { "\((Double(n) / Double(max(t.songs, 1))).formatted(.percent.precision(.fractionLength(0)))) of them" }
        return TileGrid {
            InsightTile(value: t.songs.formatted(), label: t.songs == 1 ? "Charted song" : "Charted songs", icon: "chart.bar.fill",
                        detail: "each counted once, however many copies it's on")
            InsightTile(value: t.ones.formatted(), label: t.ones == 1 ? "Number one" : "Number ones", icon: "crown", detail: share(t.ones))
            InsightTile(value: t.allTopTen.formatted(), label: "Top 10", icon: "10.circle", detail: share(t.allTopTen))
            InsightTile(value: t.allTopForty.formatted(), label: "Top 40", icon: "40.circle", detail: share(t.allTopForty))
            InsightTile(value: stats.albumCount.formatted(), label: stats.albumCount == 1 ? "Album" : "Albums", icon: "square.stack",
                        detail: "of \(library.itemCount.formatted()) you own")
            InsightTile(value: stats.artistCount.formatted(), label: stats.artistCount == 1 ? "Artist" : "Artists", icon: "music.mic")
        }
    }

    /// The albums still to fill in, and what couldn't be read.
    private var rest: some View {
        let without = library.itemCount - library.chartedItemCount
        return VStack(alignment: .leading, spacing: 8) {
            if without > 0 {
                Button("Show the \(without.formatted()) \(without == 1 ? "album" : "albums") without chart positions") { model.showShelf(query: "chart:none") }
                    .buttonStyle(.link)
                    .help("Open one and choose Chart Positions… to fill it in")
            }
            if !library.oddYears.isEmpty {
                FlowLayout(spacing: 6) {
                    Text("Check the year of").foregroundStyle(.secondary)
                    ForEach(library.oddYears.prefix(20)) { o in
                        Button("\(o.title) (\(String(o.year)))") { model.showItem(id: o.itemID) }.buttonStyle(.link)
                    }
                }
                .help("There were no charts that early, so these count without a year")
            }
            if library.unreadable > 0 {
                Text("\(library.unreadable.formatted()) \(library.unreadable == 1 ? "song has" : "songs have") text that isn't a chart position, and \(library.unreadable == 1 ? "isn't" : "aren't") counted.")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.callout)
    }
}

// MARK: Filters

/// The filters everything on the page goes by.
struct ChartFilterBar: View {
    let library: ChartLibrary
    @Binding var filter: ChartFilter
    let artistName: String

    var body: some View {
        FlowLayout(spacing: 10) {
            Picker("Place", selection: $filter.height) { ForEach(ChartFilter.Height.allCases) { Text($0.name).tag($0) } }
                .pickerStyle(.segmented).fixedSize()
                .help("How high a song got")
            Picker("Chart", selection: $filter.chart) {
                Text("All Charts").tag(String?.none)
                Divider()
                ForEach(library.charts, id: \.self) { Text($0).tag(Optional($0)) }
            }
            .fixedSize()
            Picker("Years", selection: $filter.years) {
                Text("All Years").tag(ClosedRange<Int>?.none)
                Divider()
                ForEach(library.decades, id: \.self) { Text(verbatim: "\($0)s").tag(Optional($0...($0 + 9))) }
                if let y = filter.years, y.count == 1 {
                    Divider()
                    Text(verbatim: String(y.lowerBound)).tag(Optional(y))
                }
            }
            .fixedSize()
            if library.media.count > 1 {
                Picker("Medium", selection: $filter.medium) {
                    Text("All Media").tag(CollectionMedium?.none)
                    Divider()
                    ForEach(library.media, id: \.self) { Text(CollectionInsightText.plural($0)).tag(Optional($0)) }
                }
                .fixedSize()
            }
            if !library.genres.isEmpty {
                Picker("Genre", selection: $filter.genre) {
                    Text("All Genres").tag(String?.none)
                    Divider()
                    ForEach(genres, id: \.self) { Text($0).tag(Optional($0)) }
                }
                .fixedSize()
            }
            if filter.artistKey != nil {
                Button { filter.artistKey = nil } label: { Label(artistName, systemImage: "xmark") }
                    .buttonStyle(.outline).controlSize(.small)
                    .help("Show every artist's hits again")
            }
            if !filter.isEmpty {
                Button("Reset") { filter = ChartFilter() }.buttonStyle(.link)
            }
        }
        .labelsHidden()
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.vertical, 10)
    }

    /// The most common ones, and the one chosen from the list below.
    private var genres: [String] {
        let top = Array(library.genres.prefix(40))
        guard let chosen = filter.genre, !top.contains(chosen) else { return top }
        return top + [chosen]
    }
}

/// The parts of a bar of hits, from the top of the chart down.
private enum ChartPart: String, CaseIterable {
    case one = "#1", topTen = "2–10", topForty = "11–40", lower = "Below 40"

    var color: Color {
        switch self {
        case .one: VizColor.tier(.hiRes)
        case .topTen: VizColor.tier(.cd)
        case .topForty: VizColor.tier(.lossyHigh)
        case .lower: VizColor.tier(.lossy)
        }
    }

    func count(_ t: ChartStats.Tally) -> Int {
        switch self { case .one: t.ones; case .topTen: t.topTen; case .topForty: t.topForty; case .lower: t.lower }
    }
}

private struct ChartLegend: View {
    var body: some View {
        HStack(spacing: 12) {
            ForEach(ChartPart.allCases, id: \.self) { p in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(p.color).frame(width: 10, height: 10)
                    Text(p.rawValue)
                }
            }
        }
        .font(.caption2).foregroundStyle(.secondary)
    }
}

private func hitCount(_ n: Int) -> String { n == 1 ? "1 song" : "\(n.formatted()) songs" }

private func describe(_ t: ChartStats.Tally) -> String {
    ([hitCount(t.songs)] + ChartPart.allCases.compactMap { p in p.count(t) > 0 ? "\(p.count(t).formatted()) \(p == .one ? "at #1" : p == .lower ? "below 40" : "at \(p.rawValue)")" : nil })
        .joined(separator: " · ")
}

// MARK: Years

/// Songs by the year they charted, by how high they got. Clicking a column shows that year or decade.
struct ChartYearsCard: View {
    let stats: ChartStats
    let choose: (ClosedRange<Int>?) -> Void
    @State private var byDecade = false
    @State private var hovered: String?

    private struct Column: Identifiable { var id: String; var years: ClosedRange<Int>; var tally: ChartStats.Tally }

    var body: some View {
        let columns = columns
        InsightCard(title: "Hits Through the Years", subtitle: subtitle) {
            Picker("Columns", selection: $byDecade) { Text("Years").tag(false); Text("Decades").tag(true) }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
        } content: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    if let c = columns.first(where: { $0.id == hovered }) {
                        Text("\(c.id) · \(describe(c.tally))").foregroundStyle(.primary)
                    } else {
                        Text("Hover for details, click a column to look only at it").foregroundStyle(.secondary)
                    }
                    Spacer()
                    if stats.filter.years != nil { Button("All Years") { choose(nil) }.buttonStyle(.link) }
                    ChartLegend()
                }
                .font(.caption).monospacedDigit()
                chart(columns).frame(height: 210)
            }
        }
    }

    private var columns: [Column] {
        if byDecade {
            return stats.decades.compactMap { g in Int(g.id).map { Column(id: g.name, years: $0...($0 + 9), tally: g.tally) } }
        }
        return stats.years.map { Column(id: String($0.year), years: $0.year...$0.year, tally: $0.tally) }
    }

    private var subtitle: String {
        var parts: [String] = []
        if let first = stats.years.first?.year, let last = stats.years.last?.year { parts.append(first == last ? String(first) : "\(first)–\(last)") }
        let most = stats.years.map(\.tally.songs).max() ?? 0
        if stats.years.count > 1, let peak = stats.years.first(where: { $0.tally.songs == most }) { parts.append("most from \(peak.year): \(hitCount(most))") }
        if stats.undated > 0 { parts.append("\(hitCount(stats.undated)) without a year") }
        return parts.joined(separator: " · ")
    }

    private func chart(_ columns: [Column]) -> some View {
        Chart {
            ForEach(columns) { c in
                ForEach(ChartPart.allCases, id: \.self) { p in
                    BarMark(x: .value("Year", c.id), y: .value("Songs", p.count(c.tally)), width: columns.count > 6 ? .ratio(0.82) : .fixed(48))
                        .foregroundStyle(p.color.opacity(hovered == nil || hovered == c.id ? 1 : 0.35))
                }
            }
        }
        .chartXAxis { AxisMarks(values: labels(columns.map(\.id))) { _ in AxisValueLabel() } }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                AxisValueLabel()
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        if case .active(let p) = phase { hovered = column(p, proxy, geo) } else { hovered = nil }
                    }
                    .onTapGesture { p in
                        if let id = column(p, proxy, geo), let c = columns.first(where: { $0.id == id }), c.tally.songs > 0 { choose(c.years); hovered = nil }
                    }
            }
        }
    }

    /// The first of many narrow columns has no room for its year.
    private func labels(_ ids: [String]) -> [String] {
        let some = sparseLabels(ids, maxCount: 14)
        return ids.count > 20 ? Array(some.dropFirst()) : some
    }

    private func column(_ p: CGPoint, _ proxy: ChartProxy, _ geo: GeometryProxy) -> String? {
        proxy.plotFrame.flatMap { proxy.value(atX: p.x - geo[$0].origin.x, as: String.self) }
    }
}

// MARK: Rankings

/// Artists, albums, decades, genres or charts by their hits, with a bar split by how high they got.
struct ChartGroupsCard: View {
    enum Order: String, CaseIterable { case songs = "Hits", topTen = "Top 10s", ones = "#1s" }

    let title: String
    let subtitle: String
    /// Whether there's more than one way to sort them: not when they're all number ones.
    var sorts = true
    let groups: [ChartStats.Group]
    /// Whether they're ranked (decades stay in order).
    var ranks = true
    let help: String
    let open: (ChartStats.Group) -> Void
    @State private var order = Order.songs
    @State private var expanded = false
    @State private var hovered: String?

    private func value(_ t: ChartStats.Tally) -> Int {
        switch order { case .songs: t.songs; case .topTen: t.allTopTen; case .ones: t.ones }
    }

    /// The parts of the bar that count in this order.
    private var parts: [ChartPart] {
        switch order { case .songs: ChartPart.allCases; case .topTen: [.one, .topTen]; case .ones: [.one] }
    }

    var body: some View {
        // The groups come by songs, and stay so among equals.
        let sorted = ranks ? groups.enumerated().filter { value($0.element.tally) > 0 }
            .sorted { a, b in let x = value(a.element.tally), y = value(b.element.tally); return x == y ? a.offset < b.offset : x > y }.map(\.element) : groups
        let most = max(sorted.map { value($0.tally) }.max() ?? 1, 1)
        InsightCard(title: title, subtitle: subtitle) {
            if sorts {
                Picker("Order", selection: $order) { ForEach(Order.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
        } content: {
            VStack(alignment: .leading, spacing: 2) {
                if sorted.isEmpty { Text("None of them.").font(.callout).foregroundStyle(.secondary) }
                ForEach(sorted.prefix(expanded ? 50 : 10)) { g in row(g, most: most) }
                if sorted.count > 10 {
                    Button(expanded ? "Show less" : "Show \(sorted.count > 50 ? "50 of \(sorted.count.formatted())" : "all \(sorted.count)")") {
                        withAnimation(.snappy) { expanded.toggle() }
                    }
                    .buttonStyle(.link).font(.caption).padding(.top, 4).padding(.leading, 6)
                }
            }
        }
    }

    private func row(_ g: ChartStats.Group, most: Int) -> some View {
        Button { open(g) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(g.name.isEmpty ? "Unknown Album" : g.name).lineLimit(1)
                    if let detail = g.detail, !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                .frame(width: 160, alignment: .leading)
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        ForEach(parts, id: \.self) { p in
                            Rectangle().fill(p.color).frame(width: geo.size.width * Double(p.count(g.tally)) / Double(most))
                        }
                    }
                    .clipShape(Capsule())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Capsule().fill(AppColor.track))
                }
                .frame(height: 8)
                Text(value(g.tally).formatted()).monospacedDigit().foregroundStyle(.secondary).frame(width: 46, alignment: .trailing)
            }
            .font(.callout)
            .padding(.vertical, 3).padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 5).fill(hovered == g.id ? AppColor.fill : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 ? g.id : (hovered == g.id ? nil : hovered) }
        .help("\(describe(g.tally)). \(help)")
    }
}

// MARK: Places

/// How many songs reached each stretch of the chart.
struct ChartBandsCard: View {
    let stats: ChartStats

    var body: some View {
        let most = max(stats.bands.map(\.count).max() ?? 1, 1)
        InsightCard(title: "How High They Got", subtitle: "Each song at its best place") {
            VStack(spacing: 7) {
                ForEach(stats.bands) { b in
                    HStack(spacing: 10) {
                        Text(b.name).monospacedDigit().frame(width: 60, alignment: .leading)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(AppColor.track)
                                Capsule().fill(AppColor.series).frame(width: b.count == 0 ? 0 : max(4, geo.size.width * Double(b.count) / Double(most)))
                            }
                        }
                        .frame(height: 8)
                        Text(b.count.formatted()).monospacedDigit().foregroundStyle(.secondary).frame(width: 46, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .font(.callout)
        }
    }
}

/// The US chart against the UK's, for the songs filtered to.
struct ChartRivalryCard: View {
    @Environment(AppModel.self) private var model
    let rivalry: ChartStats.Rivalry

    var body: some View {
        InsightCard(title: "US vs UK", subtitle: rivalry.both > 0 ? "\(hitCount(rivalry.both)) charted in both" : "None charted in both") {
            VStack(alignment: .leading, spacing: 12) {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                    line("Higher in the US", rivalry.higherUS)
                    line("Higher in the UK", rivalry.higherUK)
                    line("The same in both", rivalry.same, detail: rivalry.bothOnes > 0 ? "\(rivalry.bothOnes.formatted()) at #1" : nil)
                    line("Only in the US", rivalry.usOnly)
                    line("Only in the UK", rivalry.ukOnly)
                }
                .font(.callout)
                if !rivalry.usFavorites.isEmpty { favorites("The US liked these much more", rivalry.usFavorites) }
                if !rivalry.ukFavorites.isEmpty { favorites("The UK liked these much more", rivalry.ukFavorites) }
            }
        }
    }

    private func line(_ name: String, _ n: Int, detail: String? = nil) -> some View {
        GridRow {
            Text(name)
            Text(n.formatted()).monospacedDigit().fontWeight(.semibold).gridColumnAlignment(.trailing)
            Text(detail ?? "").foregroundStyle(.secondary)
        }
    }

    private func favorites(_ title: String, _ hits: [ChartStats.Hit]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            ForEach(hits) { h in
                Button { if let id = h.song.copies.first?.id { model.showItem(id: id) } } label: {
                    HStack {
                        Text(h.song.title).lineLimit(1)
                        Text(h.song.artist).foregroundStyle(.secondary).lineLimit(1)
                        Spacer(minLength: 8)
                        Text("US #\(h.us ?? 0) · UK #\(h.uk ?? 0)").monospacedDigit().foregroundStyle(AppColor.accent).fixedSize()
                    }
                    .font(.callout).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open the album")
            }
        }
    }
}

// MARK: The songs

/// Every song that passed the filters: to search, sort and open.
struct ChartSongsCard: View {
    @Environment(AppModel.self) private var model
    let stats: ChartStats
    @State private var text = ""
    @State private var order = ChartStats.Order.place
    @State private var shown = 25
    @State private var hovered: String?

    var body: some View {
        let list = stats.list(text, order: order)
        InsightCard(title: "The Songs", subtitle: "\(hitCount(list.count))\(text.isEmpty ? "" : " of \(stats.hits.count.formatted())")") {
            HStack(spacing: 8) {
                TextField("Find", text: $text, prompt: Text("Song, artist or album")).textFieldStyle(.roundedBorder).labelsHidden().frame(width: 200)
                Picker("Order", selection: $order) { ForEach(ChartStats.Order.allCases) { Text($0.rawValue).tag($0) } }
                    .labelsHidden().fixedSize()
            }
        } content: {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Text("Best").frame(width: 48)
                    Text("Song").frame(maxWidth: .infinity, alignment: .leading)
                    Text("US").frame(width: 40)
                    Text("UK").frame(width: 40)
                    Text("Year").frame(width: 44)
                    Text("On").frame(width: 220, alignment: .leading)
                }
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 6).padding(.bottom, 4)
                ForEach(list.prefix(shown)) { row($0) }
                if list.count > shown {
                    Button("Show \(min(100, list.count - shown)) more") { shown += 100 }.buttonStyle(.link).font(.caption).padding(.top, 6).padding(.leading, 6)
                }
                if list.isEmpty { Text("No song by that name.").font(.callout).foregroundStyle(.secondary) }
            }
        }
        .onChange(of: stats.filter) { shown = 25 }
        .onChange(of: text) { shown = 25 }
        .onChange(of: order) { shown = 25 }
    }

    private func row(_ h: ChartStats.Hit) -> some View {
        let copy = h.song.copies.first { stats.filter.medium == nil || $0.medium == stats.filter.medium } ?? h.song.copies[0]
        return Button { model.showItem(id: copy.id) } label: {
            HStack(spacing: 12) {
                Text("#\(h.best.peak)").font(AppFont.display(17, weight: .heavy)).foregroundStyle(h.best.peak == 1 ? AppColor.accent : AppColor.text).frame(width: 48)
                VStack(alignment: .leading, spacing: 1) {
                    Text(h.song.title).lineLimit(1)
                    Text(h.song.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(h.us.map(String.init) ?? "–").frame(width: 40)
                Text(h.uk.map(String.init) ?? "–").frame(width: 40)
                Text(h.best.year.map(String.init) ?? "–").frame(width: 44)
                HStack(spacing: 6) {
                    if let s = copy.sticker { StickerPill(sticker: s, size: 9) }
                    Text(copy.album).lineLimit(1)
                    if h.song.copies.count > 1 { Text("+\(h.song.copies.count - 1)").foregroundStyle(.secondary).fixedSize() }
                }
                .font(.caption)
                .frame(width: 220, alignment: .leading)
            }
            .font(.callout).monospacedDigit()
            .padding(.vertical, 4).padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 5).fill(hovered == h.id ? AppColor.fill : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 ? h.id : (hovered == h.id ? nil : hovered) }
        .help(ChartPosition.text(h.song.positions))
        .contextMenu {
            ForEach(h.song.copies.prefix(20)) { c in
                Button("Open “\(c.album)”\(c.sticker.map { " (\($0.text))" } ?? "")") { model.showItem(id: c.id) }
            }
        }
    }
}
