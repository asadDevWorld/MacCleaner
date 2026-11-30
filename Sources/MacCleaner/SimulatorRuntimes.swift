import Foundation

/// An installed iOS/watchOS/tvOS/visionOS simulator runtime (each one is several GB on the internal disk).
struct SimRuntime: Identifiable {
    let id: String
    let platform: String
    let version: String
    let build: String
    let sizeBytes: Int64
    let deletable: Bool
    let runtimeIdentifier: String
    var deviceCount: Int
    /// Newest runtime for its platform — keep it.
    var isNewest: Bool

    var title: String { "\(platform) \(version)" }
}

enum SimulatorRuntimes {
    static func load() -> [SimRuntime] {
        let result = Shell.run("/usr/bin/xcrun", ["simctl", "runtime", "list", "-j"])
        guard result.ok,
              let data = result.output.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] else {
            return []
        }
        let counts = deviceCounts()
        var runtimes: [SimRuntime] = json.values.compactMap { r in
            guard let id = r["identifier"] as? String, let version = r["version"] as? String else { return nil }
            let runtimeId = r["runtimeIdentifier"] as? String ?? ""
            return SimRuntime(
                id: id,
                platform: platformName(r["platformIdentifier"] as? String ?? ""),
                version: version,
                build: r["build"] as? String ?? "",
                sizeBytes: (r["sizeBytes"] as? NSNumber)?.int64Value ?? 0,
                deletable: r["deletable"] as? Bool ?? false,
                runtimeIdentifier: runtimeId,
                deviceCount: counts[runtimeId] ?? 0,
                isNewest: false
            )
        }

        // Mark the newest version per platform.
        for platform in Set(runtimes.map(\.platform)) {
            let newest = runtimes
                .filter { $0.platform == platform }
                .max { $0.version.compare($1.version, options: .numeric) == .orderedAscending }
            if let newest, let index = runtimes.firstIndex(where: { $0.id == newest.id }) {
                runtimes[index].isNewest = true
            }
        }
        return runtimes.sorted {
            if $0.platform != $1.platform {
                return $0.platform < $1.platform
            }
            return $0.version.compare($1.version, options: .numeric) == .orderedDescending
        }
    }

    static func delete(_ runtime: SimRuntime) -> String? {
        let result = Shell.run("/usr/bin/xcrun", ["simctl", "runtime", "delete", runtime.id])
        return result.ok ? nil : result.output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func deviceCounts() -> [String: Int] {
        let result = Shell.run("/usr/bin/xcrun", ["simctl", "list", "devices", "-j"])
        guard let data = result.output.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let devices = json["devices"] as? [String: [Any]] else {
            return [:]
        }
        return devices.mapValues(\.count)
    }

    private static func platformName(_ id: String) -> String {
        if id.contains("iphone") { return "iOS" }
        if id.contains("watch") { return "watchOS" }
        if id.contains("appletv") { return "tvOS" }
        if id.contains("xr") { return "visionOS" }
        return id
    }
}
