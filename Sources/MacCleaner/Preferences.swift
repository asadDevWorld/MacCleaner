import Foundation

/// A folder the user added on the Clean screen. Everything inside it is deleted when cleaned.
struct CustomFolder: Codable, Hashable, Identifiable {
    var id: String { path }
    /// Absolute path, or a path starting with ~/.
    var path: String
    /// Include in one-tap Quick Clean.
    var quickClean: Bool = false
    /// Only clean while the SSD is connected (for fallback caches your tools use when it's unplugged).
    var onlyWhenSSDConnected: Bool = false

    var url: URL {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
    }
}

/// All user settings, stored in UserDefaults so they can also be set with `defaults write`.
/// Static accessors are safe to call from background tasks.
enum Preferences {
    enum Key {
        static let ssdName = "ssdName"
        static let offloadFolderName = "offloadFolderName"
        static let screenshotAutoSwitch = "screenshotAutoSwitch"
        static let sweepScreenshotsOnConnect = "sweepScreenshotsOnConnect"
        static let internalScreenshotFolder = "internalScreenshotFolder"
        static let quickCleanOverrides = "quickCleanOverrides"
        static let customCleanupFolders = "customCleanupFolders"
        static let extraProtectedPaths = "extraProtectedPaths"
    }

    static let defaultOffloadFolderName = "MacOffload"

    private static var defaults: UserDefaults { .standard }

    /// Folder at the top of the SSD that mirrors your home folder.
    static var offloadFolderName: String {
        get {
            let raw = defaults.string(forKey: Key.offloadFolderName) ?? ""
            let cleaned = raw
                .replacingOccurrences(of: "/", with: "")
                .replacingOccurrences(of: ":", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty || cleaned.hasPrefix(".") ? defaultOffloadFolderName : cleaned
        }
        set { defaults.set(newValue, forKey: Key.offloadFolderName) }
    }

    /// Per-item Quick Clean choices that differ from the built-in default. Key = cleanup item id.
    static var quickCleanOverrides: [String: Bool] {
        get { defaults.dictionary(forKey: Key.quickCleanOverrides) as? [String: Bool] ?? [:] }
        set { defaults.set(newValue, forKey: Key.quickCleanOverrides) }
    }

    /// Stored as a JSON string so it can be written by hand with `defaults write`.
    static var customCleanupFolders: [CustomFolder] {
        get {
            guard let json = defaults.string(forKey: Key.customCleanupFolders),
                  let data = json.data(using: .utf8),
                  let folders = try? JSONDecoder().decode([CustomFolder].self, from: data) else {
                return []
            }
            return folders
        }
        set {
            let data = (try? JSONEncoder().encode(newValue)) ?? Data("[]".utf8)
            defaults.set(String(decoding: data, as: UTF8.self), forKey: Key.customCleanupFolders)
        }
    }

    /// Extra folders that may never be moved, linked or cleaned (absolute or ~/ paths).
    static var extraProtectedPaths: [String] {
        get { defaults.stringArray(forKey: Key.extraProtectedPaths) ?? [] }
        set { defaults.set(newValue, forKey: Key.extraProtectedPaths) }
    }
}
