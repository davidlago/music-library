import MusicLibraryCore
import SwiftUI

// Spin This: scrobbling a CD or record played on your own turntable or CD player (`SpinController`). Each app supplies
// the art (its case, sleeve or cover) and presents these: the start sheet, the Now Spinning view and the player bar's
// controls.

/// "3:05"; "—" for an unknown length.
func spinTime(_ seconds: Double?) -> String {
    guard let seconds, seconds.isFinite, seconds >= 0 else { return "—" }
    let s = Int(seconds.rounded())
    return String(format: "%d:%02d", s / 60, s % 60)
}

/// "41 min", "1 hr 2 min".
func spinLength(_ seconds: Double) -> String {
    let minutes = max(1, Int((seconds / 60).rounded()))
    return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) hr \(minutes % 60) min"
}

extension SpinAlbum {
    /// What to put on next: "Flip to Side B", "Put On Disc 2", "Put On Record 2".
    public func putOnTitle(side: Int) -> String {
        guard sides.indices.contains(side) else { return "Play" }
        let name = sides[side]
        if name.hasPrefix("Side ") { return "Flip to \(name)" }
        return name.isEmpty ? "Play" : "Put On \(name)"
    }

    /// "Spinning Vinyl #12", "Spinning a CD".
    public var spinningKicker: String {
        "Spinning " + (label ?? (isVinyl ? "a Record" : "a CD"))
    }
}

/// "Spin This" on a CD's or record's page, styled like Open in Apple Music beside it; "Now Spinning" while it plays.
public struct SpinThisLink: View {
    let isVinyl: Bool
    let spinning: Bool
    let action: () -> Void

    public init(isVinyl: Bool, spinning: Bool, action: @escaping () -> Void) {
        self.isVinyl = isVinyl
        self.spinning = spinning
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isVinyl ? "record.circle" : "opticaldisc")
                Text(spinning ? "Now Spinning" : "Spin This")
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(AppColor.accent)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        #if os(macOS)
        .help(spinning ? "Show what's playing on your \(isVinyl ? "turntable" : "CD player")"
              : "Scrobble this \(isVinyl ? "record" : "CD") to Last.fm as you play it, or after you've listened")
        #endif
    }
}

/// One line of what a spin is doing, for the player bars.
public struct SpinLine: Equatable {
    public enum State: Equatable { case playing, paused, waiting, finished }
    public var state: State
    public var title: String
    public var subtitle: String
    /// 0…1 through the track, when its length is known.
    public var progress: Double?
    /// Seconds into the track playing or paused, and its length when known.
    public var position: Double?
    public var duration: Double?
    /// While waiting: what to put on ("Flip to Side B").
    public var putOn: String?

    public init(spin: Spin, now: Date) {
        let s = spin.advanced(to: now)
        let album = s.album
        switch s.phase {
        case .playing, .paused:
            let c = s.current(at: now)!
            let t = album.tracks[c.index]
            state = if case .playing = s.phase { .playing } else { .paused }
            title = t.title
            let side = album.sides[t.side]
            subtitle = [album.album, side.isEmpty ? nil : side].compactMap { $0 }.joined(separator: " · ")
            progress = t.duration.map { min(1, c.position / $0) }
            position = c.position
            duration = t.duration
        case .waiting(let i, _):
            state = .waiting
            let ended = i > 0 ? album.sides[album.tracks[i - 1].side] : ""
            title = ended.isEmpty ? "That one's over" : "\(ended) is over"
            putOn = album.putOnTitle(side: album.tracks[i].side)
            subtitle = album.album
            progress = nil
        case .finished:
            state = .finished
            let n = s.counted(at: now).count
            title = n == 0 ? "Finished" : "Finished · \(n == 1 ? "1 track" : "\(n) tracks") scrobbled"
            subtitle = album.album
            progress = nil
        }
    }
}

/// How far into the track the spin is: elapsed, a bar, and what's left (just the elapsed time for an unknown length).
public struct SpinProgressBar: View {
    let line: SpinLine

    public init(line: SpinLine) { self.line = line }

