import Foundation
import Testing
@testable import MacAppCleanerCore

@Suite("MacAppCleanerCore Tests")
struct MacAppCleanerCoreTests {

    @Test("Matches bundle IDs, helpers, preferences, and group containers")
    func bundleIDMatching() {
        let app = AppSignature(
            name: "Telegram",
            bundleIdentifier: "ru.keepcoder.Telegram",
            executableName: "Telegram"
        )

        #expect(AppMatcher.matches(itemName: "ru.keepcoder.Telegram.plist", app: app))
        #expect(AppMatcher.matches(itemName: "ru.keepcoder.Telegram.savedState", app: app))
        #expect(AppMatcher.matches(itemName: "ru.keepcoder.Telegram.helper", app: app))
        #expect(AppMatcher.matches(itemName: "group.ru.keepcoder.Telegram", app: app))
        #expect(AppMatcher.matches(itemName: "6N38VWS5BX.ru.keepcoder.Telegram", app: app))
        #expect(AppMatcher.matches(itemName: "Telegram", app: app))
        #expect(AppMatcher.matches(itemName: "Telegram Desktop", app: app))

        // Must not match Apple system files or unrelated apps
        #expect(!AppMatcher.matches(itemName: "com.apple.Safari.plist", app: app))
        #expect(!AppMatcher.matches(itemName: "com.spotify.client", app: app))
    }

    @Test("Does not false-match generic app names")
    func genericNameGuard() {
        let genericApp = AppSignature(
            name: "Notes",
            bundleIdentifier: "com.example.customnotes",
            executableName: "App"
        )

        #expect(!AppMatcher.matches(itemName: "Notes", app: genericApp))
        #expect(!AppMatcher.matches(itemName: "App", app: genericApp))
        #expect(AppMatcher.matches(itemName: "com.example.customnotes.plist", app: genericApp))
    }

    @Test("Protects Apple and system files from leftover detection")
    func protectedSystemItems() {
        #expect(AppMatcher.isProtectedSystemItem("com.apple.Safari.plist"))
        #expect(AppMatcher.isProtectedSystemItem("group.com.apple.notes"))
        #expect(AppMatcher.isProtectedSystemItem("CloudDocs"))
        #expect(AppMatcher.isProtectedSystemItem("CrashReporter"))
        #expect(AppMatcher.isProtectedSystemItem(".DS_Store"))
        #expect(AppMatcher.isProtectedSystemItem("Homebrew"))

        #expect(!AppMatcher.isProtectedSystemItem("com.deletedvendor.oldapp"))
        #expect(!AppMatcher.isProtectedSystemItem("OldDeletedApp"))
    }

    @Test("Detects leftovers in synthetic Library directory without touching installed or system apps")
    func leftoverDetectionInTempDir() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("MacAppCleanerTests-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tempRoot) }

        let cachesDir = tempRoot.appendingPathComponent("Caches")
        let prefsDir = tempRoot.appendingPathComponent("Preferences")
        try fm.createDirectory(at: cachesDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: prefsDir, withIntermediateDirectories: true)

        // Installed app data
        try Data("active".utf8).write(to: cachesDir.appendingPathComponent("com.installed.demo"))
        // Apple system data
        try Data("apple".utf8).write(to: prefsDir.appendingPathComponent("com.apple.finder.plist"))
        // Orphaned leftover data
        try Data("orphan-cache-data".utf8).write(to: cachesDir.appendingPathComponent("com.removed.widget"))
        try Data("orphan-pref".utf8).write(to: prefsDir.appendingPathComponent("com.removed.widget.plist"))

        let installed = [
            AppSignature(name: "Demo", bundleIdentifier: "com.installed.demo")
        ]
        let locations = [
            LibraryLocation(url: cachesDir, category: .caches),
            LibraryLocation(url: prefsDir, category: .preferences)
        ]

        let groups = LeftoverScanner.findLeftovers(locations: locations, installedSignatures: installed)
        #expect(groups.count == 1)
        #expect(groups.first?.identifierKey == "com.removed.widget")
        #expect(groups.first?.files.count == 2)
    }

    @Test("Parses LaunchAgent plist correctly")
    func startupPlistParsing() throws {
        let fm = FileManager.default
        let tempFile = fm.temporaryDirectory.appendingPathComponent("com.example.testagent-\(UUID().uuidString).plist")
        defer { try? fm.removeItem(at: tempFile) }

        let plistDict: [String: Any] = [
            "Label": "com.example.testagent",
            "ProgramArguments": ["/usr/local/bin/testagent", "--daemon"],
            "RunAtLoad": true,
            "Disabled": false
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plistDict, format: .xml, options: 0)
        try data.write(to: tempFile)

        let item = StartupScanner.parseStartupPlist(at: tempFile, scope: .userAgent)
        #expect(item != nil)
        #expect(item?.label == "com.example.testagent")
        #expect(item?.programPath == "/usr/local/bin/testagent")
        #expect(item?.runAtLoad == true)
        #expect(item?.isEnabled == true)
    }
}
