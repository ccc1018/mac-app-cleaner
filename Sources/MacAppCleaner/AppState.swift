import Foundation
import Observation
import SwiftUI
import AppKit
import MacAppCleanerCore

public enum AppSortOption: String, CaseIterable, Identifiable {
    case sizeDesc = "按占用大小"
    case nameAsc = "按名称 A-Z"
    case recentDesc = "按最近使用"

    public var id: String { rawValue }
}

public struct PendingRemoval: Identifiable {
    public let id = UUID()
    public let title: String
    public let subtitle: String
    public let files: [RelatedFile]
    public let runningAppToQuit: AppItem?
    public let section: SidebarSection

    public var totalSize: Int64 {
        files.reduce(0) { $0 + $1.size }
    }
}

public struct ToastMessage: Identifiable, Equatable {
    public let id = UUID()
    public let text: String
    public let isError: Bool
}

@MainActor
@Observable
public final class AppState {
    public var selectedSection: SidebarSection = .applications

    // Applications
    public var apps: [AppItem] = []
    public var selectedAppID: String?
    public var appSearchText: String = ""
    public var appSortOption: AppSortOption = .sizeDesc
    public var isScanningApps: Bool = false

    // Leftovers
    public var leftoverGroups: [LeftoverGroup] = []
    public var leftoverSearchText: String = ""
    public var isScanningLeftovers: Bool = false
    public var hasScannedLeftovers: Bool = false

    // Startup items
    public var startupItems: [StartupItem] = []
    public var startupSearchText: String = ""
    public var startupScopeFilter: StartupScope? = nil
    public var isScanningStartup: Bool = false
    public var hasScannedStartup: Bool = false

    // Extensions
    public var extensionItems: [ExtensionItem] = []
    public var extensionSearchText: String = ""
    public var extensionCategoryFilter: ExtensionCategory? = nil
    public var isScanningExtensions: Bool = false
    public var hasScannedExtensions: Bool = false

    // Global state
    public var hasFullDiskAccess: Bool = true
    public var isOperating: Bool = false
    public var pendingRemoval: PendingRemoval?
    public var toast: ToastMessage?

    public init() {
        self.hasFullDiskAccess = CleanerService.hasFullDiskAccess()
    }

    // MARK: - Computed Properties

    public var filteredApps: [AppItem] {
        let query = appSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered: [AppItem]
        if query.isEmpty {
            filtered = apps
        } else {
            filtered = apps.filter { app in
                app.name.lowercased().contains(query)
                    || (app.bundleIdentifier?.lowercased().contains(query) ?? false)
            }
        }

        switch appSortOption {
        case .sizeDesc:
            return filtered.sorted { $0.totalSize > $1.totalSize }
        case .nameAsc:
            return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .recentDesc:
            return filtered.sorted {
                ($0.lastModifiedDate ?? .distantPast) > ($1.lastModifiedDate ?? .distantPast)
            }
        }
    }

    public var selectedApp: AppItem? {
        guard let id = selectedAppID else { return nil }
        return apps.first(where: { $0.id == id })
    }

    public var totalAppsSize: Int64 {
        apps.reduce(0) { $0 + $1.totalSize }
    }

