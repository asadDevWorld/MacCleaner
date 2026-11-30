import Foundation

enum MoveError: LocalizedError {
    case notOnInternalDisk(String)
    case ssdMissing
    case protectedPath(String)
    case verifyFailed(String)
    case alreadyLinked(String)

    var errorDescription: String? {
        switch self {
        case .notOnInternalDisk(let p): return "\(p) is already on an external drive."
        case .ssdMissing: return "The SSD is not connected."
        case .protectedPath(let p): return "\(p) must stay on the internal disk (moving it would break macOS or Xcode)."
        case .verifyFailed(let p): return "Copy of \(p) did not match the original, so nothing was deleted."
        case .alreadyLinked(let p): return "\(p) is already a link to the SSD."
        }
    }
}

/// Moves things from the internal disk to the SSD.
/// Rule: copy → verify file count and bytes → only then delete the original. Never overwrites.
/// Files land in <SSD>/<offload folder>/<same path as in your home folder>, e.g.
/// ~/Documents/Screenshots/a.png → /Volumes/MySSD/MacOffload/Documents/Screenshots/a.png
enum FileMover {
    static var offloadFolderName: String { Preferences.offloadFolderName }

    private static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    /// Folders that must never be moved or linked to the SSD.
    /// `extra` holds the user's own protected folders from Settings.
    static func isProtected(_ url: URL, extra: [String] = Preferences.extraProtectedPaths) -> Bool {
        let path = url.standardizedFileURL.path
        let homePath = home.path
        let exact: Set<String> = [
            homePath,
            homePath + "/Library",
            homePath + "/Desktop",
            homePath + "/Documents",
            homePath + "/Downloads",
            homePath + "/Movies",
            homePath + "/Music",
            homePath + "/Pictures",
            homePath + "/Applications",
            homePath + "/.ssh",
            homePath + "/.Trash",
        ]
        if exact.contains(path) {
            return true
        }
        // Simulator folders hang Flutter and simctl when symlinked. Keychains, iCloud and system data stay put too.
        let forbiddenPrefixes = [
            homePath + "/Library/Developer/CoreSimulator",
            homePath + "/Library/Keychains",
            homePath + "/Library/Mobile Documents",
            homePath + "/Library/CloudStorage",
            homePath + "/Library/Containers",
            homePath + "/Library/Group Containers",
            homePath + "/Library/Application Support/Claude",
            "/Library/Developer/CoreSimulator",
            "/System",
            "/Applications",
        ]
        if forbiddenPrefixes.contains(where: { path == $0 || path.hasPrefix($0 + "/") }) {
            return true
        }
        // Claude's memory, settings and history (~/.claude, ~/.claude.json, …) must stay on the Mac.
        if path.hasPrefix(homePath + "/.claude") {
            return true
        }
        let userProtected = extra.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath).standardizedFileURL.path }
        return userProtected.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    /// Folders whose contents are your own files. Never allowed as a "clean everything inside" folder.
    static func isUserContent(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let homePath = home.path
        // The home folder itself, or anything above it (/, /Users).
        if homePath == path || homePath.hasPrefix(path + "/") || path == "/" {
            return true
        }
        let contentRoots = ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", "Library/Mobile Documents", "Library/CloudStorage"]
            .map { homePath + "/" + $0 }
        return contentRoots.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    static func offloadRoot(on ssd: URL) -> URL {
        ssd.appendingPathComponent(offloadFolderName, isDirectory: true)
    }

    /// Where an internal path is mirrored on the SSD.
    static func mirroredURL(for source: URL, ssd: URL) -> URL {
        let src = source.standardizedFileURL.path
        let homePath = home.path
        let root = offloadRoot(on: ssd)
        if src.hasPrefix(homePath + "/") {
            return root.appendingPathComponent(String(src.dropFirst(homePath.count + 1)))
        }
        return root.appendingPathComponent("Other").appendingPathComponent(source.lastPathComponent)
    }

    /// Moves a file or folder to the SSD, keeping the folder structure. Returns the new location.
    @discardableResult
    static func moveToSSD(_ source: URL, ssd: URL, destinationFolder: URL? = nil) throws -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: ssd.path) else { throw MoveError.ssdMissing }
        guard DiskInfo.isOnInternalDisk(source), !source.isSymlink else { throw MoveError.notOnInternalDisk(source.tildePath) }
        guard !isProtected(source) else { throw MoveError.protectedPath(source.tildePath) }

        let target: URL
        if let folder = destinationFolder {
            target = folder.appendingPathComponent(source.lastPathComponent)
        } else {
            target = mirroredURL(for: source, ssd: ssd)
        }
        let destination = uniqueURL(for: target)
        try copyVerifyAndDelete(source, to: destination)
        return destination
    }

    /// For tool folders that must stay at their path (e.g. a big dot-folder):
    /// moves it to the SSD and leaves a symlink behind, e.g. ~/.gradle → /Volumes/MySSD/MacOffload/.gradle.
    static func moveAndLink(_ source: URL, ssd: URL) throws -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: ssd.path) else { throw MoveError.ssdMissing }
        guard !source.isSymlink else { throw MoveError.alreadyLinked(source.tildePath) }
        guard DiskInfo.isOnInternalDisk(source) else { throw MoveError.notOnInternalDisk(source.tildePath) }
        guard !isProtected(source) else { throw MoveError.protectedPath(source.tildePath) }

        let destination = uniqueURL(for: mirroredURL(for: source, ssd: ssd))
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: source, to: destination)
        guard statsMatch(source, destination) else {
            try? fm.removeItem(at: destination)
            throw MoveError.verifyFailed(source.tildePath)
        }

        // Swap: original → .maccleaner-old, then link, then delete old. Roll back on any failure.
        let backup = source.deletingLastPathComponent().appendingPathComponent(source.lastPathComponent + ".maccleaner-old")
        try fm.moveItem(at: source, to: backup)
        do {
            try fm.createSymbolicLink(at: source, withDestinationURL: destination)
        } catch {
            try? fm.moveItem(at: backup, to: source)
            try? fm.removeItem(at: destination)
            throw error
        }
        try? fm.removeItem(at: backup)
        return destination
    }

    // MARK: - Helpers

    private static func copyVerifyAndDelete(_ source: URL, to destination: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: source, to: destination)
        guard statsMatch(source, destination) else {
            try? fm.removeItem(at: destination)
            throw MoveError.verifyFailed(source.tildePath)
        }
        try fm.removeItem(at: source)
    }

    private static func statsMatch(_ a: URL, _ b: URL) -> Bool {
        let sa = SizeCalculator.logicalStats(of: a)
        let sb = SizeCalculator.logicalStats(of: b)
        return sa.files == sb.files && sa.bytes == sb.bytes
    }

    /// Adds " 2", " 3"… before the extension if the name is taken. Never overwrites.
    static func uniqueURL(for url: URL) -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) || url.isSymlink else { return url }
        let ext = url.pathExtension
        let base = url.deletingPathExtension().lastPathComponent
        let dir = url.deletingLastPathComponent()
        var n = 2
        while true {
            let name = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            let candidate = dir.appendingPathComponent(name)
            if !fm.fileExists(atPath: candidate.path) {
                return candidate
            }
            n += 1
        }
    }
}
