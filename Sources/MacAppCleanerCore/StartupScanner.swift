import Foundation

public enum StartupScanner {
    public static func scanStartupItems() async -> [StartupItem] {
        await Task.detached(priority: .userInitiated) {
            let home = FileManager.default.homeDirectoryForCurrentUser
            let directories: [(URL, StartupScope)] = [
                (home.appendingPathComponent("Library/LaunchAgents"), .userAgent),
                (URL(fileURLWithPath: "/Library/LaunchAgents"), .globalAgent),
                (URL(fileURLWithPath: "/Library/LaunchDaemons"), .globalDaemon)
            ]

            let fm = FileManager.default
            var items: [StartupItem] = []

            for (dirURL, scope) in directories {
                guard let contents = try? fm.contentsOfDirectory(
                    at: dirURL,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                ) else {
                    continue
                }

                for fileURL in contents where fileURL.pathExtension.lowercased() == "plist" {
                    if let item = parseStartupPlist(at: fileURL, scope: scope) {
                        items.append(item)
                    }
                }
            }

            return items.sorted { lhs, rhs in
                if lhs.isEnabled != rhs.isEnabled {
                    return lhs.isEnabled && !rhs.isEnabled
                }
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }
        }.value
    }

    public static func parseStartupPlist(at url: URL, scope: StartupScope) -> StartupItem? {
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            let fallbackName = url.deletingPathExtension().lastPathComponent
            return StartupItem(
                label: fallbackName,
                displayName: fallbackName,
                url: url,
                scope: scope,
                programPath: nil,
                isEnabled: true,
                runAtLoad: false,
                size: FileSizeCalculator.sizeOfItem(at: url)
            )
        }

        let label = (plist["Label"] as? String) ?? url.deletingPathExtension().lastPathComponent
        let program: String? = {
            if let p = plist["Program"] as? String {
                return p
            }
            if let args = plist["ProgramArguments"] as? [String], let first = args.first {
                return first
            }
            return nil
        }()

        let disabled = (plist["Disabled"] as? Bool) ?? false
        let runAtLoad = (plist["RunAtLoad"] as? Bool) ?? false
        let displayName = AppMatcher.leftoverGroupInfo(for: label).displayName
        let size = FileSizeCalculator.sizeOfItem(at: url)

        return StartupItem(
            label: label,
            displayName: displayName.isEmpty ? label : displayName,
            url: url,
            scope: scope,
            programPath: program,
            isEnabled: !disabled,
            runAtLoad: runAtLoad,
            size: size
        )
    }
}
