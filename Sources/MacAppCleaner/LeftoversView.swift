import SwiftUI
import MacAppCleanerCore

struct LeftoversView: View {
    @Bindable var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            // Top Header
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("残留文件")
                        .font(.title2.weight(.semibold))
                    Text("扫描手动删除应用后遗留在 ~/Library 中的缓存、偏好设置与容器数据（已自动过滤系统文件）。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("过滤残留项…", text: $state.leftoverSearchText)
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
            .padding(16)

            Divider()

            if state.isScanningLeftovers {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("正在比对已安装应用并扫描遗留数据…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if state.filteredLeftovers.isEmpty {
                ContentUnavailableView(
                    "未发现明显的残留文件",
                    systemImage: "sparkles",
                    description: Text("你的 ~/Library 目录非常干净，没有检测到孤立的第三方应用遗留数据。")
                )
            } else {
                // Quick selection bar
                HStack {
                    Text("共发现 \(state.filteredLeftovers.count) 组可能残留 · 总计 \(ByteFormat.string(from: state.totalLeftoversSize))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("全选") { state.selectAllLeftovers(true) }
                        .buttonStyle(.link)
                        .font(.caption)
                    Button("取消全选") { state.selectAllLeftovers(false) }
                        .buttonStyle(.link)
                        .font(.caption)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                Divider()

                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(state.filteredLeftovers) { group in
                            LeftoverGroupCard(
                                group: group,
                                onToggleGroup: {
                                    state.toggleLeftoverGroupSelection(groupID: group.id)
                                },
                                onToggleFile: { fileID in
                                    state.toggleLeftoverFileSelection(groupID: group.id, fileID: fileID)
                                }
                            )
                        }
                    }
                    .padding(16)
                }

                Divider()

                // Bottom Action Bar
                HStack {
                    let selected = state.selectedLeftoverFiles
                    let selectedSize = selected.reduce(Int64(0)) { $0 + $1.size }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("已勾选 \(selected.count) 个残留项")
                            .font(.callout.weight(.medium))
                        Text("预计释放空间：\(ByteFormat.string(from: selectedSize))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(role: .destructive) {
                        state.requestCleanLeftovers()
                    } label: {
                        Label("清理所选残留", systemImage: "trash")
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
}

private struct LeftoverGroupCard: View {
    let group: LeftoverGroup
    let onToggleGroup: () -> Void
    let onToggleFile: (String) -> Void
    @State private var isExpanded: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button(action: onToggleGroup) {
                    Image(systemName: group.isAllSelected
                          ? "checkmark.square.fill"
                          : (group.isPartiallySelected ? "minus.square.fill" : "square"))
                        .font(.system(size: 16))
                        .foregroundStyle(group.isAllSelected || group.isPartiallySelected ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)

                Image(systemName: "folder.badge.questionmark")
                    .font(.system(size: 18))
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 2) {
                    Text(group.displayName)
                        .font(.system(size: 13, weight: .semibold))
                    Text("\(group.identifierKey) · \(group.files.count) 项")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(ByteFormat.string(from: group.totalSize))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isExpanded.toggle()
                    }
                } label: {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            }

            if isExpanded {
                Divider()
                VStack(spacing: 0) {
                    ForEach(group.files) { file in
                        RelatedFileRow(
                            file: file,
                            onToggle: { onToggleFile(file.id) },
                            onReveal: { CleanerService.revealInFinder(file.url) }
                        )
                        if file.id != group.files.last?.id {
                            Divider().padding(.leading, 34)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1)
        )
    }
}
