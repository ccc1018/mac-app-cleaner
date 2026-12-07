import Foundation
import AppKit

public struct LibraryLocation: Sendable {
    public let url: URL
    public let category: RelatedFileCategory

    public init(url: URL, category: RelatedFileCategory) {
        self.url = url
        self.category = category
    }
}

public enum AppScanner {
    /// Standard macOS library directories where applications store service files.
    public static func standardLibraryLocations(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) -> [LibraryLocation] {
        let userLib = homeDirectory.appendingPathComponent("Library")
        let sysLib = URL(fileURLWithPath: "/Library")

        return [
            LibraryLocation(url: userLib.appendingPathComponent("Application Support"), category: .applicationSupport),
            LibraryLocation(url: sysLib.appendingPathComponent("Application Support"), category: .applicationSupport),
            LibraryLocation(url: userLib.appendingPathComponent("Caches"), category: .caches),
            LibraryLocation(url: sysLib.appendingPathComponent("Caches"), category: .caches),
            LibraryLocation(url: userLib.appendingPathComponent("Preferences"), category: .preferences),
            LibraryLocation(url: userLib.appendingPathComponent("Preferences/ByHost"), category: .preferences),
            LibraryLocation(url: sysLib.appendingPathComponent("Preferences"), category: .preferences),
            LibraryLocation(url: userLib.appendingPathComponent("Containers"), category: .containers),
            LibraryLocation(url: userLib.appendingPathComponent("Group Containers"), category: .groupContainers),
            LibraryLocation(url: userLib.appendingPathComponent("Logs"), category: .logs),
            LibraryLocation(url: userLib.appendingPathComponent("Logs/DiagnosticReports"), category: .logs),
            LibraryLocation(url: userLib.appendingPathComponent("Saved Application State"), category: .savedState),
            LibraryLocation(url: userLib.appendingPathComponent("LaunchAgents"), category: .launchAgents),
            LibraryLocation(url: sysLib.appendingPathComponent("LaunchAgents"), category: .launchAgents),
            LibraryLocation(url: sysLib.appendingPathComponent("LaunchDaemons"), category: .launchAgents),
            LibraryLocation(url: userLib.appendingPathComponent("HTTPStorages"), category: .httpStorages),
            LibraryLocation(url: userLib.appendingPathComponent("WebKit"), category: .webKit),
            LibraryLocation(url: userLib.appendingPathComponent("Cookies"), category: .cookies),
            LibraryLocation(url: userLib.appendingPathComponent("Application Scripts"), category: .scripts)
        ]
    }

    /// Discovers `.app` bundles in `/Applications` and `~/Applications` (up to depth 2).
    public static func discoverInstalledAppURLs(includeSystemApps: Bool = false) -> [URL] {
        let fm = FileManager.default
        let homeApps = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        var roots = [
            URL(fileURLWithPath: "/Applications"),
            homeApps
        ]
        if includeSystemApps {
            roots.append(URL(fileURLWithPath: "/System/Applications"))
            roots.append(URL(fileURLWithPath: "/System/Applications/Utilities"))
            roots.append(URL(fileURLWithPath: "/System/Library/CoreServices"))
        }

        var found: [URL] = []
        var seenPaths = Set<String>()

        for root in roots {
            collectApps(in: root, maxDepth: 2, currentDepth: 0, into: &found, seenPaths: &seenPaths)
        }
        return found
    }

    private static func collectApps(
        in directory: URL,
        maxDepth: Int,
        currentDepth: Int,
        into results: inout [URL],
        seenPaths: inout Set<String>
    ) {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        for entry in entries {
            let path = entry.standardizedFileURL.path
            if entry.pathExtension.lowercased() == "app" {
                if !seenPaths.contains(path) {
                    seenPaths.insert(path)
                    results.append(entry)
                }
            } else if currentDepth < maxDepth {
                if let rv = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                   rv.isDirectory == true,
                   rv.isSymbolicLink != true {
                    collectApps(
                        in: entry,
                        maxDepth: maxDepth,
                        currentDepth: currentDepth + 1,
                        into: &results,
                        seenPaths: &seenPaths
                    )
                }
            }
        }
    }

