# Mac App Cleaner

参考 [Nektony App Cleaner & Uninstaller](https://nektony.com/mac-app-cleaner) 设计的自用原生 macOS 卸载与清理工具，使用 Swift + SwiftUI 构建，零第三方依赖，轻量安全。

## 核心功能

1. **应用程序（完全卸载 / 重置 / 专家模式）**
   - 扫描 `/Applications` 与 `~/Applications` 中的所有已安装应用，展示真实应用图标、版本、运行状态及总占用空间。
   - 自动关联应用本体及分散在 `~/Library` 和 `/Library` 中的服务文件（Caches、Application Support、Preferences、Containers、Group Containers、Logs、Saved Application State、LaunchAgents、HTTPStorages、WebKit、Cookies、Application Scripts）。
   - **专家模式**：逐项勾选需要清理的关联文件，支持一键在 Finder 中查看。
   - **重置应用**：仅清理配置、缓存与支持文件，保留 `.app` 本体，使应用恢复初始安装状态。
   - **安全卸载**：若目标应用正在运行，确认后自动退出，再将所选文件**安全移至废纸篓**（需要管理员权限的系统目录项会通过系统原生授权弹窗处理）。

2. **残留文件（Remaining Files）**
   - 自动比对当前已安装应用，扫描 `~/Library` 中手动删掉应用后遗留的孤立缓存、偏好设置与容器数据。
   - 内置 Apple / macOS 系统级白名单保护，避免误删系统关键数据。

3. **启动项（Startup Programs）**
   - 扫描用户级与系统级 `LaunchAgents`、`LaunchDaemons`。
   - 支持一键开关启用/禁用启动代理，或将配置文件移至废纸篓。

4. **扩展插件（Extensions）**
   - 集中管理偏好设置面板、屏幕保护程序、QuickLook 插件、音频插件（AU/VST/VST3）、互联网插件、Spotlight 导入器及系统服务。

## 构建与运行

```bash
# 运行单元测试
swift test

# 打包为可双击运行的 MacAppCleaner.app
chmod +x scripts/build_app.sh
./scripts/build_app.sh

# 启动应用
open dist/MacAppCleaner.app

# （可选）安装到应用程序目录
cp -R dist/MacAppCleaner.app /Applications/
```

> **提示**：为了能扫描 `~/Library/Containers` 等受保护目录，建议在「系统设置 → 隐私与安全性 → 完全磁盘访问权限」中勾选 `Mac App Cleaner`。
