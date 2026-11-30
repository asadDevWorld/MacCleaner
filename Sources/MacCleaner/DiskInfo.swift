import Foundation

struct VolumeInfo: Identifiable, Equatable {
    var id: String { url.path }
    let name: String
    let url: URL
    let total: Int64
    let available: Int64

    var used: Int64 { max(total - available, 0) }
    var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

enum DiskInfo {
    private static let keys: Set<URLResourceKey> = [
        .volumeNameKey,
        .volumeTotalCapacityKey,
        .volumeAvailableCapacityForImportantUsageKey,
        .volumeAvailableCapacityKey,
        .volumeIsInternalKey,
        .volumeIsReadOnlyKey,
        .volumeIsBrowsableKey,
    ]

    static func info(for url: URL) -> VolumeInfo? {
        guard let v = try? url.resourceValues(forKeys: keys), let total = v.volumeTotalCapacity else {
            return nil
        }
        let important = v.volumeAvailableCapacityForImportantUsage ?? 0
        let available = important > 0 ? important : Int64(v.volumeAvailableCapacity ?? 0)
        return VolumeInfo(name: v.volumeName ?? url.lastPathComponent, url: url, total: Int64(total), available: available)
    }

    static var internalDisk: VolumeInfo? {
        info(for: URL(fileURLWithPath: "/"))
    }

    /// Writable external volumes the user can offload to.
    static func externalVolumes() -> [VolumeInfo] {
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: [.skipHiddenVolumes]) ?? []
        return urls.compactMap { url -> VolumeInfo? in
            guard url.path.hasPrefix("/Volumes/"),
                  let v = try? url.resourceValues(forKeys: keys),
                  v.volumeIsInternal != true,
                  v.volumeIsReadOnly != true,
                  v.volumeIsBrowsable != false else {
                return nil
            }
            return info(for: url)
        }
    }

    /// True when the file lives on the Mac's built-in disk.
    static func isOnInternalDisk(_ url: URL) -> Bool {
        let resolved = url.resolvingSymlinksInPath()
        return !resolved.path.hasPrefix("/Volumes/")
    }
}

enum SizeCalculator {
    private static let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey, .isSymbolicLinkKey]

    /// Disk space actually used by a file or folder. Symlinks count as 0 (their data lives elsewhere).
    static func allocatedSize(of url: URL) -> Int64 {
        guard let top = try? url.resourceValues(forKeys: keys) else { return 0 }
        if top.isSymbolicLink == true {
            return 0
        }
        if top.isRegularFile == true {
            return Int64(top.totalFileAllocatedSize ?? top.fileAllocatedSize ?? 0)
        }
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in true }) else {
            return 0
        }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            guard let v = try? file.resourceValues(forKeys: keys), v.isRegularFile == true else { continue }
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        }
        return total
    }

    /// File count and logical byte count — used to verify a copy is complete before deleting the original.
    static func logicalStats(of url: URL) -> (files: Int, bytes: Int64) {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .isRegularFileKey]
        if let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true {
            return (1, Int64(v.fileSize ?? 0))
        }
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in true }) else {
            return (0, 0)
        }
        var files = 0
        var bytes: Int64 = 0
        for case let file as URL in enumerator {
            guard let v = try? file.resourceValues(forKeys: keys), v.isRegularFile == true else { continue }
            files += 1
            bytes += Int64(v.fileSize ?? 0)
        }
        return (files, bytes)
    }
}
