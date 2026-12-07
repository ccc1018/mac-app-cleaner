import SwiftUI
import MacAppCleanerCore

struct StartupView: View {
    @Bindable var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            // Top Header
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("启动项与后台代理")
                            .font(.title2.weight(.semibold))
                        Text("管理 ~/Library/LaunchAgents、/Library/LaunchAgents 与 LaunchDaemons 中的自启任务。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("搜索启动项或路径…", text: $state.startupSearchText)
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

                // Scope filter pills
                HStack(spacing: 8) {
                    scopePill(title: "全部 (\(state.startupItems.count))", scope: nil)
                    ForEach(StartupScope.allCases) { scope in
                        let count = state.startupItems.filter { $0.scope == scope }.count
                        scopePill(title: "\(scope.rawValue) (\(count))", scope: scope)
                    }
                    Spacer()
                }
            }
            .padding(16)

            Divider()

            if state.isScanningStartup {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("正在扫描启动代理与守护进程…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if state.filteredStartupItems.isEmpty {
                ContentUnavailableView(
                    "暂无启动项",
                    systemImage: "bolt.slash",
                    description: Text("当前筛选条件下没有发现 LaunchAgent 或 LaunchDaemon 配置文件。")
                )
            } else {
                List {
                    ForEach(state.filteredStartupItems) { item in
                        HStack(spacing: 12) {
                            Image(systemName: item.isEnabled ? "bolt.circle.fill" : "bolt.slash.circle")
                                .font(.system(size: 22))
                                .foregroundStyle(item.isEnabled ? Color.accentColor : Color.secondary)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(item.displayName)
                                        .font(.system(size: 13, weight: .semibold))
                                    Text(item.scope.rawValue)
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.secondary.opacity(0.14), in: Capsule())
                                    if item.runAtLoad {
                                        Text("开机运行")
                                            .font(.caption2)
                                            .foregroundStyle(.orange)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.orange.opacity(0.12), in: Capsule())
                                    }
                                }

                                Text(item.label)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)

                                if let program = item.programPath {
                                    Text(abbreviatePath(program))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                            }

                            Spacer()

                            Toggle("", isOn: Binding(
                                get: { item.isEnabled },
                                set: { newValue in
                                    Task { await state.toggleStartupItem(item, enabled: newValue) }
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .disabled(state.isOperating)

                            Button {
                                CleanerService.revealInFinder(item.url)
                            } label: {
                                Image(systemName: "folder")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("在 Finder 中显示 .plist")

                            Button(role: .destructive) {
                                state.requestDeleteStartupItem(item)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.red.opacity(0.85))
                            }
                            .buttonStyle(.plain)
                            .disabled(state.isOperating)
                            .help("将启动项配置移至废纸篓")
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    private func scopePill(title: String, scope: StartupScope?) -> some View {
        let selected = state.startupScopeFilter == scope
        return Button(title) {
            state.startupScopeFilter = scope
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
