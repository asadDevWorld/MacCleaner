import AppKit
import Foundation
import ServiceManagement

struct SpaceEntry: Identifiable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let linkTarget: String?
    let canMoveAndLink: Bool
}

struct SpaceSection: Identifiable {
    var id: String { title }
    let title: String
    var entries: [SpaceEntry]
}

struct FileEntry: Identifiable, Hashable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let modified: Date
    let isFolder: Bool
}

@MainActor
final class AppState: ObservableObject {
    // MARK: Settings
    @Published var ssdName: String {
        didSet { UserDefaults.standard.set(ssdName, forKey: "ssdName"); refreshDisks() }
    }
    @Published var screenshotAutoSwitch: Bool {
        didSet {
            UserDefaults.standard.set(screenshotAutoSwitch, forKey: "screenshotAutoSwitch")
            applyScreenshotLocation()
        }
    }
    @Published var sweepScreenshotsOnConnect: Bool {
        didSet { UserDefaults.standard.set(sweepScreenshotsOnConnect, forKey: "sweepScreenshotsOnConnect") }
    }
    /// Where screenshots go when the SSD is not connected.
    @Published var internalScreenshotFolder: URL {
        didSet { UserDefaults.standard.set(internalScreenshotFolder.path, forKey: "internalScreenshotFolder") }
    }
    @Published var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled
    /// Top-level folder on the SSD that mirrors your home folder.
    @Published var offloadFolderName: String = Preferences.offloadFolderName {
        didSet { Preferences.offloadFolderName = offloadFolderName }
    }
    @Published var customFolders: [CustomFolder] = Preferences.customCleanupFolders
    @Published var extraProtectedPaths: [String] = Preferences.extraProtectedPaths

    // MARK: State
    @Published var internalDisk: VolumeInfo?
    @Published var ssd: VolumeInfo?
    @Published var externalVolumes: [VolumeInfo] = []
    @Published var cleanupItems: [CleanupItem] = []
    @Published var runtimes: [SimRuntime] = []
    @Published var spaceSections: [SpaceSection] = []
    @Published var isScanningSpace = false
    @Published var isMeasuring = false
    @Published var isQuickCleaning = false
    @Published var screenshotLocation: URL = ScreenshotManager.currentLocation()
    @Published var log: [String] = []
    @Published var busyPaths: Set<String> = []

    private var observers: [NSObjectProtocol] = []

    init() {
        let defaults = UserDefaults.standard
        let savedName = defaults.string(forKey: "ssdName")
        // First launch: pick the first external drive. The user can change it in Settings.
        ssdName = savedName ?? DiskInfo.externalVolumes().first?.name ?? ""
        screenshotAutoSwitch = defaults.object(forKey: "screenshotAutoSwitch") as? Bool ?? false
        sweepScreenshotsOnConnect = defaults.object(forKey: "sweepScreenshotsOnConnect") as? Bool ?? true

        if let saved = defaults.string(forKey: "internalScreenshotFolder") {
            internalScreenshotFolder = URL(fileURLWithPath: saved)
        } else {
            let current = ScreenshotManager.currentLocation()
            internalScreenshotFolder = DiskInfo.isOnInternalDisk(current)
                ? current
                : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        }

        refreshDisks()
        watchVolumes()
        applyScreenshotLocation()
        Task { await measureAll() }
    }

    // MARK: Disks

    var ssdURL: URL? { ssd?.url }

    /// Name to show in the UI, even before a drive is chosen.
    var ssdDisplayName: String { ssdName.isEmpty ? "External SSD" : ssdName }

    func refreshDisks() {
        internalDisk = DiskInfo.internalDisk
        externalVolumes = DiskInfo.externalVolumes()
        ssd = externalVolumes.first { $0.name == ssdName }
        screenshotLocation = ScreenshotManager.currentLocation()
    }

