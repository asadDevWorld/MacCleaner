import Foundation

/// Something that can be cleaned without losing your work. Everything here is rebuilt automatically when needed.
struct CleanupItem: Identifiable {
    enum Action {
        /// Deletes what's inside these folders (the folders themselves stay).
        case folderContents([URL])
        /// Runs a command.
        case command(String, [String])
        /// Empties the Trash through Finder.
        case emptyTrash
    }

    let id: String
    let title: String
    let detail: String
    let icon: String
    let action: Action
    /// Included in one-tap "Quick Clean". Users can switch this per item.
    var quickClean: Bool
    /// False for things that are permanent (the Trash): they're never part of Quick Clean.
    var allowsQuickClean = true
    /// A folder the user added in Settings. Always asks before a manual clean.
    var isCustom = false
    /// When set, the item is skipped by Quick Clean and asks before cleaning.
    var warning: String?

    var size: Int64?
    var note: String?
    var isWorking = false

    /// Will Quick Clean actually clean this right now?
    var inQuickClean: Bool { quickClean && allowsQuickClean && warning == nil }
}

enum CleanupCatalog {
    private static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    private static func h(_ path: String) -> URL {
        home.appendingPathComponent(path)
    }

    static func items(ssdConnected: Bool) -> [CleanupItem] {
        var list: [CleanupItem] = [
            CleanupItem(
                id: "app-caches",
                title: "App caches",
                detail: "~/Library/Caches. Apps rebuild these on their own. No documents or settings live here, though some apps may download offline content again.",
                icon: "shippingbox",
                action: .folderContents([h("Library/Caches")]),
                quickClean: true
            ),
            CleanupItem(
                id: "logs",
                title: "Logs",
                detail: "~/Library/Logs and Xcode device logs. Only diagnostic text files.",
                icon: "doc.text",
                action: .folderContents([h("Library/Logs"), h("Library/Developer/Xcode/DeviceLogs")]),
                quickClean: true
            ),
            CleanupItem(
                id: "xcode-caches",
                title: "Xcode documentation cache",
                detail: "Xcode downloads this again when you open the docs.",
                icon: "hammer",
                action: .folderContents([h("Library/Developer/Xcode/DocumentationCache")]),
                quickClean: true
            ),
            CleanupItem(
                id: "derived-data",
                title: "Xcode DerivedData",
                detail: "Build products. Xcode rebuilds them on the next build, which takes longer the first time.",
                icon: "hammer.circle",
                action: .folderContents([h("Library/Developer/Xcode/DerivedData")]),
                quickClean: false
            ),
            CleanupItem(
                id: "sim-caches",
                title: "Simulator caches",
                detail: "~/Library/Developer/CoreSimulator/Caches. Rebuilt automatically.",
                icon: "iphone",
                action: .folderContents([h("Library/Developer/CoreSimulator/Caches")]),
                quickClean: true
            ),
            CleanupItem(
                id: "sim-unavailable",
                title: "Unavailable simulators",
                detail: "Simulators whose iOS version is no longer installed. They can't run anyway.",
                icon: "iphone.slash",
                action: .command("/usr/bin/xcrun", ["simctl", "delete", "unavailable"]),
                quickClean: true
            ),
            CleanupItem(
                id: "gradle-caches",
                title: "Gradle caches",
                detail: "~/.gradle/caches. Gradle downloads dependencies again on the next Android build.",
                icon: "shippingbox.and.arrow.backward",
                action: .folderContents([h(".gradle/caches")]),
                quickClean: false
            ),
            CleanupItem(
                id: "npm",
                title: "npm cache",
                detail: "~/.npm/_cacache. npm downloads packages again when needed.",
                icon: "shippingbox.circle",
                action: .folderContents([h(".npm/_cacache")]),
                quickClean: true
            ),
            CleanupItem(
                id: "trash",
                title: "Empty Trash",
                detail: "Files in the Trash still take space until it is emptied.",
                icon: "trash",
                action: .emptyTrash,
                quickClean: false,
                allowsQuickClean: false,
                warning: "Permanent. Check the Trash first."
            ),
        ]

        for folder in Preferences.customCleanupFolders {
            var warning: String?
            if folder.onlyWhenSSDConnected && !ssdConnected {
                warning = "SSD not connected. This folder may be in use right now, so it's left alone."
            }
            list.append(CleanupItem(
                id: "custom:" + folder.path,
                title: folder.url.lastPathComponent,
                detail: folder.url.tildePath + (folder.onlyWhenSSDConnected ? " · only cleaned while the SSD is connected" : ""),
                icon: "folder.badge.gearshape",
                action: .folderContents([folder.url]),
                quickClean: folder.quickClean,
                isCustom: true,
                warning: warning
            ))
        }

        // Apply the user's Quick Clean choices for built-in items.
        let overrides = Preferences.quickCleanOverrides
        for index in list.indices where !list[index].isCustom {
            if let choice = overrides[list[index].id] {
                list[index].quickClean = choice
            }
        }
        return list
    }

    /// Returns why a folder can't be used as a custom cleanup folder, or nil if it's fine.
    static func problem(withCustomFolder url: URL) -> String? {
        if FileMover.isUserContent(url) {
            return "\(url.tildePath) holds your own files, so MacCleaner won't empty it."
        }
        if FileMover.isProtected(url) {
            return "\(url.tildePath) is a protected folder."
        }
        var isDir: ObjCBool = false
        if !FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) || !isDir.boolValue {
            return "\(url.tildePath) is not a folder."
        }
        return nil
    }

    /// Measures an item. Returns (size, note).
    static func measure(_ item: CleanupItem) -> (Int64?, String?) {
        switch item.action {
        case .folderContents(let urls):
            var total: Int64 = 0
            var linked: [String] = []
            for url in urls {
                // A link (or a path through a linked parent, like ~/.gradle/caches) points at the SSD. Leave it.
                if url.isSymlink || !DiskInfo.isOnInternalDisk(url) {
                    linked.append(url.lastPathComponent)
                    continue
                }
                total += SizeCalculator.allocatedSize(of: url)
            }
            let note = linked.isEmpty ? nil : "Already on SSD (\(linked.joined(separator: ", ")))"
            return (total, note)
        case .command:
            return (nil, nil)
        case .emptyTrash:
            let size = SizeCalculator.allocatedSize(of: home.appendingPathComponent(".Trash"))
            return (size > 0 ? size : nil, size > 0 ? nil : "Size hidden by macOS privacy")
        }
    }

    /// Cleans an item. Skips files that are locked or in use. Returns an error message, or nil.
    static func clean(_ item: CleanupItem) -> String? {
        let fm = FileManager.default
        switch item.action {
        case .folderContents(let urls):
            var failures = 0
            for url in urls where !url.isSymlink && DiskInfo.isOnInternalDisk(url) {
                // Re-check at clean time: settings can be edited by hand with `defaults write`.
                if item.isCustom, let problem = problem(withCustomFolder: url) {
                    return problem
                }
                guard let children = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else { continue }
                for child in children {
                    do {
                        try fm.removeItem(at: child)
                    } catch {
                        failures += 1
                    }
                }
            }
            return failures > 0 ? "\(failures) item(s) were in use or protected and were skipped." : nil
        case .command(let exe, let args):
            let result = Shell.run(exe, args)
            return result.ok ? nil : result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        case .emptyTrash:
            let result = Shell.run("/usr/bin/osascript", ["-e", "tell application \"Finder\" to empty trash"])
            return result.ok ? nil : result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}
