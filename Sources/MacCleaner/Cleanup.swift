import AppKit
import Foundation

/// Which items inside a cleanup folder may be deleted.
struct ContentFilter {
    /// Only items where nothing inside changed for this many days (0 = no age limit).
    var minIdleDays: Double = 0
    /// Skip items that a running app has open (checked with lsof).
    var skipOpenFiles = false
    /// While the app with this bundle id is running, keep the newest item (it may be the one in use).
    var keepNewestWhileRunning: String?
    /// Item names that are never picked (tool folders that look old but are still read at runtime).
    var keepNames: Set<String> = []

    static let everything = ContentFilter()
}

/// Something that can be cleaned without losing your work. Everything here is rebuilt automatically when needed.
struct CleanupItem: Identifiable {
    enum Action {
        /// Deletes what's inside these folders (the folders themselves stay), limited by the filter.
        case folderContents([URL], ContentFilter = .everything)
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
                id: "chrome-clones",
                title: "Chrome leftover copies",
                detail: "Copies of Chrome (about 1.5 GB listed each) that Chrome makes when it starts and sometimes leaves behind after a crash or force-quit. The newest copy is kept while Chrome is open. Real space freed is often smaller than shown, because the copies share data with Chrome itself.",
                icon: "globe",
                action: .folderContents(
                    darwinUserFolder("X/com.google.Chrome.code_sign_clone"),
                    ContentFilter(skipOpenFiles: true, keepNewestWhileRunning: "com.google.Chrome")
                ),
                quickClean: true
            ),
            CleanupItem(
                id: "instruments-cache",
                title: "Xcode Instruments cache",
                detail: "Symbols Instruments saved while profiling. It rebuilds them the next time you profile.",
                icon: "waveform.path.ecg",
                action: .folderContents(darwinUserFolder("C/com.apple.dt.Instruments"), ContentFilter(skipOpenFiles: true)),
                quickClean: true
            ),
            CleanupItem(
                id: "old-temp",
                title: "Old temporary files",
                detail: "Leftovers in your temporary folders (Xcode exports, build tools, Claude Code scratch files). Only items nothing has touched for 3+ days and no app has open. macOS deletes these itself when you restart.",
                icon: "clock.arrow.circlepath",
                action: .folderContents(
                    darwinUserFolder("T") + claudeTempFolder(),
                    // Claude Code reads bundled-skills at runtime even when it hasn't changed for days.
                    ContentFilter(minIdleDays: 3, skipOpenFiles: true, keepNames: ["bundled-skills"])
                ),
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
        case .folderContents(let urls, let filter):
            var total: Int64 = 0
            var linked: [String] = []
            for url in urls {
                // A link (or a path through a linked parent, like ~/.gradle/caches) points at the SSD. Leave it.
                if url.isSymlink || !DiskInfo.isOnInternalDisk(url) {
                    linked.append(url.lastPathComponent)
                    continue
                }
                if filter.minIdleDays == 0 && !filter.skipOpenFiles && filter.keepNewestWhileRunning == nil {
                    total += SizeCalculator.allocatedSize(of: url)
                } else {
                    total += targets(in: url, filter: filter).reduce(0) { $0 + SizeCalculator.allocatedSize(of: $1) }
                }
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
        case .folderContents(let urls, let filter):
            var failures = 0
            for url in urls where !url.isSymlink && DiskInfo.isOnInternalDisk(url) {
                // Re-check at clean time: settings can be edited by hand with `defaults write`.
                if item.isCustom, let problem = problem(withCustomFolder: url) {
                    return problem
                }
                for child in targets(in: url, filter: filter) {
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

    // MARK: - Filtered contents

    /// The items inside `folder` that the filter allows deleting.
    static func targets(in folder: URL, filter: ContentFilter) -> [URL] {
        let children = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: []
        )) ?? []
        if children.isEmpty {
            return []
        }
        var appRunning = false
        if let bundleID = filter.keepNewestWhileRunning {
            appRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
        }
        let openNames = filter.skipOpenFiles ? openItemNames(in: folder) : []
        return select(children, filter: filter, appRunning: appRunning, openNames: openNames, now: Date())
    }

    /// Pure selection logic, separated for tests.
    static func select(_ children: [URL], filter: ContentFilter, appRunning: Bool, openNames: Set<String>, now: Date) -> [URL] {
        var result = children.filter { !openNames.contains($0.lastPathComponent) && !filter.keepNames.contains($0.lastPathComponent) }
        if appRunning, let newest = children.max(by: { modificationDate($0) < modificationDate($1) }) {
            result.removeAll { $0 == newest }
        }
        if filter.minIdleDays > 0 {
            let cutoff = now.addingTimeInterval(-filter.minIdleDays * 86_400)
            result.removeAll { touchedSince(cutoff, $0) }
        }
        return result
    }

    private static func modificationDate(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    /// True if the item, or anything inside it, changed after `cutoff`. Stops at the first recent file.
    static func touchedSince(_ cutoff: Date, _ url: URL) -> Bool {
        if modificationDate(url) > cutoff {
            return true
        }
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            return false
        }
        for case let item as URL in enumerator {
            if modificationDate(item) > cutoff {
                return true
            }
        }
        return false
    }

    /// Names of the direct children of `folder` that some running process has a file open in.
    private static func openItemNames(in folder: URL) -> Set<String> {
        let prefix = folder.resolvingSymlinksInPath().path + "/"
        let output = Shell.run("/usr/sbin/lsof", ["-n", "-w", "-F", "n"]).output
        var names = Set<String>()
        for line in output.split(separator: "\n") where line.hasPrefix("n") {
            let path = String(line.dropFirst())
            guard path.hasPrefix(prefix) else { continue }
            if let first = path.dropFirst(prefix.count).split(separator: "/").first {
                names.insert(String(first))
            }
        }
        return names
    }

    // MARK: - System folders

    /// A folder inside the per-user system folder (/var/folders/…/), found through macOS itself
    /// rather than $TMPDIR, which shells often point elsewhere. Empty if it can't be found.
    static func darwinUserFolder(_ sub: String) -> [URL] {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count) > 0 else {
            return []
        }
        let temp = buffer.withUnsafeBufferPointer { URL(fileURLWithPath: String(cString: $0.baseAddress!)) }.standardizedFileURL
        let base = temp.deletingLastPathComponent()
        guard base.path.contains("/var/folders/") else {
            return []
        }
        return [base.appendingPathComponent(sub)]
    }

    /// Claude Code's scratch folder for this user, if it exists.
    static func claudeTempFolder() -> [URL] {
        let url = URL(fileURLWithPath: "/private/tmp/claude-\(getuid())")
        return FileManager.default.fileExists(atPath: url.path) ? [url] : []
    }
}
