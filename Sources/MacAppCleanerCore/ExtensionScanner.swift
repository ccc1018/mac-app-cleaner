import Foundation

public enum ExtensionScanner {
    public static func scanExtensions() async -> [ExtensionItem] {
        await Task.detached(priority: .userInitiated) {
            let homeLib = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
            let sysLib = URL(fileURLWithPath: "/Library")

            let targets: [(URL, ExtensionCategory, Bool)] = [
                (homeLib.appendingPathComponent("PreferencePanes"), .preferencePane, false),
                (sysLib.appendingPathComponent("PreferencePanes"), .preferencePane, true),
                (homeLib.appendingPathComponent("Screen Savers"), .screenSaver, false),
                (sysLib.appendingPathComponent("Screen Savers"), .screenSaver, true),
                (homeLib.appendingPathComponent("QuickLook"), .quickLook, false),
                (sysLib.appendingPathComponent("QuickLook"), .quickLook, true),
                (homeLib.appendingPathComponent("Audio/Plug-Ins/Components"), .audioPlugin, false),
                (sysLib.appendingPathComponent("Audio/Plug-Ins/Components"), .audioPlugin, true),
                (homeLib.appendingPathComponent("Audio/Plug-Ins/VST"), .audioPlugin, false),
                (sysLib.appendingPathComponent("Audio/Plug-Ins/VST"), .audioPlugin, true),
                (homeLib.appendingPathComponent("Audio/Plug-Ins/VST3"), .audioPlugin, false),
                (sysLib.appendingPathComponent("Audio/Plug-Ins/VST3"), .audioPlugin, true),
                (homeLib.appendingPathComponent("Internet Plug-Ins"), .internetPlugin, false),
                (sysLib.appendingPathComponent("Internet Plug-Ins"), .internetPlugin, true),
                (homeLib.appendingPathComponent("Spotlight"), .spotlight, false),
                (sysLib.appendingPathComponent("Spotlight"), .spotlight, true),
                (homeLib.appendingPathComponent("Services"), .service, false)
            ]

            let fm = FileManager.default
            var items: [ExtensionItem] = []
            var seen = Set<String>()

            for (dirURL, category, isSystemScope) in targets {
                guard let contents = try? fm.contentsOfDirectory(
                    at: dirURL,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                ) else {
                    continue
                }

                for entry in contents {
                    let path = entry.standardizedFileURL.path
                    guard !seen.contains(path) else { continue }
                    seen.insert(path)

                    let bundle = Bundle(url: entry)
                    let info = bundle?.infoDictionary
                    let name = (info?["CFBundleDisplayName"] as? String)
                        ?? (info?["CFBundleName"] as? String)
                        ?? entry.deletingPathExtension().lastPathComponent
                    let bundleID = bundle?.bundleIdentifier ?? (info?["CFBundleIdentifier"] as? String)
                    let size = FileSizeCalculator.sizeOfItem(at: entry)

                    items.append(
                        ExtensionItem(
                            name: name,
                            url: entry,
                            category: category,
                            size: size,
                            bundleIdentifier: bundleID,
                            isSystemScope: isSystemScope
                        )
                    )
                }
            }

            return items.sorted { $0.size > $1.size }
        }.value
    }
}
