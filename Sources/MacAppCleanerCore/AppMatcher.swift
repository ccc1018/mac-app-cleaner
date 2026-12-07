import Foundation

public struct AppSignature: Sendable, Hashable {
    public let name: String
    public let bundleIdentifier: String?
    public let executableName: String?

    public init(name: String, bundleIdentifier: String?, executableName: String? = nil) {
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.executableName = executableName
    }
}

public enum AppMatcher {
    /// Generic tokens that must never be used alone for fuzzy name matching.
    private static let genericTokens: Set<String> = [
        "app", "application", "mac", "macos", "helper", "launcher", "agent",
        "daemon", "service", "client", "server", "player", "viewer", "editor",
        "pro", "plus", "lite", "free", "studio", "desktop", "tool", "tools",
        "utility", "utilities", "manager", "cleaner", "updater", "installer",
        "uninstaller", "monitor", "sync", "cloud", "drive", "mail", "notes",
        "chat", "music", "video", "photo", "photos", "browser", "reader",
        "writer", "home", "work", "office", "system", "apple", "google",
        "microsoft", "adobe", "jetbrains", "core", "common", "shared", "data",
        "cache", "caches", "config", "settings", "preferences", "logs", "log",
        "temp", "tmp", "default", "local", "user", "users", "library"
    ]

    /// System / Apple / runtime entries that must never be flagged as leftovers.
    private static let protectedExactNames: Set<String> = [
        "apple", "addressbook", "animoji", "appstore", "assistant",
        "audiocomponentregistrar", "biomes", "bluetooth", "caches",
        "calendars", "callhistorydb", "callhistorytransactions",
        "clouddocs", "cloudkit", "com.apple.sharedfilelist",
        "com.apple.tcc", "contacts", "coredata", "coreduet",
        "crashreporter", "dfr", "differentialprivacy", "diskimages",
        "dock", "facetime", "fileprovider", "finder", "fontcollections",
        "geoservices", "group containers", "homekit", "icloud",
        "icdd", "identityservices", "imessage", "intelligenceplatform",
        "keychains", "knowledge", "launchservices", "mail", "maps",
        "mediaanalysis", "messages", "metadata", "mobilesync",
        "networkserviceproxy", "notes", "notifications", "passkit",
        "people", "photos", "podcasts", "preferences", "preview",
        "printcenter", "privatecloudcompute", "quicklook", "reminders",
        "safari", "screensavers", "searchparty", "security", "siri",
        "siritts", "spotlight", "stickers", "suggestions", "syncservices",
        "system", "systempreferences", "textedit", "tips", "translation",
        "trial", "tv", "ubiquity", "voicecontrol", "voicememos", "weather",
        "webkit", "windowserver", "workflow",
        // Common developer / OS-level folders not tied to a single .app
        "xcode", "developer", "instruments", "simulators", "swiftpm",
        "homebrew", "pip", "npm", "yarn", "pnpm", "cargo", "rustup",
        "go", "node", "python", "ruby", "java", "maven", "gradle",
        "docker", "colima", "orbstack", "vagrant", "virtualbox",
        "mozilla", "firefox", "google", "microsoft", "adobe", "jetbrains",
        "cef", "chromium", "electron", "crashpad", "sentry", "sparkle",
        "globalpreferences", ".globalpreferences", "pbs", "loginwindow",
        "mobilemeaccounts", "symbolichotkeys", "universalaccess",
        "hitoolbox", "windowmanager", "spaces", "dock", "controlcenter"
    ]

