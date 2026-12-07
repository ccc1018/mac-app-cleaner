import SwiftUI
import MacAppCleanerCore

struct ApplicationsView: View {
    @Bindable var state: AppState

    var body: some View {
        HSplitView {
            // Left: App List
            appListPane
                .frame(minWidth: 290, idealWidth: 340, maxWidth: 420)

            // Right: Detail / Expert Mode Inspector
            appDetailPane
                .frame(minWidth: 420, maxWidth: .infinity)
        }
    }

    private var appListPane: some View {
        VStack(spacing: 0) {
            // Search & Sort header
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索应用名称或 Bundle ID…", text: $state.appSearchText)
                        .textFieldStyle(.plain)
                    if !state.appSearchText.isEmpty {
                        Button {
                            state.appSearchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.secondary.opacity(0.2), lineWidth: 1)
                )

                HStack {
                    Text("共 \(state.filteredApps.count) 个应用 · \(ByteFormat.string(from: state.totalAppsSize))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("", selection: $state.appSortOption) {
                        ForEach(AppSortOption.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                }
            }
            .padding(12)

            Divider()

            if state.isScanningApps && state.apps.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .scaleEffect(0.9)
                    Text("正在扫描已安装应用及关联服务文件…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if state.filteredApps.isEmpty {
                ContentUnavailableView(
                    "未找到匹配的应用",
                    systemImage: "app.dashed",
                    description: Text("请尝试更换搜索关键词或点击右上角重新扫描。")
                )
            } else {
                List(state.filteredApps, selection: $state.selectedAppID) { app in
                    AppRowView(app: app)
                        .tag(app.id)
                }
                .listStyle(.inset)
            }
        }
    }

    @ViewBuilder
    private var appDetailPane: some View {
        if let app = state.selectedApp {
            VStack(spacing: 0) {
                // Header Card
                HStack(alignment: .center, spacing: 14) {
                    FileIconView(url: app.url, size: 54)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(app.name)
                                .font(.title2.weight(.semibold))
                                .lineLimit(1)
                            Text("v\(app.version)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.secondary.opacity(0.12), in: Capsule())

                            if app.isRunning {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(.green)
                                        .frame(width: 6, height: 6)
                                    Text("运行中")
                                        .font(.caption2.weight(.medium))
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.green.opacity(0.14), in: Capsule())
                                .foregroundStyle(.green)
                            }
                        }

                        if let bundleID = app.bundleIdentifier {
                            Text(bundleID)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 12) {
                            Label("总计 \(ByteFormat.string(from: app.totalSize))", systemImage: "internaldrive")
                                .fixedSize()
                            Label("本体 \(ByteFormat.string(from: app.bundleSize))", systemImage: "app")
                                .fixedSize()
                            Label("关联 \(app.serviceFilesCount) 项 (\(ByteFormat.string(from: app.serviceFilesSize)))", systemImage: "doc.on.doc")
                                .lineLimit(1)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        CleanerService.revealInFinder(app.url)
                    } label: {
                        Label("在 Finder 中显示", systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(16)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))

                Divider()

                // Selection Toolbar (Expert Mode Controls)
                HStack(spacing: 10) {
                    Text("关联文件清单（专家模式）")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button("全选") {
                        state.selectAllAppFiles(appID: app.id, selected: true, includeAppBundle: true)
                    }
                    .buttonStyle(.link)
                    .font(.caption)

                    Button("仅选服务文件") {
                        state.selectAllAppFiles(appID: app.id, selected: true, includeAppBundle: false)
                    }
                    .buttonStyle(.link)
                    .font(.caption)

                    Button("取消全选") {
                        state.selectAllAppFiles(appID: app.id, selected: false, includeAppBundle: false)
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                Divider()

                // Grouped Related Files List
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(groupedCategories(for: app), id: \.category) { section in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Image(systemName: section.category.iconName)
                                        .font(.caption)
                                        .foregroundStyle(Color.accentColor)
                                    Text(section.category.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    Text("(\(section.files.count))")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                    Spacer()
                                    Text(ByteFormat.string(from: section.files.reduce(0) { $0 + $1.size }))
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 4)

                                VStack(spacing: 0) {
                                    ForEach(section.files) { file in
                                        RelatedFileRow(
                                            file: file,
                                            onToggle: {
                                                state.toggleAppFileSelection(appID: app.id, fileID: file.id)
                                            },
                                            onReveal: {
                                                CleanerService.revealInFinder(file.url)
                                            }
                                        )
                                        if file.id != section.files.last?.id {
                                            Divider().padding(.leading, 34)
                                        }
                                    }
                                }
                                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .strokeBorder(Color.secondary.opacity(0.15), lineWidth: 1)
                                )
                            }
                        }
                    }
                    .padding(16)
                }

                Divider()

                // Sticky Bottom Action Bar
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("已选择 \(app.selectedFiles.count) / \(app.relatedFiles.count) 项")
                            .font(.callout.weight(.medium))
                        Text("预计释放空间：\(ByteFormat.string(from: app.selectedSize))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        state.requestReset(app: app)
                    } label: {
                        Label("重置应用", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(.bordered)
                    .disabled(app.serviceFilesCount == 0 || state.isOperating)
                    .help("仅清理缓存和偏好设置，保留应用本体")

                    Button(role: .destructive) {
                        state.requestUninstall(app: app)
                    } label: {
                        Label(
                            app.selectedFiles.contains(where: { $0.category == .application }) ? "卸载应用" : "清理所选文件",
                            systemImage: "trash"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(app.selectedFiles.isEmpty || state.isOperating)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.bar)
            }
        } else {
            ContentUnavailableView(
                "选择一个应用以查看详情",
                systemImage: "cursorarrow.click.2",
                description: Text("在左侧列表中选择任意应用程序，即可查看其关联缓存、偏好设置、容器与启动代理。")
            )
        }
    }

    private func groupedCategories(for app: AppItem) -> [(category: RelatedFileCategory, files: [RelatedFile])] {
        let grouped = Dictionary(grouping: app.relatedFiles, by: \.category)
        return grouped
            .map { (category: $0.key, files: $0.value) }
            .sorted { $0.category.sortOrder < $1.category.sortOrder }
    }
}

private struct AppRowView: View {
    let app: AppItem

    var body: some View {
        HStack(spacing: 10) {
            FileIconView(url: app.url, size: 34)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(app.name)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    if app.isRunning {
                        Circle()
                            .fill(.green)
                            .frame(width: 6, height: 6)
                            .help("正在运行")
                    }
                }
                HStack(spacing: 6) {
                    Text("v\(app.version)")
                    if app.serviceFilesCount > 0 {
                        Text("· \(app.serviceFilesCount) 项关联文件")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer()

            Text(ByteFormat.string(from: app.totalSize))
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
    }
}

struct RelatedFileRow: View {
    let file: RelatedFile
    let onToggle: () -> Void
    let onReveal: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { file.isSelected },
                set: { _ in onToggle() }
            ))
            .labelsHidden()
            .toggleStyle(.checkbox)

            FileIconView(url: file.url, size: 20)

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

            Button(action: onReveal) {
                Image(systemName: "magnifyingglass.circle")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("在 Finder 中显示")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}
