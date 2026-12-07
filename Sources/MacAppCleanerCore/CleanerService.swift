import Foundation
import AppKit

public enum CleanerService {
    /// Safely moves the given files to the user's Trash.
    /// Attempts direct `FileManager.trashItem` first; falls back to a single administrator prompt for root-owned items.
    public static func moveToTrash(files: [RelatedFile], allowElevation: Bool = true) async -> CleaningSummary {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            var removedCount = 0
            var freedBytes: Int64 = 0
            var needsElevation: [RelatedFile] = []
            var failures: [RemovalFailure] = []

            for file in files {
                guard fm.fileExists(atPath: file.url.path) else {
                    continue
                }

                do {
                    try fm.trashItem(at: file.url, resultingItemURL: nil)
                    removedCount += 1
                    freedBytes += file.size
                } catch {
                    let nsError = error as NSError
                    let isPermissionError = nsError.code == NSFileWriteNoPermissionError
                        || nsError.code == NSFileReadNoPermissionError
                        || nsError.code == 513
                        || (nsError.domain == NSPOSIXErrorDomain && (nsError.code == Int(EACCES) || nsError.code == Int(EPERM)))

                    if allowElevation && isPermissionError {
                        needsElevation.append(file)
                    } else {
                        failures.append(RemovalFailure(url: file.url, reason: error.localizedDescription))
                    }
                }
            }

            if !needsElevation.isEmpty {
                let elevatedResult = moveToTrashWithAdminPrivileges(files: needsElevation)
                removedCount += elevatedResult.removedCount
                freedBytes += elevatedResult.freedBytes
                failures.append(contentsOf: elevatedResult.failures)
            }

            return CleaningSummary(
                removedCount: removedCount,
                freedBytes: freedBytes,
                failures: failures
            )
        }.value
    }

    /// Moves root-owned items into `~/.Trash` via a single native macOS administrator authentication prompt.
    private static func moveToTrashWithAdminPrivileges(files: [RelatedFile]) -> CleaningSummary {
        let trashDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").path
        let timestamp = Int(Date().timeIntervalSince1970)

        var commands: [String] = []
        for (index, file) in files.enumerated() {
            let src = shellQuote(file.url.path)
            let baseName = file.url.lastPathComponent
            let destPath = "\(trashDir)/\(baseName)"
            let fallbackPath = "\(trashDir)/\(baseName)_\(timestamp)_\(index)"
            let dest = shellQuote(destPath)
            let fallback = shellQuote(fallbackPath)
            commands.append("if [ -e \(dest) ]; then mv \(src) \(fallback); else mv \(src) \(dest); fi")
        }

        let joinedCommand = commands.joined(separator: " && ")
        let escapedForAppleScript = joinedCommand
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = "do shell script \"\(escapedForAppleScript)\" with administrator privileges"

        let result = runProcess(executable: "/usr/bin/osascript", arguments: ["-e", script])
        if result.exitCode == 0 {
            let total = files.reduce(Int64(0)) { $0 + $1.size }
            return CleaningSummary(removedCount: files.count, freedBytes: total, failures: [])
        } else {
            let reason = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            let message = reason.isEmpty ? "管理员权限验证已取消或失败" : reason
            let failures = files.map { RemovalFailure(url: $0.url, reason: message) }
            return CleaningSummary(removedCount: 0, freedBytes: 0, failures: failures)
        }
    }

    /// Attempts to gracefully quit a running application before uninstalling or resetting it.
    @MainActor
    public static func terminateRunningApp(bundleIdentifier: String?, bundleURL: URL) async -> Bool {
        let matches = NSWorkspace.shared.runningApplications.filter { app in
            if let url = app.bundleURL?.standardizedFileURL, url == bundleURL.standardizedFileURL {
                return true
            }
            if let bid = bundleIdentifier, app.bundleIdentifier == bid {
                return true
            }
            return false
        }

        guard !matches.isEmpty else { return true }

        for app in matches {
            app.terminate()
        }

        // Wait up to 2.5 seconds for graceful termination.
        for _ in 0..<10 {
            try? await Task.sleep(nanoseconds: 250_000_000)
            if matches.allSatisfy(\.isTerminated) {
                return true
            }
        }

        // Force terminate if still alive.
        for app in matches where !app.isTerminated {
            app.forceTerminate()
        }
        try? await Task.sleep(nanoseconds: 300_000_000)
        return matches.allSatisfy(\.isTerminated)
    }

    /// Enables or disables a LaunchAgent / LaunchDaemon plist.
    public static func setStartupItemEnabled(_ item: StartupItem, enabled: Bool) async -> Result<Void, Error> {
        await Task.detached(priority: .userInitiated) {
            let path = item.url.path
            let action = enabled ? "load" : "unload"

            if !item.scope.requiresAdmin {
                let res = runProcess(executable: "/bin/launchctl", arguments: [action, "-w", path])
                // Also update Disabled key in plist for clear state persistence.
                let boolVal = enabled ? "false" : "true"
                _ = runProcess(executable: "/usr/bin/plutil", arguments: ["-replace", "Disabled", "-bool", boolVal, path])
                if res.exitCode == 0 || FileManager.default.isWritableFile(atPath: path) {
                    return .success(())
                }
                let msg = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                return .failure(NSError(domain: "MacAppCleaner", code: Int(res.exitCode), userInfo: [
                    NSLocalizedDescriptionKey: msg.isEmpty ? "无法更改启动项状态" : msg
                ]))
            } else {
                let boolVal = enabled ? "false" : "true"
                let quotedPath = shellQuote(path)
                let cmd = "/bin/launchctl \(action) -w \(quotedPath) || true; /usr/bin/plutil -replace Disabled -bool \(boolVal) \(quotedPath)"
                let escaped = cmd
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                let script = "do shell script \"\(escaped)\" with administrator privileges"
                let res = runProcess(executable: "/usr/bin/osascript", arguments: ["-e", script])
                if res.exitCode == 0 {
                    return .success(())
                }
                let msg = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                return .failure(NSError(domain: "MacAppCleaner", code: Int(res.exitCode), userInfo: [
                    NSLocalizedDescriptionKey: msg.isEmpty ? "需要管理员权限才能修改系统级启动项" : msg
                ]))
            }
        }.value
    }

    /// Reveals a file or bundle in Finder.
    @MainActor
    public static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Opens macOS System Settings to the Full Disk Access pane.
    @MainActor
    public static func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Heuristic check for whether the app has Full Disk Access to scan protected ~/Library directories.
    public static func hasFullDiskAccess() -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let testPaths = [
            home.appendingPathComponent("Library/Safari"),
            home.appendingPathComponent("Library/Mail"),
            home.appendingPathComponent("Library/Application Support/com.apple.TCC")
        ]
        let fm = FileManager.default
        for path in testPaths {
            if fm.fileExists(atPath: path.path) {
                if (try? fm.contentsOfDirectory(atPath: path.path)) != nil {
                    return true
                } else {
                    return false
                }
            }
        }
        return true
    }

    private static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func runProcess(executable: String, arguments: [String]) -> (exitCode: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return (-1, "", error.localizedDescription)
        }

        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let stdout = String(data: outData, encoding: .utf8) ?? ""
        let stderr = String(data: errData, encoding: .utf8) ?? ""
        return (process.terminationStatus, stdout, stderr)
    }
}
