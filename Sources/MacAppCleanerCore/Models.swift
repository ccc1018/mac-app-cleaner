import Foundation

public enum SidebarSection: String, CaseIterable, Identifiable, Sendable {
    case applications = "应用程序"
    case leftovers = "残留文件"
    case startup = "启动项"
    case extensions = "扩展插件"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .applications: return "square.grid.2x2"
        case .leftovers: return "trash.slash"
        case .startup: return "bolt.circle"
        case .extensions: return "puzzlepiece.extension"
        }
    }

    public var subtitle: String {
        switch self {
        case .applications: return "完全卸载或重置应用"
        case .leftovers: return "清理已删应用的遗留数据"
        case .startup: return "管理开机自启与后台代理"
        case .extensions: return "管理系统插件与偏好面板"
        }
    }
}

public enum RelatedFileCategory: String, CaseIterable, Identifiable, Sendable, Hashable {
    case application = "应用程序本体"
    case caches = "缓存文件"
    case applicationSupport = "应用支持"
    case preferences = "偏好设置"
    case containers = "沙盒容器"
    case groupContainers = "共享容器"
    case logs = "日志与报告"
    case savedState = "保存的状态"
    case launchAgents = "启动代理"
    case httpStorages = "网络存储"
    case webKit = "WebKit 数据"
    case cookies = "Cookies"
    case scripts = "应用脚本"
    case other = "其他相关"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .application: return "app.fill"
        case .caches: return "internaldrive"
        case .applicationSupport: return "folder.fill"
        case .preferences: return "slider.horizontal.3"
        case .containers, .groupContainers: return "shippingbox.fill"
        case .logs: return "doc.text.fill"
        case .savedState: return "clock.arrow.circlepath"
        case .launchAgents: return "bolt.fill"
        case .httpStorages, .webKit, .cookies: return "globe"
        case .scripts: return "applescript"
        case .other: return "doc.fill"
        }
    }

    public var sortOrder: Int {
        switch self {
        case .application: return 0
        case .applicationSupport: return 1
        case .caches: return 2
        case .containers: return 3
        case .groupContainers: return 4
        case .preferences: return 5
        case .launchAgents: return 6
        case .savedState: return 7
        case .httpStorages: return 8
        case .webKit: return 9
        case .logs: return 10
        case .cookies: return 11
        case .scripts: return 12
        case .other: return 13
        }
    }
}

public struct RelatedFile: Identifiable, Hashable, Sendable {
    public let id: String
    public let url: URL
    public let name: String
    public let category: RelatedFileCategory
    public let size: Int64
    public var isSelected: Bool

    public init(
        url: URL,
        category: RelatedFileCategory,
        size: Int64,
        isSelected: Bool = true
    ) {
        self.id = url.path
        self.url = url
        self.name = url.lastPathComponent
        self.category = category
        self.size = size
        self.isSelected = isSelected
    }
}

public struct AppItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let bundleIdentifier: String?
    public let executableName: String?
    public let version: String
    public let url: URL
    public let bundleSize: Int64
    public var relatedFiles: [RelatedFile]
    public let lastModifiedDate: Date?
    public let isRunning: Bool
    public let isSystemApp: Bool

    public init(
        name: String,
        bundleIdentifier: String?,
        executableName: String?,
        version: String,
        url: URL,
        bundleSize: Int64,
        relatedFiles: [RelatedFile],
        lastModifiedDate: Date?,
        isRunning: Bool,
        isSystemApp: Bool
    ) {
        self.id = url.path
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.executableName = executableName
        self.version = version
        self.url = url
        self.bundleSize = bundleSize
        self.relatedFiles = relatedFiles
        self.lastModifiedDate = lastModifiedDate
        self.isRunning = isRunning
        self.isSystemApp = isSystemApp
    }

    public var totalSize: Int64 {
        relatedFiles.reduce(0) { $0 + $1.size }
    }

    public var serviceFilesSize: Int64 {
        relatedFiles
            .filter { $0.category != .application }
            .reduce(0) { $0 + $1.size }
    }

    public var serviceFilesCount: Int {
        relatedFiles.filter { $0.category != .application }.count
    }

    public var selectedSize: Int64 {
        relatedFiles.filter(\.isSelected).reduce(0) { $0 + $1.size }
    }

    public var selectedFiles: [RelatedFile] {
        relatedFiles.filter(\.isSelected)
    }
}

