import SwiftUI
import MacAppCleanerCore

struct ExtensionsView: View {
    @Bindable var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            // Top Header
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("扩展与系统插件")
                            .font(.title2.weight(.semibold))
                        Text("集中查看并清理偏好设置面板、屏幕保护程序、QuickLook、音频插件、Spotlight 导入器与系统服务。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("搜索扩展插件…", text: $state.extensionSearchText)
                            .textFieldStyle(.plain)
                            .frame(width: 180)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.secondary.opacity(0.2), lineWidth: 1)
                    )
                }

                // Category filter pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        categoryPill(title: "全部 (\(state.extensionItems.count))", category: nil)
                        ForEach(ExtensionCategory.allCases) { category in
                            let count = state.extensionItems.filter { $0.category == category }.count
                            if count > 0 {
                                categoryPill(title: "\(category.rawValue) (\(count))", category: category)
                            }
                        }
                    }
                }
            }
            .padding(16)

            Divider()

            if state.isScanningExtensions {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("正在扫描系统与用户扩展插件…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if state.filteredExtensions.isEmpty {
                ContentUnavailableView(
                    "未发现扩展插件",
                    systemImage: "puzzlepiece.extension",
                    description: Text("当前分类下没有找到第三方插件或扩展文件。")
                )
            } else {
                List {
                    ForEach(state.filteredExtensions) { item in
                        HStack(spacing: 10) {
                            Toggle("", isOn: Binding(
                                get: { item.isSelected },
                                set: { _ in state.toggleExtensionSelection(itemID: item.id) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.checkbox)

                            FileIconView(url: item.url, size: 28)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(item.name)
                                        .font(.system(size: 13, weight: .medium))
                                    Text(item.category.rawValue)
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                                        .foregroundStyle(Color.accentColor)
                                    Text(item.isSystemScope ? "系统级" : "用户级")
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.secondary.opacity(0.12), in: Capsule())
                                        .foregroundStyle(.secondary)
                                }
                                Text(abbreviatePath(item.url.path))
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            Text(ByteFormat.string(from: item.size))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)

                            Button {
                                CleanerService.revealInFinder(item.url)
                            } label: {
                                Image(systemName: "folder")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("在 Finder 中显示")
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(.inset)

                Divider()

                // Bottom Action Bar
                HStack {
                    let selected = state.selectedExtensionItems
                    let selectedSize = selected.reduce(Int64(0)) { $0 + $1.size }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("已勾选 \(selected.count) 个扩展插件")
                            .font(.callout.weight(.medium))
                        Text("预计释放空间：\(ByteFormat.string(from: selectedSize))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(role: .destructive) {
                        state.requestRemoveExtensions()
                    } label: {
                        Label("移至废纸篓", systemImage: "trash")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(selected.isEmpty || state.isOperating)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.bar)
            }
        }
    }

    private func categoryPill(title: String, category: ExtensionCategory?) -> some View {
        let selected = state.extensionCategoryFilter == category
        return Button(title) {
            state.extensionCategoryFilter = category
        }
        .buttonStyle(.plain)
        .font(.caption.weight(selected ? .semibold : .regular))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(selected ? Color.accentColor : Color.secondary.opacity(0.12))
        )
        .foregroundStyle(selected ? .white : .primary)
    }
}