    private func watchVolumes() {
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didMountNotification,
            NSWorkspace.willUnmountNotification,
            NSWorkspace.didUnmountNotification,
        ]
        for name in names {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let volume = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL
                Task { @MainActor in
                    self?.volumeChanged(name: name, volume: volume)
                }
            }
            observers.append(token)
        }
    }

    private func volumeChanged(name: Notification.Name, volume: URL?) {
        let isOurSSD = volume?.lastPathComponent == ssdName
        if name == NSWorkspace.willUnmountNotification, isOurSSD {
            // Switch screenshots back before the drive disappears.
            if screenshotAutoSwitch {
                ScreenshotManager.setLocation(internalScreenshotFolder)
                addLog("SSD ejecting: screenshots now save to \(internalScreenshotFolder.tildePath)")
            }
            ssd = nil
            screenshotLocation = ScreenshotManager.currentLocation()
            return
        }
        refreshDisks()
        if isOurSSD {
            applyScreenshotLocation()
            if name == NSWorkspace.didMountNotification {
                if screenshotAutoSwitch, sweepScreenshotsOnConnect {
                    Task { await sweepScreenshots() }
                }
                Task { await measureAll() }
            }
        }
    }

    // MARK: Screenshots

    var ssdScreenshotFolder: URL? {
        guard let ssdURL else { return nil }
        return FileMover.mirroredURL(for: internalScreenshotFolder, ssd: ssdURL)
    }

    func applyScreenshotLocation() {
        guard screenshotAutoSwitch else {
            screenshotLocation = ScreenshotManager.currentLocation()
            return
        }
        let target = ssdScreenshotFolder ?? internalScreenshotFolder
        if ScreenshotManager.currentLocation().standardizedFileURL != target.standardizedFileURL {
            ScreenshotManager.setLocation(target)
            addLog("Screenshots now save to \(target.tildePath)")
        }
        screenshotLocation = ScreenshotManager.currentLocation()
    }

    func sweepScreenshots() async {
        guard let ssdURL, let folder = ssdScreenshotFolder else { return }
        let source = internalScreenshotFolder
        let (moved, failed) = await Task.detached {
            ScreenshotManager.sweep(from: source, to: folder, ssd: ssdURL)
        }.value
        if moved > 0 || failed > 0 {
            addLog("Moved \(moved) screenshot(s) to SSD" + (failed > 0 ? ", \(failed) skipped" : ""))
        }
        refreshDisks()
    }

    // MARK: Cleanup

    var quickCleanTotal: Int64 {
        cleanupItems.filter(\.inQuickClean).compactMap(\.size).reduce(0, +)
    }

    func setQuickClean(_ id: String, _ enabled: Bool) {
        guard let index = cleanupItems.firstIndex(where: { $0.id == id }) else { return }
        cleanupItems[index].quickClean = enabled
        if cleanupItems[index].isCustom {
            updateCustomFolder(path: String(id.dropFirst("custom:".count))) { $0.quickClean = enabled }
        } else {
            var overrides = Preferences.quickCleanOverrides
            overrides[id] = enabled
            Preferences.quickCleanOverrides = overrides
        }
    }

    // MARK: Custom folders & protection

    /// Adds a folder whose contents can be cleaned. Returns an error message if it isn't allowed.
    func addCustomFolder(_ url: URL, onlyWhenSSDConnected: Bool) -> String? {
        if let problem = CleanupCatalog.problem(withCustomFolder: url) {
            return problem
        }
        let path = url.standardizedFileURL.path
        guard !customFolders.contains(where: { $0.url.standardizedFileURL.path == path }) else { return nil }
        customFolders.append(CustomFolder(path: url.tildePath, onlyWhenSSDConnected: onlyWhenSSDConnected))
        Preferences.customCleanupFolders = customFolders
        Task { await measureAll() }
        return nil
    }

    func updateCustomFolder(path: String, _ change: (inout CustomFolder) -> Void) {
        guard let index = customFolders.firstIndex(where: { $0.path == path }) else { return }
        change(&customFolders[index])
        Preferences.customCleanupFolders = customFolders
    }

    func setCustomFolderOnlyWhenSSD(path: String, _ value: Bool) {
        updateCustomFolder(path: path) { $0.onlyWhenSSDConnected = value }
        Task { await measureAll() }
    }

    func removeCustomFolder(path: String) {
        customFolders.removeAll { $0.path == path }
        Preferences.customCleanupFolders = customFolders
        Task { await measureAll() }
    }

    func addProtectedPath(_ url: URL) {
        let path = url.tildePath
        guard !extraProtectedPaths.contains(path) else { return }
        extraProtectedPaths.append(path)
        Preferences.extraProtectedPaths = extraProtectedPaths
    }

    func removeProtectedPath(_ path: String) {
        extraProtectedPaths.removeAll { $0 == path }
        Preferences.extraProtectedPaths = extraProtectedPaths
    }

    func measureAll() async {
        isMeasuring = true
        cleanupItems = CleanupCatalog.items(ssdConnected: ssd != nil)
        for index in cleanupItems.indices {
            let item = cleanupItems[index]
            let (size, note) = await Task.detached { CleanupCatalog.measure(item) }.value
            if index < cleanupItems.count, cleanupItems[index].id == item.id {
                cleanupItems[index].size = size
                cleanupItems[index].note = note
            }
        }
        runtimes = await Task.detached { SimulatorRuntimes.load() }.value
        isMeasuring = false
    }

    func clean(_ id: String) async {
        guard let index = cleanupItems.firstIndex(where: { $0.id == id }) else { return }
        let item = cleanupItems[index]
        cleanupItems[index].isWorking = true
        let before = internalDisk?.available ?? 0
        let error = await Task.detached { CleanupCatalog.clean(item) }.value
        refreshDisks()
        let freed = (internalDisk?.available ?? 0) - before
        addLog("Cleaned \(item.title)" + (freed > 0 ? ": freed \(Bytes.format(freed))" : "") + (error.map { ". \($0)" } ?? ""))
        if let i = cleanupItems.firstIndex(where: { $0.id == id }) {
            let (size, note) = await Task.detached { CleanupCatalog.measure(item) }.value
            cleanupItems[i].size = size
            cleanupItems[i].note = note
            cleanupItems[i].isWorking = false
        }
    }

    func quickClean() async {
        isQuickCleaning = true
        if cleanupItems.isEmpty {
            await measureAll()
        }
        let before = internalDisk?.available ?? 0
        for item in cleanupItems where item.inQuickClean {
            await clean(item.id)
        }
        refreshDisks()
        let freed = (internalDisk?.available ?? 0) - before
        addLog("Quick Clean done: \(Bytes.format(max(freed, 0))) freed")
        isQuickCleaning = false
    }

    func deleteRuntime(_ runtime: SimRuntime) async {
        busyPaths.insert(runtime.id)
        let error = await Task.detached { SimulatorRuntimes.delete(runtime) }.value
        addLog(error == nil ? "Deleted simulator \(runtime.title) (\(Bytes.format(runtime.sizeBytes)))" : "Couldn't delete \(runtime.title): \(error!)")
        busyPaths.remove(runtime.id)
        if error == nil {
            // macOS finishes removing the disk image in the background, so simctl may still list it for a bit.
            runtimes.removeAll { $0.id == runtime.id }
        }
        refreshDisks()
        try? await Task.sleep(for: .seconds(5))
        let fresh = await Task.detached { SimulatorRuntimes.load() }.value
        runtimes = fresh.filter { r in error != nil || r.id != runtime.id }
        refreshDisks()
    }

    // MARK: Moving

    func move(_ urls: [URL]) async {
        guard let ssdURL else {
            addLog("Connect \(ssdDisplayName) first.")
            return
        }
        for url in urls {
            busyPaths.insert(url.path)
            let result: Result<URL, Error> = await Task.detached {
                Result { try FileMover.moveToSSD(url, ssd: ssdURL) }
            }.value
            busyPaths.remove(url.path)
            switch result {
            case .success(let dest): addLog("Moved \(url.lastPathComponent) → \(dest.path)")
            case .failure(let error): addLog("Skipped \(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        refreshDisks()
    }

    func moveAndLink(_ url: URL) async {
        guard let ssdURL else {
            addLog("Connect \(ssdDisplayName) first.")
            return
        }
        busyPaths.insert(url.path)
        let result: Result<URL, Error> = await Task.detached {
            Result { try FileMover.moveAndLink(url, ssd: ssdURL) }
        }.value
        busyPaths.remove(url.path)
        switch result {
        case .success(let dest): addLog("Moved \(url.tildePath) to \(dest.path) and left a link behind")
        case .failure(let error): addLog("Skipped \(url.tildePath): \(error.localizedDescription)")
        }
        refreshDisks()
        await scanSpace()
    }

    func listFolder(_ folder: URL) async -> [FileEntry] {
        await Task.detached {
            let keys: [URLResourceKey] = [.contentModificationDateKey, .isDirectoryKey]
            let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
            return items.compactMap { url -> FileEntry? in
                guard !url.isSymlink else { return nil }
                let v = try? url.resourceValues(forKeys: Set(keys))
                return FileEntry(
                    url: url,
                    size: SizeCalculator.allocatedSize(of: url),
                    modified: v?.contentModificationDate ?? .distantPast,
                    isFolder: v?.isDirectory ?? false
                )
            }
            .sorted { $0.size > $1.size }
        }.value
    }

    // MARK: Space usage

    func scanSpace() async {
        isScanningSpace = true
        let home = FileManager.default.homeDirectoryForCurrentUser
        let groups: [(String, URL, Int64)] = [
            ("Home folder", home, 100_000_000),
            ("Library", home.appendingPathComponent("Library"), 200_000_000),
            ("Application Support", home.appendingPathComponent("Library/Application Support"), 200_000_000),
            ("Developer", home.appendingPathComponent("Library/Developer"), 100_000_000),
        ]
        var sections: [SpaceSection] = []
        for (title, folder, minimum) in groups {
            let entries = await Task.detached { () -> [SpaceEntry] in
                let children = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
                return children.compactMap { child -> SpaceEntry? in
                    if child.isSymlink {
                        let target = (try? FileManager.default.destinationOfSymbolicLink(atPath: child.path)) ?? "?"
                        return target.hasPrefix("/Volumes/") ? SpaceEntry(url: child, size: 0, linkTarget: target, canMoveAndLink: false) : nil
                    }
                    let size = SizeCalculator.allocatedSize(of: child)
                    guard size >= minimum else { return nil }
                    let isDotFolder = child.deletingLastPathComponent() == home && child.lastPathComponent.hasPrefix(".")
                    return SpaceEntry(url: child, size: size, linkTarget: nil, canMoveAndLink: isDotFolder && !FileMover.isProtected(child))
                }
                .sorted { ($0.linkTarget == nil ? $0.size : -1) > ($1.linkTarget == nil ? $1.size : -1) }
            }.value
            sections.append(SpaceSection(title: title, entries: entries))
            spaceSections = sections
        }
        isScanningSpace = false
    }

    // MARK: Login item

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            addLog("Launch at login: \(error.localizedDescription). Install the app in /Applications first.")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func addLog(_ message: String) {
        let time = Date().formatted(date: .omitted, time: .shortened)
        log.insert("\(time)  \(message)", at: 0)
        if log.count > 200 {
            log.removeLast()
        }
    }
}
