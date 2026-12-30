import AppKit
import MusicLibraryCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        TitleBarDrag.install()
    }

    /// Takes files opened with the app (a Music Collector database), once there's a window; ones that came first wait.
    var open: (@MainActor @Sendable ([URL]) -> Void)? {
        didSet {
            guard let open, !waiting.isEmpty else { return }
            let urls = waiting
            waiting = []
            // After the window is up, so the sheet has something to attach to.
            DispatchQueue.main.async { open(urls) }
        }
    }
    private var waiting: [URL] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        let files = urls.filter(\.isFileURL)
        guard !files.isEmpty else { return }
        if let open { open(files) } else { waiting += files }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct MusicLibraryApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel

    init() {
        // Before anything reads a setting: a build signed for iCloud has its own bundle ID, and starts with the
        // settings of the local.musiclibrary build it replaces.
        DefaultsImport.runIfAsked()
        // The store build (sandboxed) takes the settings the download left in the library folder (SettingsHandoff).
        AppModel.importHandedOverSettings()
        AppModel.useNeutralSystemAccent()
        _model = State(initialValue: AppModel())
        CloudContainer.logAvailability()
    }

    var body: some Scene {
        WindowGroup("Music Library") {
            ContentView()
                .environment(model)
                .onAppear { delegate.open = { model.importURLs($0) } }
                // Room for the Radio DJ's pane beside the pages while it's on the air.
                .frame(minWidth: model.radioDJ.session == nil ? 900 : 900 + RadioDJPanel.width, minHeight: 560)
        }
        // Files opened with the app go to the window that's there (`AppDelegate`), not to a new one each.
        .handlesExternalEvents(matching: [])
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add to Physical Collection…") { model.addToCollection() }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(model.collectionSheet != nil || model.smartPlaylistDraft != nil)
                Button("Import…") { model.chooseFilesToImport() }
                    .keyboardShortcut("o", modifiers: .command)
                if model.isSampleLibrary {
                    Button("Use My Own Library") { model.leaveSampleLibrary() }
                } else if model.hasSampleLibrary {
                    Button("Explore a Sample Library") { model.exploreSampleLibrary() }.disabled(model.isPreparingSample)
                }
                if model.cloud.isAvailable {
                    Divider()
                    Button("Restore from iCloud…") { model.restoreFromICloud() }
                        .disabled(model.isShowingSheet)
                }
            }
            CommandMenu("Physical Collection") {
                // Also in the File menu, which has its shortcut (one key equivalent per command).
                // Not over a sheet that's showing, which would be replaced (and what's entered in it lost).
                Group {
                    Button("Add to Physical Collection…") { model.addToCollection() }
                    Button("Add Albums You Own…") { model.addLibraryAlbums() }
                    Button("Import from Music Collector…") { model.importCollection() }
                    Divider()
                    Button("Find by Label…") { model.findByLabel() }
                        .keyboardShortcut("l", modifiers: .command)
                    Divider()
                    Button("Find Missing Covers") { model.missingCovers.start() }
                        .disabled(model.missingCovers.isRunning || model.isSampleLibrary || model.missingCovers.missing(model).isEmpty)
                    Button("Sync to Discogs…") { model.syncToDiscogs() }
                }
                .disabled(model.collectionSheet != nil || model.smartPlaylistDraft != nil)
            }
            CommandGroup(after: .toolbar) {
                Button(model.showsQueue ? "Hide Queue" : "Show Queue") { model.showsQueue.toggle() }
                    .keyboardShortcut("u", modifiers: [.command, .option])
                Picker("Appearance", selection: Binding(get: { model.appearance }, set: { model.appearance = $0 })) {
                    ForEach(AppearanceMode.allCases) { Text($0.name).tag($0) }
                }
            }
        }
        Settings {
            SettingsView().environment(model)
        }
    }
}
