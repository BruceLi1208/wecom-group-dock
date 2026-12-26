# WeComGroupDock 4.1 · 企微群文件

macOS 14+ 原生应用，面向企业微信 Mac 5.0。通过辅助功能在企微主窗口切换群聊并自动翻查消息历史。只列出会话快照中类型为 1 的群聊。群文件列表、默认路径和状态在紧凑主窗口与浮窗间共享。

## 构建和安装 / Build and install

使用 Swift 5.10、macOS SDK 和 Apple Command Line Tools 即可构建，无外部依赖。程序包为本地临时签名。

```sh
swift build
./scripts/test.sh
./scripts/build_app.sh
codesign --verify --deep --strict dist/WeComGroupDock.app
dist/WeComGroupDock.app/Contents/MacOS/WeComGroupDock --self-check
open dist/WeComGroupDock.app
```

建议先将 `dist/WeComGroupDock.app` 拖到「应用程序」，再从固定位置启动并授权。更新签名或移动后，macOS 可能要求重新授权。

## 使用

1. 登录企业微信，留着企微主窗口。点击「去授权」，到「系统设置 → 隐私与安全性 → 辅助功能」中启用本应用。如果读取容器受限，请允许访问其他应用数据，必要时授予完全磁盘访问权限并重新打开应用。可在设置里切换账号。请确保所选账号与正在运行的企微一致。
2. 在侧栏或浮窗选择群聊。首次访问自动抓取，完成后再次访问直接读取索引。切换群聊会取消上一群的抓取。「重新抓取」刷新历史，顶部「置顶群」依次处理未隐藏的置顶群。进度条随定位、翻页和逐个文件保存更新，点 × 可停止。
3. 选择群保存文件夹。默认递归检查子文件夹，可在路径卡单独调整。绿色勾表示已保存。云端文件也会检查目标文件夹。主窗口与浮窗可多选文件类型。「全选」只作用于当前筛选出的未存文件，切换筛选会保留已有选择。检查底部已选总数，点击「保存」或用「另存为」选择本次使用的文件夹。右键可单独另存。空格预览本地文件，双击用默认应用打开。
4. 批量保存优先处理本地文件。云端文件由企微下载，完成后复制。默认同名冲突自动编号，设置可改为跳过或覆盖。覆盖会替换目标同名文件。过期文件、缺少权限的微盘文档或超时会报告失败，其他文件继续处理。
5. 主窗口和浮窗一次只显示一个。macOS 26 及以上采用统一工具栏，旧系统保留紧凑标题栏。绿色按钮在紧凑和宽敞两种窗口尺寸间切换，始终保持窗口模式。可从菜单栏切换或隐藏浮窗。拖动左侧群列表边缘调整宽度，松开后自动保存。设置中可选择浅色、深色或跟随系统，调整玻璃质感，点彩虹色环自定义色调。
6. 浮窗自动跟随只读取企微聊天标题。未授权时仍可读取快照和已有索引、检查目录并复制本地文件。

## 自动化范围与限制

