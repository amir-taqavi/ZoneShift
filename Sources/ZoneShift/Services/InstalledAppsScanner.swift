import AppKit
import Foundation

enum InstalledAppsScanner {
    private static let searchRoots: [URL] = [
        URL(fileURLWithPath: "/Applications", isDirectory: true),
        URL(fileURLWithPath: "/System/Applications", isDirectory: true),
        URL(fileURLWithPath: "/System/Applications/Utilities", isDirectory: true),
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
    ]

    static func scanAsync() async -> [InstalledApp] {
        await Task.detached(priority: .userInitiated) {
            scanSync()
        }.value
    }

    static func scanSync() -> [InstalledApp] {
        let fm = FileManager.default
        let selfBundleID = Bundle.main.bundleIdentifier ?? "com.zoneshift.app"
        var seenPaths = Set<String>()
        var results: [InstalledApp] = []

        for root in searchRoots {
            guard fm.fileExists(atPath: root.path) else { continue }
            scanDirectory(root, depth: 0, maxDepth: 2, selfBundleID: selfBundleID, seenPaths: &seenPaths, results: &results)
        }

        // Prioritize commonly requested apps slightly in suggestions while keeping alphabetical sort overall
        return results.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private static func scanDirectory(
        _ directory: URL,
        depth: Int,
        maxDepth: Int,
        selfBundleID: String,
        seenPaths: inout Set<String>,
        results: inout [InstalledApp]
    ) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        for item in items {
            let ext = item.pathExtension.lowercased()
            if ext == "app" {
                let resolved = item.standardizedFileURL.path
                guard !seenPaths.contains(resolved) else { continue }
                seenPaths.insert(resolved)

                if let app = inspectAppBundle(at: item),
                   app.bundleIdentifier != selfBundleID,
                   app.name != "ZoneShift" {
                    results.append(app)
                }
            } else if depth < maxDepth {
                if let values = try? item.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
                   values.isDirectory == true,
                   values.isPackage != true {
                    scanDirectory(item, depth: depth + 1, maxDepth: maxDepth, selfBundleID: selfBundleID, seenPaths: &seenPaths, results: &results)
                }
            }
        }
    }

    static func inspectAppBundle(at url: URL) -> InstalledApp? {
        guard let bundle = Bundle(url: url),
              let bundleID = bundle.bundleIdentifier,
              !bundleID.isEmpty else {
            return nil
        }

        let displayName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent

        return InstalledApp(
            name: displayName,
            bundleIdentifier: bundleID,
            path: url.standardizedFileURL.path
        )
    }
}