    public var filteredLeftovers: [LeftoverGroup] {
        let query = leftoverSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return leftoverGroups }
        return leftoverGroups.filter { group in
            group.displayName.lowercased().contains(query)
                || group.identifierKey.lowercased().contains(query)
                || group.files.contains { $0.name.lowercased().contains(query) }
        }
    }

    public var totalLeftoversSize: Int64 {
        leftoverGroups.reduce(0) { $0 + $1.totalSize }
    }

    public var selectedLeftoverFiles: [RelatedFile] {
        leftoverGroups.flatMap { $0.files.filter(\.isSelected) }
    }

    public var filteredStartupItems: [StartupItem] {
        let query = startupSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return startupItems.filter { item in
            if let scope = startupScopeFilter, item.scope != scope {
                return false
            }
            if query.isEmpty { return true }
            return item.displayName.lowercased().contains(query)
                || item.label.lowercased().contains(query)
                || (item.programPath?.lowercased().contains(query) ?? false)
        }
    }

    public var filteredExtensions: [ExtensionItem] {
        let query = extensionSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return extensionItems.filter { item in
            if let cat = extensionCategoryFilter, item.category != cat {
                return false
            }
            if query.isEmpty { return true }
            return item.name.lowercased().contains(query)
                || (item.bundleIdentifier?.lowercased().contains(query) ?? false)
        }
    }

    public var selectedExtensionItems: [ExtensionItem] {
        extensionItems.filter(\.isSelected)
    }

    // MARK: - Scanning

    public func initialLoad() async {
        hasFullDiskAccess = CleanerService.hasFullDiskAccess()
        await scanApplications()
    }

    public func refreshCurrentSection() async {
        hasFullDiskAccess = CleanerService.hasFullDiskAccess()
        switch selectedSection {
        case .applications:
            await scanApplications()
        case .leftovers:
            await scanLeftovers()
        case .startup:
            await scanStartupItems()
        case .extensions:
            await scanExtensions()
        }
    }

    public func ensureSectionLoaded(_ section: SidebarSection) async {
        switch section {
        case .applications:
            if apps.isEmpty && !isScanningApps {
                await scanApplications()
            }
        case .leftovers:
            if !hasScannedLeftovers && !isScanningLeftovers {
                await scanLeftovers()
            }
        case .startup:
            if !hasScannedStartup && !isScanningStartup {
                await scanStartupItems()
            }
        case .extensions:
            if !hasScannedExtensions && !isScanningExtensions {
                await scanExtensions()
            }
        }
    }

    public func scanApplications() async {
        isScanningApps = true
        let scanned = await AppScanner.scanApplications()
        apps = scanned
        if let currentID = selectedAppID, !scanned.contains(where: { $0.id == currentID }) {
            selectedAppID = scanned.first?.id
        } else if selectedAppID == nil {
            selectedAppID = scanned.first?.id
        }
        isScanningApps = false
    }

    public func scanLeftovers() async {
        isScanningLeftovers = true
        leftoverGroups = await LeftoverScanner.scanLeftovers()
        hasScannedLeftovers = true
        isScanningLeftovers = false
    }

    public func scanStartupItems() async {
        isScanningStartup = true
        startupItems = await StartupScanner.scanStartupItems()
        hasScannedStartup = true
        isScanningStartup = false
    }

    public func scanExtensions() async {
        isScanningExtensions = true
        extensionItems = await ExtensionScanner.scanExtensions()
        hasScannedExtensions = true
        isScanningExtensions = false
    }

    // MARK: - Selection Mutations

    public func toggleAppFileSelection(appID: String, fileID: String) {
        guard let appIdx = apps.firstIndex(where: { $0.id == appID }),
              let fileIdx = apps[appIdx].relatedFiles.firstIndex(where: { $0.id == fileID }) else {
            return
        }
        apps[appIdx].relatedFiles[fileIdx].isSelected.toggle()
    }

    public func selectAllAppFiles(appID: String, selected: Bool, includeAppBundle: Bool = true) {
        guard let appIdx = apps.firstIndex(where: { $0.id == appID }) else { return }
        for i in apps[appIdx].relatedFiles.indices {
            if apps[appIdx].relatedFiles[i].category == .application {
                apps[appIdx].relatedFiles[i].isSelected = includeAppBundle && selected
            } else {
                apps[appIdx].relatedFiles[i].isSelected = selected
            }
        }
    }

    public func toggleLeftoverGroupSelection(groupID: String) {
        guard let idx = leftoverGroups.firstIndex(where: { $0.id == groupID }) else { return }
        let newState = !leftoverGroups[idx].isAllSelected
        for i in leftoverGroups[idx].files.indices {
            leftoverGroups[idx].files[i].isSelected = newState
        }
    }

    public func toggleLeftoverFileSelection(groupID: String, fileID: String) {
        guard let gIdx = leftoverGroups.firstIndex(where: { $0.id == groupID }),
              let fIdx = leftoverGroups[gIdx].files.firstIndex(where: { $0.id == fileID }) else {
            return
        }
        leftoverGroups[gIdx].files[fIdx].isSelected.toggle()
    }

    public func selectAllLeftovers(_ selected: Bool) {
        for gIdx in leftoverGroups.indices {
            for fIdx in leftoverGroups[gIdx].files.indices {
                leftoverGroups[gIdx].files[fIdx].isSelected = selected
            }
        }
    }

    public func toggleExtensionSelection(itemID: String) {
        guard let idx = extensionItems.firstIndex(where: { $0.id == itemID }) else { return }
        extensionItems[idx].isSelected.toggle()
    }

    // MARK: - Actions

    public func requestUninstall(app: AppItem) {
        let files = app.selectedFiles
        guard !files.isEmpty else {
            showToast("请至少选择一个要清理的文件", isError: true)
            return
        }
        let includesBundle = files.contains(where: { $0.category == .application })
        let title = includesBundle ? "卸载 \(app.name)" : "清理 \(app.name) 的关联文件"
        let subtitle = includesBundle
            ? "以下应用本体及关联服务文件将安全移至废纸篓，可随时从废纸篓恢复。"
            : "仅清理所选关联文件，应用本体将被保留。"
        pendingRemoval = PendingRemoval(
            title: title,
            subtitle: subtitle,
            files: files,
            runningAppToQuit: app.isRunning ? app : nil,
            section: .applications
        )
    }

    public func requestReset(app: AppItem) {
        let serviceFiles = app.relatedFiles.filter { $0.category != .application }
        guard !serviceFiles.isEmpty else {
            showToast("\(app.name) 没有发现可重置的配置文件或缓存", isError: false)
            return
        }
        pendingRemoval = PendingRemoval(
            title: "重置 \(app.name)",
            subtitle: "将移除该应用的偏好设置、缓存和支持数据（保留应用本体），使其恢复初始安装状态。",
            files: serviceFiles,
            runningAppToQuit: app.isRunning ? app : nil,
            section: .applications
        )
    }

    public func requestCleanLeftovers() {
        let files = selectedLeftoverFiles
        guard !files.isEmpty else { return }
        pendingRemoval = PendingRemoval(
            title: "清理残留文件",
            subtitle: "将把所选的 \(files.count) 项遗留数据移至废纸篓。",
            files: files,
            runningAppToQuit: nil,
            section: .leftovers
        )
    }

    public func requestDeleteStartupItem(_ item: StartupItem) {
        let file = RelatedFile(url: item.url, category: .launchAgents, size: item.size, isSelected: true)
        pendingRemoval = PendingRemoval(
            title: "移除启动项 \(item.displayName)",
            subtitle: "将先尝试禁用该启动代理，然后把对应的 .plist 配置文件移至废纸篓。",
            files: [file],
            runningAppToQuit: nil,
            section: .startup
        )
    }

    public func requestRemoveExtensions() {
        let selected = selectedExtensionItems
        guard !selected.isEmpty else { return }
        let files = selected.map { RelatedFile(url: $0.url, category: .other, size: $0.size, isSelected: true) }
        pendingRemoval = PendingRemoval(
            title: "移除扩展插件",
            subtitle: "将把所选的 \(files.count) 个扩展/插件移至废纸篓。",
            files: files,
            runningAppToQuit: nil,
            section: .extensions
        )
    }

    public func executePendingRemoval() async {
        guard let task = pendingRemoval else { return }
        pendingRemoval = nil
        isOperating = true

        if let runningApp = task.runningAppToQuit {
            _ = await CleanerService.terminateRunningApp(
                bundleIdentifier: runningApp.bundleIdentifier,
                bundleURL: runningApp.url
            )
        }

        // If removing a startup plist, unload it first.
        if task.section == .startup, let firstURL = task.files.first?.url,
           let startupItem = startupItems.first(where: { $0.url == firstURL }), startupItem.isEnabled {
            _ = await CleanerService.setStartupItemEnabled(startupItem, enabled: false)
        }

        let summary = await CleanerService.moveToTrash(files: task.files)
        isOperating = false

        if summary.failures.isEmpty {
            showToast(
                "已移至废纸篓：\(summary.removedCount) 项，释放 \(ByteFormat.string(from: summary.freedBytes))",
                isError: false
            )
        } else if summary.removedCount > 0 {
            showToast(
                "已清理 \(summary.removedCount) 项（释放 \(ByteFormat.string(from: summary.freedBytes))），\(summary.failures.count) 项失败：\(summary.failures.first?.reason ?? "")",
                isError: true
            )
        } else {
            showToast("清理失败：\(summary.failures.first?.reason ?? "权限不足")", isError: true)
        }

        // Refresh the affected section.
        switch task.section {
        case .applications:
            await scanApplications()
            if hasScannedLeftovers {
                await scanLeftovers()
            }
        case .leftovers:
            await scanLeftovers()
        case .startup:
            await scanStartupItems()
        case .extensions:
            await scanExtensions()
        }
    }

    public func toggleStartupItem(_ item: StartupItem, enabled: Bool) async {
        isOperating = true
        let result = await CleanerService.setStartupItemEnabled(item, enabled: enabled)
        isOperating = false

        switch result {
        case .success:
            if let idx = startupItems.firstIndex(where: { $0.id == item.id }) {
                startupItems[idx].isEnabled = enabled
            }
            showToast("\(item.displayName) 已\(enabled ? "启用" : "禁用")", isError: false)
        case .failure(let error):
            showToast("操作失败：\(error.localizedDescription)", isError: true)
        }
    }

    public func showToast(_ text: String, isError: Bool) {
        let message = ToastMessage(text: text, isError: isError)
        toast = message
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if self.toast == message {
                withAnimation(.easeOut(duration: 0.25)) {
                    self.toast = nil
                }
            }
        }
    }
}
