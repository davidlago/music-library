import MusicLibraryCore
import MusicLibraryUI
import SwiftUI

struct SettingsView: View {
    @Environment(PhoneModel.self) private var model
    @Environment(PhonePlayer.self) private var player
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppearanceMode.defaultsKey) private var appearance = AppearanceMode.system

    var body: some View {
        @Bindable var player = player
        NavigationStack {
            Form {
                Section {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(AppearanceMode.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                } header: {
                    ListHeader("Appearance")
                } footer: {
                    Text(appearance == .system ? "Follows your iPhone's light or dark setting." : "Always \(appearance.name.lowercased()), whatever your iPhone uses.")
                }
                .listRowBackground(AppColor.card)
                Section {
                    Toggle("Match the DAC's sample rate", isOn: $player.matchSampleRate)
                    if let output = player.output {
                        LabeledContent("Output", value: output.summary)
                    }
                } header: {
                    ListHeader("Playback")
                } footer: {
                    Text("Before each song, the output switches to the song's sample rate, so a USB DAC plays it at its own rate. Songs at the same rate play without gaps. For bit-perfect output, keep the iPhone's volume at maximum and use the DAC's or amplifier's volume. AirPlay speakers play at their own rate, so on AirPlay every song plays without gaps.")
                }
                .listRowBackground(AppColor.card)
                ShopSettingsSection(shop: model.shop)
                if model.radioDJ.isEnabled {
                    RadioDJSettingsSection(dj: model.radioDJ)
                }
                if model.cloud.isAvailable {
                    ICloudSettingsSection(cloud: model.cloud)
                }
                NavigationLink {
                    LastFMSettings()
                } label: {
                    LabeledContent("Last.fm") {
                        Text(lastFMSummary)
                    }
                }
                if model.isSample {
                    Section {
                        if !model.collection.items.isEmpty {
                            LabeledContent("Owned", value: collectionSummary)
                        }
                        Button("Hide Sample Library") { model.hideSample() }
                    } header: {
                        ListHeader("Music Library")
                    } footer: {
                        Text("The sample library's artists and albums are fictional. Your own music replaces it after your first sync, or as soon as it arrives from iCloud.")
                    }
                    .listRowBackground(AppColor.card)
                } else if let library = model.library {
                    Section {
                        LabeledContent("Songs on this iPhone", value: "\(library.presentIDs.count) of \(library.tracks.count)")
                        if !model.collection.items.isEmpty {
                            LabeledContent("Owned", value: collectionSummary)
                        }
                        LabeledContent("Folder", value: library.root.lastPathComponent)
                        Button("Reload Music Library") { model.reload() }
                    } header: { ListHeader("Music Library") }
                    .listRowBackground(AppColor.card)
                } else if PhoneModel.sampleRoot != nil {
                    Section {
                        Button("Explore a Sample Library") { model.showSample() }
                    } header: { ListHeader("Music Library") }
                    .listRowBackground(AppColor.card)
                }
            }
            .pageBackground()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    /// "312 CDs · 48 vinyl · 97 downloads · 9 to digitize".
    private var collectionSummary: String {
        let c = model.collection
        var parts: [String] = []
        let cds = c.count(.cds), vinyl = c.count(.vinyl), downloads = c.count(.downloads), toDigitize = c.count(.toDigitize)
        if cds > 0 { parts.append(cds == 1 ? "1 CD" : "\(cds.formatted()) CDs") }
        if vinyl > 0 { parts.append("\(vinyl.formatted()) vinyl") }
        if downloads > 0 { parts.append(downloads == 1 ? "1 download" : "\(downloads.formatted()) downloads") }
        if toDigitize > 0 { parts.append("\(toDigitize.formatted()) to digitize") }
        return parts.isEmpty ? "\(c.items.count.formatted()) items" : parts.joined(separator: " · ")
    }

    private var lastFMSummary: String {
        switch model.scrobbler.status {
        case .notConfigured, .disconnected: return "Off"
        case .authorizing: return "Connecting…"
        case .connected(let user): return model.scrobbler.scrobblingEnabled ? user : "Paused"
        case .needsReauthorization: return "Reconnect"
        }
    }
}

/// The Mac app's Last.fm settings, for the phone. The account is the phone's own (its keychain), so the API key
/// and secret are entered here too; Universal Clipboard makes pasting them from the Mac easy.
struct LastFMSettings: View {
    @Environment(PhoneModel.self) private var model

    var body: some View {
        @Bindable var scrobbler = model.scrobbler
        Form {
            Section {
                Text("Scrobbling sends the songs you play to your Last.fm profile. A song counts once you've listened to half of it or 4 minutes, whichever comes first (songs under 30 seconds don't count).")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .listRowBackground(AppColor.card)
            Section {
                TextField("API key", text: $scrobbler.apiKey)
                    .font(.system(.body, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Shared secret", text: $scrobbler.sharedSecret)
                Link("Create a free API account at last.fm (the callback URL can stay empty)",
                     destination: URL(string: "https://www.last.fm/api/account/create")!)
                    .font(.caption)
            } header: {
                ListHeader("API account")
            } footer: {
                Text("Last.fm needs an API key and shared secret for each app. You can reuse the ones from the Mac app. Both are stored in this iPhone's keychain.")
            }
            .listRowBackground(AppColor.card)
            Section {
                accountRow(scrobbler)
                if let error = scrobbler.lastError {
                    Label(error, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                }
            } header: { ListHeader("Account") }
            .listRowBackground(AppColor.card)
            Section {
                Toggle("Scrobble songs I play", isOn: $scrobbler.scrobblingEnabled)
                Toggle("Show what's playing now on my profile", isOn: $scrobbler.sendsNowPlaying)
                    .disabled(!scrobbler.scrobblingEnabled)
                LabeledContent("Waiting to send") {
                    HStack {
                        if scrobbler.isSending { ProgressView() }
                        Text(scrobbler.pendingCount == 0 ? "Nothing" : "\(scrobbler.pendingCount) scrobble\(scrobbler.pendingCount == 1 ? "" : "s")")
                    }
                }
                if scrobbler.pendingCount > 0 {
                    Button("Send Now") { scrobbler.flush() }.disabled(scrobbler.isSending)
                }
            } header: { ListHeader("Scrobbling") }
            .listRowBackground(AppColor.card)
            Section {
                Toggle("Love liked songs on Last.fm", isOn: $scrobbler.lovesLikedSongs)
                if scrobbler.pendingLoveCount > 0 {
                    LabeledContent("Waiting to send") {
                        HStack {
                            if scrobbler.isSendingLoves { ProgressView() }
                            Text("\(scrobbler.pendingLoveCount) change\(scrobbler.pendingLoveCount == 1 ? "" : "s")")
                        }
                    }
                }
            } header: {
                ListHeader("Loved tracks")
            } footer: {
                Text("Liking a song on this iPhone loves it on Last.fm, and unliking it unloves it. Songs you like on your Mac are sent by the Mac.")
            }
            .listRowBackground(AppColor.card)
            if !scrobbler.recent.isEmpty {
                Section {
                    ForEach(scrobbler.recent) { s in
                        VStack(alignment: .leading) {
                            Text(s.track).lineLimit(1)
                            HStack {
                                Text(s.artist).lineLimit(1)
                                Spacer()
                                Text(Date(timeIntervalSince1970: TimeInterval(s.timestamp)), style: .relative).monospacedDigit()
                            }
                            .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } header: { ListHeader("Recently scrobbled") }
                .listRowBackground(AppColor.card)
            }
        }
        .pageBackground()
        .navigationTitle("Last.fm")
    }

    @ViewBuilder
    private func accountRow(_ scrobbler: Scrobbler) -> some View {
        switch scrobbler.status {
        case .notConfigured:
            Text("Enter your API key and secret first").foregroundStyle(.secondary)
        case .disconnected:
            Button("Connect…") { scrobbler.connect() }
        case .authorizing:
            HStack {
                ProgressView()
                Text("Allow access in Safari, then come back…").foregroundStyle(.secondary)
            }
            Button("Open Page Again") { scrobbler.reopenAuthorizationPage() }
            Button("Cancel", role: .cancel) { scrobbler.cancelAuthorization() }
        case .connected(let user):
            Label("Connected as \(user)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            if let profile = URL(string: "https://www.last.fm/user/\(user.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? user)") {
                Link("Open Profile", destination: profile)
            }
            Button("Disconnect", role: .destructive) { scrobbler.disconnect() }
        case .needsReauthorization(let user):
            Label("\(user): connection expired", systemImage: "exclamationmark.circle.fill").foregroundStyle(.orange)
            Button("Reconnect…") { scrobbler.connect() }
            Button("Disconnect", role: .destructive) { scrobbler.disconnect() }
        }
    }
}

/// Use iCloud: the library, covers and artist photos from the Mac's iCloud backup, without the Mac nearby.
struct ICloudSettingsSection: View {
    @Bindable var cloud: PhoneCloud

    var body: some View {
        Section {
            Toggle("Use iCloud", isOn: $cloud.isEnabled)
            if cloud.isEnabled {
                LabeledContent("Updated from iCloud") {
                    if cloud.status == .checking {
                        ProgressView()
                    } else {
                        Text(cloud.lastUpdate.map { $0.formatted(.relative(presentation: .named)) } ?? "Not yet")
                    }
                }
                switch cloud.status {
                case .signedOut:
                    Label("Sign in to iCloud in the Settings app.", systemImage: "icloud.slash").foregroundStyle(.orange)
                case .driveOff:
                    Label("Turn on iCloud Drive for Dave's Music Library: in the Settings app, tap your name, then iCloud, then Drive.",
                          systemImage: "icloud.slash").foregroundStyle(.orange)
                case .notSigned:
                    Label("This build of the app wasn't made with iCloud, so it can't use your backup. The App Store and TestFlight versions can.",
                          systemImage: "icloud.slash").foregroundStyle(.orange)
                case .otherLibrary:
                    Label("iCloud holds a backup of another library than the one on this iPhone, so it isn't used.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                case .failed(let message):
                    Label(message, systemImage: "exclamationmark.icloud").foregroundStyle(.orange)
                case .idle, .checking:
                    EmptyView()
                }
                Button("Check Now") { cloud.check() }.disabled(cloud.status == .checking)
            }
        } header: {
            ListHeader("iCloud")
        } footer: {
            if let at = cloud.backupAt, cloud.isEnabled {
                Text("Latest backup\(cloud.macName.map { " from \($0)" } ?? ""): \(at.formatted(date: .abbreviated, time: .shortened)). Your library, covers and artist photos come from it, so they stay up to date without the Mac nearby.")
            } else {
                Text("Your library, covers and artist photos come from your Mac's iCloud backup (Settings ▸ iCloud on the Mac), so they stay up to date without the Mac nearby.")
            }
        }
        .listRowBackground(AppColor.card)
    }
}
