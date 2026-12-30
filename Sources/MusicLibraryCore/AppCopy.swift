import Foundation

/// A second copy of the Mac app that shares nothing with the one you use (`COPY_NAME=… scripts/build-app.sh`): someone
/// else's collection, or a library to try things on. Its name is in the Info.plist, and with it the copy has its own
/// library folder (`~/Music/<name>`), its own files in Application Support and Caches and its own keychain item, besides
/// the settings its bundle ID gives it. Everything the app keeps outside the library folder goes through here.
public enum AppCopy {
    public static let infoKey = "MusicLibraryCopyName"

    /// Nil in the app itself.
    public static let name = validated(Bundle.main.object(forInfoDictionaryKey: infoKey) as? String)

    /// Letters, digits, spaces and hyphens only: it's a folder's name.
    static func validated(_ name: String?) -> String? {
        guard let name = name?.trimmingCharacters(in: .whitespaces), (1...40).contains(name.count),
              name.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) || $0 == " " || $0 == "-" }),
              !["musiclibrary", "music", "music library"].contains(name.lowercased()) else { return nil }
        return name
    }

    static func folderName(_ name: String?) -> String { name.map { "MusicLibrary - \($0)" } ?? "MusicLibrary" }
    static func keychainService(_ name: String?) -> String {
        name.map { "local.musiclibrary.copy." + $0.lowercased().replacingOccurrences(of: " ", with: "-") } ?? "local.musiclibrary"
    }
    static func libraryFolderName(_ name: String?) -> String { name ?? "MusicLibrary" }

    /// `~/Library/Application Support/MusicLibrary`.
    public static var supportFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent(folderName(name), isDirectory: true)
    }

    /// `~/Library/Caches/MusicLibrary`.
    public static var cachesFolder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(folderName(name), isDirectory: true)
    }
}