    /// Reads basic metadata for an `.app` bundle without calculating sizes.
    public static func readAppSignature(at appURL: URL) -> AppSignature {
        let bundle = Bundle(url: appURL)
        let info = bundle?.infoDictionary
        let displayName = (info?["CFBundleDisplayName"] as? String)
            ?? (info?["CFBundleName"] as? String)
            ?? appURL.deletingPathExtension().lastPathComponent
        let bundleID = bundle?.bundleIdentifier ?? (info?["CFBundleIdentifier"] as? String)
        let executableName = info?["CFBundleExecutable"] as? String
        return AppSignature(name: displayName, bundleIdentifier: bundleID, executableName: executableName)
    }

    /// Performs a full parallel scan of installed user applications and their associated service files.
    public static func scanApplications() async -> [AppItem] {
        let appURLs = discoverInstalledAppURLs(includeSystemApps: false)
        let runningBundleIDs = Set(
            NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        )
        let runningURLs = Set(
            NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.standardizedFileURL.path }
        )

        // Pre-index all library entries once to avoid redundant filesystem enumeration per app.
        let indexedEntries = indexLibraryEntries(locations: standardLibraryLocations())

        return await withTaskGroup(of: AppItem?.self) { group in
            for appURL in appURLs {
                group.addTask {
                    buildAppItem(
                        at: appURL,
                        indexedEntries: indexedEntries,
                        runningBundleIDs: runningBundleIDs,
                        runningURLs: runningURLs
                    )
                }
            }

            var items: [AppItem] = []
            for await item in group {
                if let item {
                    items.append(item)
                }
            }
            return items.sorted { $0.totalSize > $1.totalSize }
        }
    }

    private struct IndexedLibraryEntry: Sendable {
        let url: URL
        let name: String
        let category: RelatedFileCategory
    }

    private static func indexLibraryEntries(locations: [LibraryLocation]) -> [IndexedLibraryEntry] {
        let fm = FileManager.default
        var entries: [IndexedLibraryEntry] = []
        var seen = Set<String>()

        for location in locations {
            guard let contents = try? fm.contentsOfDirectory(
                at: location.url,
                includingPropertiesForKeys: nil,
                options: []
            ) else {
                continue
            }
            for itemURL in contents {
                let path = itemURL.standardizedFileURL.path
                guard !seen.contains(path) else { continue }
                seen.insert(path)
                entries.append(
                    IndexedLibraryEntry(
                        url: itemURL,
                        name: itemURL.lastPathComponent,
                        category: location.category
                    )
                )
            }
        }
        return entries
    }

    private static func buildAppItem(
        at appURL: URL,
        indexedEntries: [IndexedLibraryEntry],
        runningBundleIDs: Set<String>,
        runningURLs: Set<String>
    ) -> AppItem? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: appURL.path) else { return nil }

        let signature = readAppSignature(at: appURL)
        let bundle = Bundle(url: appURL)
        let info = bundle?.infoDictionary
        let shortVersion = info?["CFBundleShortVersionString"] as? String
        let buildVersion = info?["CFBundleVersion"] as? String
        let version = shortVersion ?? buildVersion ?? "未知版本"

        let rv = try? appURL.resourceValues(forKeys: [.contentModificationDateKey, .contentAccessDateKey])
        let lastDate = rv?.contentAccessDate ?? rv?.contentModificationDate

        let bundleSize = FileSizeCalculator.sizeOfItem(at: appURL)
        let isRunning: Bool = {
            if runningURLs.contains(appURL.standardizedFileURL.path) {
                return true
            }
            if let bid = signature.bundleIdentifier, runningBundleIDs.contains(bid) {
                return true
            }
            return false
        }()
        let isSystem = appURL.path.hasPrefix("/System/")

        var relatedFiles: [RelatedFile] = [
            RelatedFile(url: appURL, category: .application, size: bundleSize, isSelected: true)
        ]

        for entry in indexedEntries {
            if AppMatcher.matches(itemName: entry.name, app: signature) {
                let size = FileSizeCalculator.sizeOfItem(at: entry.url)
                relatedFiles.append(
                    RelatedFile(url: entry.url, category: entry.category, size: size, isSelected: true)
                )
            }
        }

        relatedFiles.sort { lhs, rhs in
            if lhs.category.sortOrder != rhs.category.sortOrder {
                return lhs.category.sortOrder < rhs.category.sortOrder
            }
            return lhs.size > rhs.size
        }

        return AppItem(
            name: signature.name,
            bundleIdentifier: signature.bundleIdentifier,
            executableName: signature.executableName,
            version: version,
            url: appURL,
            bundleSize: bundleSize,
            relatedFiles: relatedFiles,
            lastModifiedDate: lastDate,
            isRunning: isRunning,
            isSystemApp: isSystem
        )
    }
}
