import Foundation

public enum LeftoverScanner {
    /// Directories safe to inspect for orphaned third-party app leftovers.
    private static func leftoverLocations(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) -> [LibraryLocation] {
        let userLib = homeDirectory.appendingPathComponent("Library")
        return [
            LibraryLocation(url: userLib.appendingPathComponent("Application Support"), category: .applicationSupport),
            LibraryLocation(url: userLib.appendingPathComponent("Caches"), category: .caches),
            LibraryLocation(url: userLib.appendingPathComponent("Preferences"), category: .preferences),
            LibraryLocation(url: userLib.appendingPathComponent("Containers"), category: .containers),
            LibraryLocation(url: userLib.appendingPathComponent("Saved Application State"), category: .savedState),
            LibraryLocation(url: userLib.appendingPathComponent("HTTPStorages"), category: .httpStorages),
            LibraryLocation(url: userLib.appendingPathComponent("WebKit"), category: .webKit),
            LibraryLocation(url: userLib.appendingPathComponent("Logs"), category: .logs)
        ]
    }

    /// Scans user Library directories for orphaned files belonging to apps that are no longer installed.
    public static func scanLeftovers() async -> [LeftoverGroup] {
        // Include all installed apps (user + system + CoreServices) so we don't flag active apps as leftovers.
        let installedURLs = AppScanner.discoverInstalledAppURLs(includeSystemApps: true)
        let installedSignatures = installedURLs.map { AppScanner.readAppSignature(at: $0) }

        return await Task.detached(priority: .userInitiated) {
            findLeftovers(
                locations: leftoverLocations(),
                installedSignatures: installedSignatures
            )
        }.value
    }

    /// Core testable leftover detection logic.
    public static func findLeftovers(
        locations: [LibraryLocation],
        installedSignatures: [AppSignature]
    ) -> [LeftoverGroup] {
        let fm = FileManager.default
        var grouped: [String: (displayName: String, files: [RelatedFile])] = [:]

        for location in locations {
            guard let contents = try? fm.contentsOfDirectory(
                at: location.url,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            for itemURL in contents {
                let name = itemURL.lastPathComponent
                if AppMatcher.isProtectedSystemItem(name) {
                    continue
                }

                // Skip if it matches any currently installed application.
                if installedSignatures.contains(where: { AppMatcher.matches(itemName: name, app: $0) }) {
                    continue
                }

                // Also skip preferences that don't look like reverse-DNS bundle IDs to minimize false positives.
                if location.category == .preferences {
                    let stripped = AppMatcher.stripKnownSuffixes(name)
                    if !stripped.contains(".") {
                        continue
                    }
                }

                let size = FileSizeCalculator.sizeOfItem(at: itemURL)
                let file = RelatedFile(
                    url: itemURL,
                    category: location.category,
                    size: size,
                    isSelected: false
                )

                let info = AppMatcher.leftoverGroupInfo(for: name)
                if var existing = grouped[info.key] {
                    existing.files.append(file)
                    grouped[info.key] = existing
                } else {
                    grouped[info.key] = (displayName: info.displayName, files: [file])
                }
            }
        }

        return grouped
            .map { key, value in
                let sortedFiles = value.files.sorted { $0.size > $1.size }
                return LeftoverGroup(
                    displayName: value.displayName,
                    identifierKey: key,
                    files: sortedFiles
                )
            }
            .sorted { $0.totalSize > $1.totalSize }
    }
}