    public var body: some View {
        HStack(spacing: 8) {
            if let position = line.position {
                Text(spinTime(position)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(AppColor.fill)
                        Capsule().fill(AppColor.accent).frame(width: geo.size.width * (line.progress ?? 0))
                    }
                }
                .frame(height: 4)
                Text(line.duration.map { "-" + spinTime(max(0, $0 - position)) } ?? "—")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// The player bar's buttons for a spin: Previous, Pause or Resume, Next; the flip while it waits; Close once finished.
public struct SpinTransport: View {
    let controller: SpinController
    let line: SpinLine
    var large: Bool
    /// Without Previous, for a narrow bar (the iPhone's mini player).
    var compact: Bool

    public init(controller: SpinController, line: SpinLine, large: Bool = false, compact: Bool = false) {
        self.controller = controller
        self.line = line
        self.large = large
        self.compact = compact
    }

    public var body: some View {
        HStack(spacing: large ? 22 : 12) {
            switch line.state {
            case .playing, .paused:
                if !compact {
                    Button { controller.previous() } label: { Image(systemName: "backward.fill") }
                        .accessibilityLabel("Previous")
                        .help("Back to the start of the track (the record is behind)")
                }
                Button { controller.togglePause() } label: {
                    Image(systemName: line.state == .playing ? "pause.fill" : "play.fill").frame(width: 20)
                }
                .accessibilityLabel(line.state == .playing ? "Pause" : "Resume")
                .help(line.state == .playing ? "Pause (the needle is up)" : "Resume")
                Button { controller.next() } label: { Image(systemName: "forward.fill") }
                    .accessibilityLabel("Next")
                    .help("The record moved on to the next track")
            case .waiting:
                Button { controller.resume() } label: { Label(line.putOn ?? "Play", systemImage: "arrow.triangle.2.circlepath") }
                    .buttonStyle(.prominent).controlSize(.small)
            case .finished:
                Button { controller.close() } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("Close")
                    .help("Close")
            }
        }
        .buttonStyle(.plain)
        .font(large ? .title2 : .body)
    }
}

/// While a spin goes on: what's playing, the transport, the flip, and the copy's tracks (tap one: the record is there).
public struct SpinNowView<Art: View>: View {
    let controller: SpinController
    let art: (CGFloat) -> Art
    /// The spin was closed (dismiss the sheet or popover).
    var onClose: () -> Void

    public init(controller: SpinController, onClose: @escaping () -> Void, @ViewBuilder art: @escaping (CGFloat) -> Art) {
        self.controller = controller
        self.onClose = onClose
        self.art = art
    }

    #if os(macOS)
    static var artSize: CGFloat { 150 }
    #else
    static var artSize: CGFloat { 220 }
    #endif

    public var body: some View {
        if let spin = controller.spin {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                content(spin.advanced(to: context.date), now: context.date)
            }
        } else {
            EmptyState("Nothing Spinning", systemImage: "record.circle",
                       description: Text("Use Spin This on a CD or record you're playing."))
        }
    }

    private func content(_ spin: Spin, now: Date) -> some View {
        let album = spin.album
        let line = SpinLine(spin: spin, now: now)
        let current = spin.current(at: now)
        let counted = spin.counted(at: now)
        return ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 8) {
                    art(Self.artSize).padding(.bottom, 6)
                    Kicker(album.spinningKicker)
                    Text(album.album).font(AppFont.serif(22, weight: .semibold)).multilineTextAlignment(.center)
                    Text(album.artist).font(.callout).foregroundStyle(AppColor.muted)
                }
                .frame(maxWidth: .infinity)

                status(spin, line: line, current: current)
                    .padding(16)
                    .frame(maxWidth: .infinity)
                    .card()

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(album.sides.indices, id: \.self) { side in
                        if !album.sides[side].isEmpty {
                            Text(album.sides[side].uppercased()).font(AppFont.label(11)).tracking(2).foregroundStyle(AppColor.muted)
                                .padding(.top, side == 0 ? 0 : 6)
                        }
                        VStack(spacing: 0) {
                            ForEach(album.tracks(onSide: side)) { track in
                                Button { controller.jump(to: track.index) } label: {
                                    SpinTrackRow(track: track, isVinyl: album.isVinyl, playing: current?.index == track.index ? line.state : nil,
                                                 counted: counted.contains(track.index))
                                }
                                .buttonStyle(.plain)
                                .help("The record is at this track: play it from its start now")
                            }
                        }
                        .card()
                    }
                }
                Text("Music Library can't hear your \(album.isVinyl ? "turntable" : "CD player"): it follows the track lengths. If it gets out of step, use Next or Previous, or tap the track that's playing. Tracks are scrobbled to Last.fm once they've played half their length or 4 minutes.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
    }

    @ViewBuilder
    private func status(_ spin: Spin, line: SpinLine, current: (index: Int, position: Double, startedAt: Date?)?) -> some View {
        let album = spin.album
        VStack(spacing: 12) {
            switch line.state {
            case .playing, .paused:
                let track = album.tracks[current!.index]
                VStack(spacing: 3) {
                    Text([album.sides[track.side].isEmpty ? nil : album.sides[track.side], album.isVinyl ? track.label : "Track \(track.number)"]
                        .compactMap { $0 }.joined(separator: " · ").uppercased())
                        .font(AppFont.label(10)).tracking(1.8).foregroundStyle(AppColor.accent)
                    Text(track.title).font(.headline).multilineTextAlignment(.center)
                    if track.artist != album.artist { Text(track.artist).font(.subheadline).foregroundStyle(.secondary) }
                }
                if let duration = track.duration {
                    VStack(spacing: 2) {
                        ProgressView(value: min(current!.position, duration), total: duration).tint(AppColor.accent)
                        HStack {
                            Text(spinTime(current!.position))
                            Spacer()
                            Text("-" + spinTime(max(0, duration - current!.position)))
                        }
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                } else {
                    Text("\(spinTime(current!.position)) · length unknown: press Next when it ends")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                HStack {
                    SpinTransport(controller: controller, line: line, large: true)
                }
                Button("Stop", systemImage: "stop.fill") { controller.stop() }
                    .buttonStyle(.outline).controlSize(.small)
                    .help("Lift the needle: tracks that count are scrobbled and the spin ends")
            case .waiting:
                Text(line.title).font(.headline).multilineTextAlignment(.center)
                Text("Put on the next one, then:")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button(line.putOn ?? "Play", systemImage: "arrow.triangle.2.circlepath") { controller.resume() }
                        .buttonStyle(.prominent)
                    Button("Done") { controller.stop() }
                        .buttonStyle(.outline)
                        .help("That's all for now: end the spin")
                }
            case .finished:
                Label(line.title, systemImage: "checkmark.circle.fill").font(.headline)
                Button("Close") { controller.close(); onClose() }
                    .buttonStyle(.prominent)
            }
        }
    }
}

/// A track in Spin This' lists: position, title (and artist when it's not the album's), length, and its state.
struct SpinTrackRow: View {
    let track: SpinTrack
    let isVinyl: Bool
    /// The track playing (or paused), else nil.
    var playing: SpinLine.State?
    var counted = false
    var checked: Bool?
    var isStart = false

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let checked {
                    Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(checked ? AppColor.accent : AppColor.faint)
                } else if playing == .playing {
                    EqualizerBars(color: AppColor.accent).frame(width: 14, height: 12)
                } else if playing == .paused {
                    Image(systemName: "pause.fill").foregroundStyle(AppColor.accent)
                } else if isStart {
                    Image(systemName: "play.fill").foregroundStyle(AppColor.accent)
                } else {
                    Text(isVinyl ? track.label : String(track.number)).foregroundStyle(.secondary)
                }
            }
            .font(.callout.monospacedDigit())
            .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(track.title).lineLimit(1)
                    .fontWeight(playing != nil || isStart ? .semibold : .regular)
            }
            Spacer(minLength: 6)
            if counted && checked == nil {
                Image(systemName: "checkmark").font(.caption.weight(.semibold)).foregroundStyle(AppColor.accent)
                    .accessibilityLabel("Scrobbled")
                    .help("Scrobbled to Last.fm")
            }
            Text(spinTime(track.duration)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .contentShape(Rectangle())
    }
}

