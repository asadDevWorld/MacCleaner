import Foundation

/// Points macOS screenshots at the SSD while it's connected, and back to the internal folder when it isn't.
enum ScreenshotManager {
    private static let domain = "com.apple.screencapture"
    private static let keys = ["location", "location-screenshot", "location-screenrecording"]

    static func currentLocation() -> URL {
        let result = Shell.run("/usr/bin/defaults", ["read", domain, "location"])
        let raw = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.ok, !raw.isEmpty else {
            return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        }
        return URL(fileURLWithPath: (raw as NSString).expandingTildeInPath)
    }

    /// Changes where new screenshots and screen recordings are saved.
    static func setLocation(_ url: URL) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for key in keys {
            Shell.run("/usr/bin/defaults", ["write", domain, key, url.path])
        }
        // Make the screenshot service pick up the change.
        Shell.run("/usr/bin/killall", ["SystemUIServer"])
        Shell.run("/usr/bin/killall", ["screencaptureui"])
    }

    /// True for files macOS made with the screenshot tool (it tags them with kMDItemIsScreenCapture).
    static func isScreenCapture(_ url: URL) -> Bool {
        getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, XATTR_NOFOLLOW) >= 0
    }

    /// Moves screenshots and screen recordings from the internal folder to the SSD folder.
    /// Only files macOS tagged as screen captures move, so a shared folder like ~/Desktop keeps everything else.
    /// Returns (moved, failed).
    static func sweep(from internalFolder: URL, to ssdFolder: URL, ssd: URL) -> (Int, Int) {
        let fm = FileManager.default
        guard internalFolder.standardizedFileURL != ssdFolder.standardizedFileURL,
              let files = try? fm.contentsOfDirectory(at: internalFolder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return (0, 0)
        }
        var moved = 0
        var failed = 0
        for file in files where isScreenCapture(file) {
            do {
                try FileMover.moveToSSD(file, ssd: ssd, destinationFolder: ssdFolder)
                moved += 1
            } catch {
                failed += 1
            }
        }
        return (moved, failed)
    }
}