    /// Normalizes a name or identifier for comparison.
    public static func normalize(_ value: String) -> String {
        value
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Strips common file extensions like `.plist`, `.savedState`, `.log`, `.binarycookies`, `.cache`.
    public static func stripKnownSuffixes(_ filename: String) -> String {
        let lower = normalize(filename)
        let suffixes = [
            ".savedstate",
            ".binarycookies",
            ".plist.lockfile",
            ".plist",
            ".lockfile",
            ".cache",
            ".log",
            ".app",
            ".helper",
            ".agent",
            ".daemon"
        ]
        var result = lower
        for suffix in suffixes {
            if result.hasSuffix(suffix) {
                result = String(result.dropLast(suffix.count))
            }
        }
        return result
    }

    /// Strips Apple Team ID prefix from Group Containers, e.g. `UBF8T346G9.com.microsoft.teams` -> `com.microsoft.teams`.
    public static func stripTeamIDPrefix(_ name: String) -> String {
        let parts = name.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return name }
        let prefix = String(parts[0])
        // Apple Team IDs are 10 uppercase alphanumeric characters (or `group`)
        if prefix.count == 10, prefix.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) {
            return String(parts[1])
        }
        if prefix.lowercased() == "group" {
            return String(parts[1])
        }
        return name
    }

    /// Returns true if the library item clearly belongs to the given application.
    public static func matches(itemName: String, app: AppSignature) -> Bool {
        let rawStripped = stripKnownSuffixes(itemName)
        let teamStripped = stripKnownSuffixes(stripTeamIDPrefix(itemName))
        let candidates = Set([rawStripped, teamStripped])

        // Never match Apple system files to third-party apps
        if let bundleID = app.bundleIdentifier?.lowercased(), !bundleID.hasPrefix("com.apple.") {
            if candidates.contains(where: { $0.hasPrefix("com.apple.") || $0.hasPrefix("group.com.apple.") }) {
                return false
            }
        }

        // 1. Exact or prefix match on Bundle Identifier (highest confidence)
        if let rawBundleID = app.bundleIdentifier, !rawBundleID.isEmpty {
            let bundleID = normalize(rawBundleID)
            for candidate in candidates {
                if candidate == bundleID {
                    return true
                }
                // e.g. com.company.app.helper, com.company.app.shipit, com.company.app.LSSharedFileList
                if candidate.hasPrefix(bundleID + ".") || candidate.hasPrefix(bundleID + "-") || candidate.hasPrefix(bundleID + "_") {
                    return true
                }
                // Group containers like group.com.company.app
                if candidate == "group." + bundleID || candidate.hasPrefix("group." + bundleID + ".") {
                    return true
                }
            }
        }

        // 2. Match on App Name or Executable Name (carefully guarded against short/generic names)
        var nameTokens: [String] = []
        let appNameNorm = normalize(app.name)
        nameTokens.append(appNameNorm)
        let compactAppName = appNameNorm.replacingOccurrences(of: " ", with: "")
        if compactAppName != appNameNorm {
            nameTokens.append(compactAppName)
        }
        if let exec = app.executableName {
            let execNorm = normalize(exec)
            if !execNorm.isEmpty {
                nameTokens.append(execNorm)
            }
        }

        for token in Set(nameTokens) {
            guard token.count >= 4, !genericTokens.contains(token) else {
                continue
            }
            for candidate in candidates {
                if candidate == token {
                    return true
                }
                // Reverse-DNS ending with `.token` (e.g. `com.vendor.telegram` matches `telegram`)
                if candidate.hasSuffix("." + token) {
                    return true
                }
                // Folder like `Telegram Desktop` or `Telegram-Helper`
                if candidate.hasPrefix(token + " ") || candidate.hasPrefix(token + "-") || candidate.hasPrefix(token + "_") {
                    return true
                }
            }
        }

        return false
    }

    /// Returns true if the filename/folder is an Apple/macOS system or protected entry that should not be flagged as a leftover.
    public static func isProtectedSystemItem(_ itemName: String) -> Bool {
        let lower = normalize(itemName)
        let stripped = stripKnownSuffixes(itemName)
        let teamStripped = stripKnownSuffixes(stripTeamIDPrefix(itemName))

        if lower.hasPrefix(".") {
            return true
        }
        if lower.hasPrefix("com.apple.") || stripped.hasPrefix("com.apple.") || teamStripped.hasPrefix("com.apple.") {
            return true
        }
        if lower.hasPrefix("group.com.apple.") || lower.hasPrefix("systemgroup.com.apple.") {
            return true
        }
        if lower.hasPrefix("apple") && (lower == "apple" || lower.hasPrefix("apple.") || lower.hasPrefix("apple ")) {
            return true
        }
        if protectedExactNames.contains(lower) || protectedExactNames.contains(stripped) || protectedExactNames.contains(teamStripped) {
            return true
        }
        // Ignore macOS ByHost / UUID-only / numeric-only system caches
        if UUID(uuidString: stripped) != nil {
            return true
        }
        if stripped.count <= 2 {
            return true
        }
        return false
    }

    /// Derives a clean grouping key and display name for a leftover item.
    public static func leftoverGroupInfo(for itemName: String) -> (key: String, displayName: String) {
        let cleaned = stripKnownSuffixes(stripTeamIDPrefix(itemName))
        let parts = cleaned.split(separator: ".").map(String.init)
        if parts.count >= 3, ["com", "org", "net", "io", "app", "dev", "co", "me", "cn", "jp", "de", "uk"].contains(parts[0]) {
            // e.g. com.spotify.client.helper -> key: com.spotify.client, display: Spotify Client
            let baseParts = Array(parts.prefix(3))
            let key = baseParts.joined(separator: ".")
            let namePart = baseParts.last ?? cleaned
            return (key, prettifyName(namePart))
        }
        return (cleaned, prettifyName(cleaned))
    }

    private static func prettifyName(_ raw: String) -> String {
        let spaced = raw
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
        return spaced
            .split(separator: " ")
            .map { word in
                guard let first = word.first else { return "" }
                return first.uppercased() + word.dropFirst()
            }
            .joined(separator: " ")
    }
}