/// Spin This: put the copy on now (followed live), or scrobble a listen that's over.
public struct SpinStartView<Art: View>: View {
    public enum Mode: Hashable { case now, earlier }

    let album: SpinAlbum
    let art: Art
    let onStart: (Int) -> Void
    let onScrobble: ([Int], Date) -> Void
    /// The Mac's Cancel beside the main button; the iPhone puts it in the toolbar.
    var onCancel: (() -> Void)?

    @State private var mode: Mode = .now
    @State private var start = 0
    @State private var selected: Set<Int>
    @State private var end = Date()

    public init(album: SpinAlbum, onStart: @escaping (Int) -> Void, onScrobble: @escaping ([Int], Date) -> Void,
                onCancel: (() -> Void)? = nil, @ViewBuilder art: () -> Art) {
        self.album = album
        self.onStart = onStart
        self.onScrobble = onScrobble
        self.onCancel = onCancel
        self.art = art()
        _selected = State(initialValue: Set(album.tracks.indices))
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        art
                        VStack(alignment: .leading, spacing: 4) {
                            Kicker(album.label ?? (album.isVinyl ? "Record" : "CD"))
                            Text(album.album).font(AppFont.serif(20, weight: .semibold)).lineLimit(3)
                            Text(album.artist).font(.callout).foregroundStyle(AppColor.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    Picker("When", selection: $mode) {
                        Text("Playing It Now").tag(Mode.now)
                        Text("Already Listened").tag(Mode.earlier)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Text(mode == .now
                         ? "Music Library follows along by the track lengths and scrobbles each track to Last.fm as it plays\(album.isVinyl ? ", waiting for you to flip at the end of each side" : ""). Tap a track to start somewhere else."
                         : "Pick what you heard and when it ended; each track is scrobbled at the time it played.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    tracks
                }
                .padding(20)
            }
            Divider()
            footer.padding(16)
        }
    }

    private var tracks: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(album.sides.indices, id: \.self) { side in
                let onSide = album.tracks(onSide: side)
                HStack {
                    if !album.sides[side].isEmpty {
                        Text(album.sides[side].uppercased()).font(AppFont.label(11)).tracking(2).foregroundStyle(AppColor.muted)
                    }
                    Spacer()
                    if mode == .earlier {
                        let all = onSide.allSatisfy { selected.contains($0.index) }
                        Button(all ? "None" : "All") {
                            if all { selected.subtract(onSide.map(\.index)) } else { selected.formUnion(onSide.map(\.index)) }
                        }
                        .buttonStyle(.plain).font(.callout).foregroundStyle(AppColor.accent)
                        .accessibilityLabel(all ? "Untick \(album.sides[side])" : "Tick \(album.sides[side])")
                    } else if album.sides.count > 1, let first = onSide.first, first.index != start {
                        Button("Start Here") { start = first.index }
                            .buttonStyle(.plain).font(.callout).foregroundStyle(AppColor.accent)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(onSide) { track in
                        Button {
                            if mode == .now {
                                start = track.index
                            } else if selected.contains(track.index) {
                                selected.remove(track.index)
                            } else {
                                selected.insert(track.index)
                            }
                        } label: {
                            SpinTrackRow(track: track, isVinyl: album.isVinyl,
                                         checked: mode == .earlier ? selected.contains(track.index) : nil,
                                         isStart: mode == .now && track.index == start)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .card()
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch mode {
        case .now:
            HStack {
                let first = album.tracks[start]
                Text(start == 0 ? "From the start" : "From \(album.isVinyl ? first.label : "track \(first.number)"), \(first.title)")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                if let onCancel { Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction) }
                Button("Start Spinning", systemImage: "play.fill") { onStart(start) }
                    .buttonStyle(.prominent)
                    .keyboardShortcut(.defaultAction)
            }
        case .earlier:
            let indices = selected.sorted()
            let length = album.length(of: indices)
            let now = Date()
            // Last.fm takes listens up to two weeks old: the first track has to start after that.
            let earliest = min(now, now.addingTimeInterval(-ScrobbleQueue.maxAge + length + 60))
            VStack(alignment: .leading, spacing: 10) {
                DatePicker("Finished", selection: $end, in: earliest...now, displayedComponents: [.date, .hourAndMinute])
                HStack {
                    Text(summary(indices, length: length)).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    Spacer()
                    if let onCancel { Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction) }
                    Button(indices.count == 1 ? "Scrobble 1 Track" : "Scrobble \(indices.count) Tracks") {
                        onScrobble(indices, min(end, Date()))
                    }
                    .buttonStyle(.prominent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(indices.isEmpty)
                }
            }
        }
    }

    /// "9 tracks · 41 min · 7:18 – 8:00 PM".
    private func summary(_ indices: [Int], length: Double) -> String {
        guard !indices.isEmpty else { return "No tracks ticked" }
        let end = min(end, Date())
        let start = end.addingTimeInterval(-length)
        let sameDay = Calendar.current.isDate(start, inSameDayAs: end) && Calendar.current.isDateInToday(end)
        let range = Date.IntervalFormatStyle(date: sameDay ? .omitted : .abbreviated, time: .shortened).format(start..<end)
        let estimated = indices.contains { album.tracks[$0].duration == nil } ? "about " : ""
        return [indices.count == 1 ? "1 track" : "\(indices.count) tracks", estimated + spinLength(length), range].joined(separator: " · ")
    }
}