public struct LeftoverGroup: Identifiable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    public let identifierKey: String
    public var files: [RelatedFile]

    public init(
        displayName: String,
        identifierKey: String,
        files: [RelatedFile]
    ) {
        self.id = identifierKey
        self.displayName = displayName
        self.identifierKey = identifierKey
        self.files = files
    }

    public var totalSize: Int64 {
        files.reduce(0) { $0 + $1.size }
    }

    public var selectedSize: Int64 {
        files.filter(\.isSelected).reduce(0) { $0 + $1.size }
    }

    public var isAllSelected: Bool {
        !files.isEmpty && files.allSatisfy(\.isSelected)
    }

    public var isPartiallySelected: Bool {
        let selectedCount = files.filter(\.isSelected).count
        return selectedCount > 0 && selectedCount < files.count
    }
}

public enum StartupScope: String, CaseIterable, Identifiable, Sendable {
    case userAgent = "用户启动代理"
    case globalAgent = "系统启动代理"
    case globalDaemon = "系统守护进程"

    public var id: String { rawValue }

    public var requiresAdmin: Bool {
        switch self {
        case .userAgent: return false
        case .globalAgent, .globalDaemon: return true
        }
    }
}

public struct StartupItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let displayName: String
    public let url: URL
    public let scope: StartupScope
    public let programPath: String?
    public var isEnabled: Bool
    public let runAtLoad: Bool
    public let size: Int64

    public init(
        label: String,
        displayName: String,
        url: URL,
        scope: StartupScope,
        programPath: String?,
        isEnabled: Bool,
        runAtLoad: Bool,
        size: Int64
    ) {
        self.id = url.path
        self.label = label
        self.displayName = displayName
        self.url = url
        self.scope = scope
        self.programPath = programPath
        self.isEnabled = isEnabled
        self.runAtLoad = runAtLoad
        self.size = size
    }
}

public enum ExtensionCategory: String, CaseIterable, Identifiable, Sendable {
    case preferencePane = "偏好设置面板"
    case screenSaver = "屏幕保护程序"
    case quickLook = "快速查看插件"
    case audioPlugin = "音频插件"
    case internetPlugin = "互联网插件"
    case spotlight = "Spotlight 导入器"
    case service = "系统服务"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .preferencePane: return "gearshape.fill"
        case .screenSaver: return "sparkles.tv"
        case .quickLook: return "eye.fill"
        case .audioPlugin: return "waveform"
        case .internetPlugin: return "globe"
        case .spotlight: return "magnifyingglass"
        case .service: return "wrench.and.screwdriver.fill"
        }
    }
}

public struct ExtensionItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let url: URL
    public let category: ExtensionCategory
    public let size: Int64
    public let bundleIdentifier: String?
    public let isSystemScope: Bool
    public var isSelected: Bool

    public init(
        name: String,
        url: URL,
        category: ExtensionCategory,
        size: Int64,
        bundleIdentifier: String?,
        isSystemScope: Bool,
        isSelected: Bool = false
    ) {
        self.id = url.path
        self.name = name
        self.url = url
        self.category = category
        self.size = size
        self.bundleIdentifier = bundleIdentifier
        self.isSystemScope = isSystemScope
        self.isSelected = isSelected
    }
}

public struct RemovalFailure: Identifiable, Sendable {
    public let id: String
    public let url: URL
    public let reason: String

    public init(url: URL, reason: String) {
        self.id = url.path
        self.url = url
        self.reason = reason
    }
}

public struct CleaningSummary: Sendable {
    public let removedCount: Int
    public let freedBytes: Int64
    public let failures: [RemovalFailure]

    public init(removedCount: Int, freedBytes: Int64, failures: [RemovalFailure]) {
        self.removedCount = removedCount
        self.freedBytes = freedBytes
        self.failures = failures
    }
}

public enum ByteFormat {
    public static func string(from bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: max(0, bytes))
    }
}
