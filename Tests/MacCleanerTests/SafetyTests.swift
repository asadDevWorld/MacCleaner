import XCTest
@testable import MacCleaner

/// These tests guard the promises in the README: nothing important is moved, emptied or overwritten.
final class SafetyTests: XCTestCase {
    private let home = FileManager.default.homeDirectoryForCurrentUser
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("MacCleanerTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    // MARK: Protected folders

    func testHomeFoldersAreProtected() {
        for path in ["", "Library", "Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", ".ssh", ".Trash"] {
            XCTAssertTrue(FileMover.isProtected(home.appendingPathComponent(path), extra: []), path)
        }
    }

    func testSystemAndToolFoldersAreProtected() {
        let paths = [
            home.appendingPathComponent("Library/Developer/CoreSimulator/Devices"),
            home.appendingPathComponent("Library/Keychains/login.keychain-db"),
            home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs"),
            home.appendingPathComponent(".claude/projects"),
            home.appendingPathComponent(".claude.json"),
            URL(fileURLWithPath: "/Library/Developer/CoreSimulator"),
            URL(fileURLWithPath: "/System/Library"),
            URL(fileURLWithPath: "/Applications/Xcode.app"),
        ]
        for url in paths {
            XCTAssertTrue(FileMover.isProtected(url, extra: []), url.path)
        }
    }

    func testFilesInsideUserFoldersCanBeMoved() {
        XCTAssertFalse(FileMover.isProtected(home.appendingPathComponent("Downloads/video.mp4"), extra: []))
        XCTAssertFalse(FileMover.isProtected(home.appendingPathComponent(".gradle"), extra: []))
    }

    func testUserProtectedFoldersIncludeTheirContents() {
        let extra = ["~/Work"]
        XCTAssertTrue(FileMover.isProtected(home.appendingPathComponent("Work"), extra: extra))
        XCTAssertTrue(FileMover.isProtected(home.appendingPathComponent("Work/app/build"), extra: extra))
        XCTAssertFalse(FileMover.isProtected(home.appendingPathComponent("Workshop"), extra: extra))
    }

    // MARK: Custom cleanup folders

    func testOwnFilesCanNeverBeEmptied() {
        let forbidden = [
            URL(fileURLWithPath: "/"),
            URL(fileURLWithPath: "/Users"),
            home,
            home.appendingPathComponent("Documents"),
            home.appendingPathComponent("Documents/Projects/cache"),
            home.appendingPathComponent("Desktop/tmp"),
            home.appendingPathComponent("Pictures"),
        ]
        for url in forbidden {
            XCTAssertTrue(FileMover.isUserContent(url), url.path)
            XCTAssertNotNil(CleanupCatalog.problem(withCustomFolder: url), url.path)
        }
    }

    func testACacheFolderCanBeAdded() {
        XCTAssertNil(CleanupCatalog.problem(withCustomFolder: tempRoot))
    }

    func testAFileIsNotAValidCleanupFolder() throws {
        let file = tempRoot.appendingPathComponent("a.txt")
        try "x".write(to: file, atomically: true, encoding: .utf8)
        XCTAssertNotNil(CleanupCatalog.problem(withCustomFolder: file))
    }

    // MARK: Moving

    func testMirroredPathKeepsHomeLayout() {
        let ssd = URL(fileURLWithPath: "/Volumes/TestSSD")
        let source = home.appendingPathComponent("Downloads/clip.mov")
        let expected = "/Volumes/TestSSD/\(FileMover.offloadFolderName)/Downloads/clip.mov"
        XCTAssertEqual(FileMover.mirroredURL(for: source, ssd: ssd).path, expected)
    }

    func testMoveCopiesVerifiesAndRemovesOriginal() throws {
        let (ssd, source) = try makeSourceFolder()
        let destination = try FileMover.moveToSSD(source, ssd: ssd)

        XCTAssertFalse(FileManager.default.fileExists(atPath: source.path))
        XCTAssertEqual(try String(contentsOf: destination.appendingPathComponent("sub/a.txt"), encoding: .utf8), "hello")
        XCTAssertEqual(SizeCalculator.logicalStats(of: destination).files, 2)
    }

    func testMoveNeverOverwrites() throws {
        let (ssd, source) = try makeSourceFolder()
        let first = try FileMover.moveToSSD(source, ssd: ssd)
        let (_, again) = try makeSourceFolder(ssd: ssd)
        let second = try FileMover.moveToSSD(again, ssd: ssd)

        XCTAssertNotEqual(first, second)
        XCTAssertEqual(second.lastPathComponent, "project 2")
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.path))
    }

    func testMoveFailsWhenSSDIsMissing() throws {
        let (_, source) = try makeSourceFolder()
        let missing = tempRoot.appendingPathComponent("NoSuchDrive")
        XCTAssertThrowsError(try FileMover.moveToSSD(source, ssd: missing))
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }

    func testMoveAndLinkLeavesWorkingSymlink() throws {
        let (ssd, source) = try makeSourceFolder()
        let destination = try FileMover.moveAndLink(source, ssd: ssd)

        XCTAssertTrue(source.isSymlink)
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: source.path), destination.path)
        XCTAssertEqual(try String(contentsOf: source.appendingPathComponent("sub/a.txt"), encoding: .utf8), "hello")
    }

    func testUniqueNameKeepsExtension() throws {
        let file = tempRoot.appendingPathComponent("shot.png")
        try Data().write(to: file)
        XCTAssertEqual(FileMover.uniqueURL(for: file).lastPathComponent, "shot 2.png")
    }

    // MARK: Screenshots

    func testSweepMovesOnlyScreenCaptures() throws {
        let fm = FileManager.default
        let ssd = tempRoot.appendingPathComponent("SSD")
        let desktop = tempRoot.appendingPathComponent("Desktop")
        let target = ssd.appendingPathComponent("Screenshots")
        try fm.createDirectory(at: ssd, withIntermediateDirectories: true)
        try fm.createDirectory(at: desktop, withIntermediateDirectories: true)

        let shot = desktop.appendingPathComponent("Screenshot 1.png")
        let notes = desktop.appendingPathComponent("notes.txt")
        try Data([1, 2, 3]).write(to: shot)
        try "keep me".write(to: notes, atomically: true, encoding: .utf8)
        let flag: [UInt8] = [1]
        XCTAssertEqual(setxattr(shot.path, "com.apple.metadata:kMDItemIsScreenCapture", flag, flag.count, 0, 0), 0)

        let (moved, failed) = ScreenshotManager.sweep(from: desktop, to: target, ssd: ssd)

        XCTAssertEqual(moved, 1)
        XCTAssertEqual(failed, 0)
        XCTAssertTrue(fm.fileExists(atPath: target.appendingPathComponent("Screenshot 1.png").path))
        XCTAssertTrue(fm.fileExists(atPath: notes.path), "Non-screenshot files must stay where they are")
    }

    // MARK: Settings

    func testOffloadFolderNameIsSanitized() {
        let original = UserDefaults.standard.object(forKey: Preferences.Key.offloadFolderName)
        defer { UserDefaults.standard.set(original, forKey: Preferences.Key.offloadFolderName) }

        Preferences.offloadFolderName = "Mac Backup"
        XCTAssertEqual(Preferences.offloadFolderName, "Mac Backup")
        Preferences.offloadFolderName = "../../etc"
        XCTAssertEqual(Preferences.offloadFolderName, Preferences.defaultOffloadFolderName)
        Preferences.offloadFolderName = "  "
        XCTAssertEqual(Preferences.offloadFolderName, Preferences.defaultOffloadFolderName)
    }

    // MARK: Helpers

    /// Makes a fake SSD folder and a "project" folder with two files on the internal disk.
    private func makeSourceFolder(ssd existing: URL? = nil) throws -> (ssd: URL, source: URL) {
        let fm = FileManager.default
        let ssd = existing ?? tempRoot.appendingPathComponent("SSD")
        try fm.createDirectory(at: ssd, withIntermediateDirectories: true)
        let source = tempRoot.appendingPathComponent("internal-\(UUID().uuidString)/project")
        try fm.createDirectory(at: source.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try "hello".write(to: source.appendingPathComponent("sub/a.txt"), atomically: true, encoding: .utf8)
        try Data(repeating: 1, count: 4096).write(to: source.appendingPathComponent("b.bin"))
        return (ssd, source)
    }
}