- 抓取通过 macOS 辅助功能选择企微会话。长列表会根据可见行数和总行数分段滚动，相邻区域保持重叠。确认群标题后从最新消息向上翻页，结束后滚回底部。企微会停在所选会话，可能改变未读状态。遇到同名群或标题变化会停止。无需手动滚动。当前只使用主窗口，不操作消息管理器。
- 连续两次检查顶部稳定时结束。单群达到 45 页或约 30 秒时提示结果不完整，保留已有记录并合并已发现文件。完整抓取会替换该群的历史抓取结果，同时保留快照中的新附件、复制历史及设置。FSEvents 监听快照、文件索引、缓存与保存目录。快照只能捕获读取时的最后一条消息，遗漏的附件可通过重新抓取补齐。
- 文件按规范化名称、显示大小范围及时间匹配。企微显示的大小有舍入误差，支持十进制与二进制单位。同名、近似大小和相近时间的不同版本仍可能混淆。目标目录优先比对 MD5，再比对名称和大小。云端条目按同名及可用的大小信息匹配，缺少大小时仅比对名称。
- 云端下载先尝试企微文件行的辅助功能按钮。如果约 1.2 秒未见下载开始，应用可能短暂激活企微，在核对目标行后双击，再恢复焦点。企微可能同时打开预览。每约 250 毫秒检查缓存，忽略临时文件。约 25 秒无进展会超时，下载持续增长时延长等待，最多约 5 分钟。实际可用范围取决于企微版本、可访问的历史记录及服务端文件状态。
- 群文件下载由已登录的企业微信处理。界面会先从内存、企微 SDImageCache 和本应用缓存读取群头像。若缺图，界面可通过 HTTPS 向指定的腾讯头像服务器请求缩略图，缓存在 `~/Library/Application Support/WeComGroupDock/AvatarCache/`。离线时使用默认头像。测试、预览和只读诊断不会联网。
- 除头像缓存外，只读企微的 `conv_snapshot`、`local_storage_index.db` 和 `Caches/Files/`，不打开加密数据库。程序只向用户选择的本地目录写入副本，以当前原件大小和 MD5 校验临时副本后原子改名。应用索引在 `~/Library/Application Support/WeComGroupDock/index.sqlite`。

## English

Build with Swift 5.10 and Apple's macOS Command Line Tools using the commands above. Move the ad-hoc signed bundle to Applications before granting permissions. Sign in to WeCom, keep its main window open and grant Accessibility in System Settings → Privacy & Security. If macOS blocks the container, allow app data access or grant Full Disk Access and relaunch.

The main window and HUD are mutually exclusive. macOS 26 and later use a unified toolbar. Earlier releases keep a compact titlebar. The green button alternates between two window sizes and leaves fullscreen disabled. Drag the edge of the group list to adjust its width. Settings control appearance, accent and translucency. The rainbow swatch opens the macOS color picker.

The GUI checks memory, WeCom’s read-only SDImageCache and the app’s AvatarCache before requesting missing images over HTTPS. Only wework.qpic.cn, wwcdn.weixin.qq.com, rescdn.qqmail.com, p.qlogo.cn and thirdwx.qlogo.cn are allowed. Redirects are blocked. Tests, preview rendering and self-check remain offline.

Choose a group to start its first history scan. Later visits use SQLite, with updates from snapshot and filesystem events. Refresh one group or all visible pinned groups as needed. The main-window crawler changes WeCom's selected chat and may mark messages read. It scrolls back to the latest message and leaves the chosen chat selected. It never opens Message Manager. Scans stop after two stable top probes or at the page or time limit. Partial scans retain older records.

Filter by type in either window. Select All applies only to visible unsaved results. Changing the filter keeps earlier selections, so check the total before saving. The bar advances with real scroll and save milestones. Choose a default folder, select unsaved local or cloud files, and save. Save As chooses a one-time folder. Matching uses MD5 where available and filename plus size, including rounded sizes for cloud entries. Similar versions can be ambiguous. Downloads are performed by WeCom. A fallback may briefly activate it and double-click the verified file row. Expired or inaccessible WeDrive items can fail individually. Copies use verified temporary files and atomic publication. Automatic numbering is the default conflict policy.

## 验证 / Verification

`./scripts/render_previews.sh` 用示例数据生成新旧系统主窗口、浮窗、设置和多尺寸图标预览图，输出到 `.build/ui-preview/`。

`./scripts/test.sh` 使用项目内合成数据和模拟的辅助功能后端。系统提供 XCTest 时使用 `swift test`，仅安装命令行工具且缺少 XCTest 时由脚本独立编译相同测试。只读诊断使用内存 SQLite，输出账号前缀、汇总计数和权限状态。诊断不会启动界面、切换会话、触发下载或申请授权。

The test script uses project-local fixtures and a mock AX backend. It runs the same test functions with a standalone Swift runner when XCTest is missing. The separate `--self-check` command reads the newest profile with in-memory SQLite and prints sanitized counts and permission status. It exercises no chat switching or download actions. See [VERIFICATION.md](VERIFICATION.md) for results.
