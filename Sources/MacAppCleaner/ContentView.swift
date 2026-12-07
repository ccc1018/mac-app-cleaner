import SwiftUI
import AppKit
import MacAppCleanerCore

struct ContentView: View {
    @Bindable var state: AppState

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 220, ideal: 236, max: 280)
        } detail: {
            ZStack(alignment: .bottom) {
                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let toast = state.toast {
                    toastBanner(toast)
                        .padding(.bottom, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: state.toast)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await state.refreshCurrentSection() }
                } label: {
                    Label("重新扫描", systemImage: "arrow.clockwise")
                }
                .disabled(isCurrentSectionLoading || state.isOperating)
                .help("重新扫描当前模块 (⌘R)")
            }
        }
        .task {
            await state.initialLoad()
        }
        .onChange(of: state.selectedSection) { _, newSection in
            Task { await state.ensureSectionLoaded(newSection) }
        }
        .sheet(item: $state.pendingRemoval) { task in
            RemovalConfirmationSheet(
                task: task,
                onCancel: { state.pendingRemoval = nil },
                onConfirm: {
                    Task { await state.executePendingRemoval() }
                }
            )
        }
    }

    private var isCurrentSectionLoading: Bool {
        switch state.selectedSection {
        case .applications: return state.isScanningApps
        case .leftovers: return state.isScanningLeftovers
        case .startup: return state.isScanningStartup
        case .extensions: return state.isScanningExtensions
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            // App header
            HStack(spacing: 10) {
                if let icon = NSApplication.shared.applicationIconImage {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 38, height: 38)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.accentColor, Color.accentColor.opacity(0.7)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 34, height: 34)
                        Image(systemName: "sparkles.rectangle.stack.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mac App Cleaner")
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    Text("自用 Mac 卸载与清理")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 10)

            List(SidebarSection.allCases, selection: $state.selectedSection) { section in
                HStack(spacing: 10) {
                    Image(systemName: section.iconName)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(state.selectedSection == section ? Color.white : Color.accentColor)
                        .frame(width: 20)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(section.rawValue)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                        Text(section.subtitle)
                            .font(.system(size: 10))
                            .foregroundStyle(state.selectedSection == section ? .white.opacity(0.82) : .secondary)
                            .lineLimit(1)
                    }
                    .layoutPriority(1)

                    Spacer(minLength: 4)

                    if let badge = badgeText(for: section) {
                        Text(badge)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .fixedSize()
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(state.selectedSection == section ? Color.white.opacity(0.24) : Color.secondary.opacity(0.14))
                            )
                    }
                }
                .padding(.vertical, 4)
                .tag(section)
            }
            .listStyle(.sidebar)

            // Full Disk Access hint card
            if !state.hasFullDiskAccess {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.shield.fill")
                            .foregroundStyle(.orange)
                        Text("建议开启完全磁盘访问")
                            .font(.caption.weight(.semibold))
                    }
                    Text("授予权限后可深度扫描 ~/Library/Containers 等受保护目录。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Button("前往系统设置") {
                        CleanerService.openFullDiskAccessSettings()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.orange.opacity(0.1))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.25), lineWidth: 1)
                )
                .padding(10)
            }
        }
    }

    private func badgeText(for section: SidebarSection) -> String? {
        switch section {
        case .applications:
            return state.apps.isEmpty ? nil : "\(state.apps.count)"
        case .leftovers:
            return state.hasScannedLeftovers ? "\(state.leftoverGroups.count)" : nil
        case .startup:
            return state.hasScannedStartup ? "\(state.startupItems.count)" : nil
        case .extensions:
            return state.hasScannedExtensions ? "\(state.extensionItems.count)" : nil
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch state.selectedSection {
        case .applications:
            ApplicationsView(state: state)
        case .leftovers:
            LeftoversView(state: state)
        case .startup:
            StartupView(state: state)
        case .extensions:
            ExtensionsView(state: state)
        }
    }

    private func toastBanner(_ toast: ToastMessage) -> some View {
        HStack(spacing: 8) {
            Image(systemName: toast.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(toast.isError ? .orange : .green)
            Text(toast.text)
                .font(.system(size: 13, weight: .medium))
            Button {
                state.toast = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    }
}

struct RemovalConfirmationSheet: View {
    let task: PendingRemoval
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "trash.circle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(.title3.weight(.semibold))
                    Text(task.subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            if let running = task.runningAppToQuit {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("\(running.name) 当前正在运行，确认后将先自动退出该应用再进行清理。")
                        .font(.caption)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("即将移至废纸篓的项目（\(task.files.count) 项）")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("预计释放 \(ByteFormat.string(from: task.totalSize))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(task.files) { file in
                            HStack(spacing: 8) {
                                Image(systemName: file.category.iconName)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 16)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(file.name)
                                        .font(.system(size: 12, weight: .medium))
                                        .lineLimit(1)
                                    Text(abbreviatePath(file.url.path))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
                                Text(ByteFormat.string(from: file.size))
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .padding(8)
                }
                .frame(maxHeight: 240)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.secondary.opacity(0.2), lineWidth: 1)
                )
            }

            HStack {
                Text("所有文件均安全移至废纸篓，不会直接永久粉碎。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("取消", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("移至废纸篓", role: .destructive, action: onConfirm)
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 540)
    }
}

func abbreviatePath(_ path: String) -> String {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    if path.hasPrefix(home) {
        return "~" + path.dropFirst(home.count)
    }
    return path
}

struct FileIconView: View {
    let url: URL
    let size: CGFloat

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }
}
