# 架构与模块地图

**用途**：改代码前 5 分钟定位。`docs/ARCHITECTURE.md` 是设计说明；本文件给**当前代码**的入口、所有权和已知漂移。冲突时以代码为准。

## 1. 分层（不可破坏）

```text
lib/ui/  →  lib/state/  →  lib/client/  →  third_party/dsh_client
lib/ui/  →  lib/ui/theme、lib/ui/common
main.dart / app.dart 是唯一组装根
```

自检（应无输出）：

```bash
grep -rn "package:flutter/material.dart\|package:flutter/widgets.dart\|package:flutter/cupertino.dart" lib/client
grep -rn "package:dsh_android/ui\|\.\./ui/" lib/state
```

规则来源：`AGENTS.md` 规则 2、`docs/adr/0002-layered-state-ownership.md`。

## 2. 目录地图

### 入口与组装

| 路径 | 作用 |
|---|---|
| `lib/main.dart` | 绑定、edge-to-edge、载入 prefs、覆盖 `sharedPreferencesProvider` |
| `lib/app.dart` | `MaterialApp`、亮暗主题、固定 `zh_CN`、`RootGate` |
| `lib/app_info.dart` | 应用显示名；应用内不维护版本号 |

### client（不 import Material/Widgets）

| 路径 | 作用 |
|---|---|
| `lib/client/web_host.dart` | `WebHost`、`HostInput`：地址/token 解析、规范化、loopback 判断 |
| `lib/client/host_store.dart` | `SecretStore`/`SecureSecretStore`、`HostStore`：主机列表 + token/cookie |
| `lib/client/connection.dart` | `DshClientConnect`、`WebHostConnector`、`ConnectionFailure(Kind)`：连接与错误映射、脱敏 |

### state（跨页状态）

| 路径 | owner / provider | 职责 |
|---|---|---|
| `lib/state/hosts.dart` | `HostsController`/`hostsProvider`、`activeHostProvider`、`sharedPreferencesProvider`、`hostStoreProvider` | 主机列表、当前主机、凭据入口 |
| `lib/state/connection.dart` | `ConnectionController`/`connectionProvider`、`dshConnectProvider`、`webHostConnectorProvider` | 唯一持有 `DshClient`，跟随 mux 状态 |
| `lib/state/sessions.dart` | `SessionsController`/`sessionsProvider`、`selectedSessionProvider`、`sessionDirectoryFilterProvider`、`activeSessionDirectoryFilterProvider` | 会话目录、选择、目录筛选、归档视图 |
| `lib/state/session_selection.dart` | `SessionSelectionStore`/`sessionSelectionStoreProvider` | 按主机保存上次打开的会话（普通偏好 `session.selection.v1`），冷启动恢复 |
| `lib/state/chat.dart` | `ChatController`/`chatProvider(sessionId)` | 单会话 watch/转录、发送、审批/提问、模型、用量、交付卡 |
| `lib/state/files.dart` | `WorkspaceFilesController`/`workspaceFilesProvider(sessionId)`、`filePreviewProvider(FileTarget)` | 工作区浏览、文本/图片/二进制预览 |
| `lib/state/terminal.dart` | `TerminalController`/`terminalProvider(sessionId)` | PTY attach、快照/输出帧、resize |
| `lib/state/models.dart` | `modelCatalogProvider`、`effectiveModelSelection` | 模型目录 + `models/catalog` 回退 |
| `lib/state/agent_presets.dart` | `agentPresetProvider`、内置预设中文名 | Agent 预设（模式） |
| `lib/state/commands.dart` | `slashCommandsProvider`、内置斜杠命令 | `/` 命令面板 |
| `lib/state/drafts.dart` | `draftStoreProvider` | 按「主机 + 会话」存草稿 |
| `lib/state/attachments.dart` | `toolImageProvider` | 工具结果里的 durable 图片 |
| `lib/state/notifications.dart` | `NotificationController`/`notificationsProvider` | 通知开关、前台保活、原生 `MethodChannel` |
| `lib/state/usage.dart` | `SessionUsage`（折叠值，无独立 provider） | 上下文压力、token 用量 |
| `lib/state/settings.dart` | `SettingsController`/`settingsProvider`、`themeModeProvider` | 外观偏好、主题模式 |

### ui（按域）

| 域 | 关键文件 |
|---|---|
| `lib/ui/theme/` | `theme.dart` 统一出口；`app_theme.dart` 构建亮暗主题；`palette.dart`、`accent.dart`、`semantic_colors.dart`、`surfaces.dart`、`shapes.dart`、`typography.dart`、`motion.dart`、`glass.dart` |
| `lib/ui/common/` | `backdrop.dart`、`glass_card.dart`、`format.dart`（相对时间/字节/`maskSecrets`）、`sheet_list.dart` |
| `lib/ui/hosts/` | `welcome_page.dart`、`host_form.dart`、`host_pages.dart`、`connection_pages.dart` |
| `lib/ui/shell/` | `root_gate.dart`、`home_shell.dart`、`sessions_drawer.dart`、`notification_watcher.dart` |
| `lib/ui/chat/` | `chat_page.dart`、`chat_entries.dart`、`message_rows.dart`、`tool_group.dart`、`turn_process.dart`、`turn_footer.dart`、`composer.dart`、`approval_card.dart`、`question_card.dart`、`deliverables_card.dart`、`agent_preset_chip.dart`/`agent_preset_sheet.dart`、`slash_palette.dart`、`markdown_*.dart`、`subagent_tree.dart`、`tool_images.dart`、`usage_sheet.dart`、`dock_bars.dart`、`chat_session_scope.dart` |
| `lib/ui/session/` | `session_actions.dart`、`workspace_picker.dart` |
| `lib/ui/files/` | `files_page.dart`、`download_open.dart` |
| `lib/ui/terminal/` | `terminal_page.dart` |
| `lib/ui/workspace/` | `workspaces_page.dart` |
| `lib/ui/settings/` | `settings_page.dart`、`about_page.dart` |

### 其他

| 路径 | 作用 |
|---|---|
| `third_party/dsh_client/` | vendored 纯 Dart 客户端；来源与本地修改见其 `README.md` |
| `tool/` | 连接/聊天/mock 探针、`inspect_*` 调试器、`build_apk.sh`、engine Maven 仓脚本 |
| `test/client/`、`test/state/` | 单元测试 |
| `test/ui/` | widget 测试 |
| `docs/` | 设计、协议、构建、测试、维护、ADR |

## 3. 状态所有权

| 状态 | Owner | 生命周期 / 注意 |
|---|---|---|
| 主机列表 / 当前主机 | `HostsController` | 全 App；删除主机必须同时清 token/cookie |
| `DshClient` / cookie / mux | `ConnectionController` | 当前主机；切换先 `close()` 旧 client |
| 会话目录 / 选择 / 目录筛选 | `SessionsController`、`SelectedSessionController` | 当前连接；选择按主机持久化并跟随 active 主机 id 恢复/清空；筛选默认跟随当前会话 cwd |
| 单会话转录 | `ChatController(sessionId)` | 打开会话期间；autoDispose |
| 文件 / 预览 | `WorkspaceFilesController`、`filePreviewProvider` | 页面/连接期间 |
| 终端 | `TerminalController(sessionId)` | 页面期间；离开只 detach，PTY 留在主机 |
| 模型目录 | `modelCatalogProvider` | 当前主机；切主机/连接重建后重读 |
| 模式 | `agentPresetProvider` | 当前主机 |
| 草稿 | `DraftStore` | 全 App；普通偏好，非凭据 |
| 通知 | `NotificationController` | 全 App；与原生服务同步 |
| 外观 | `SettingsController` | 全 App |

禁止：两个 controller 持有同一个 `DshClient` 并各自 close；UI 自己 new `DshClient`；token 放进普通 prefs/日志。

## 4. 三条主数据流

### 连接

`HostsController` 保存主机 → `ConnectionController.build` 只依赖 active 的 `(id, url)`（改名不重连，换地址重连）→ `WebHostConnector.open`：cookie 优先（失败删除）→ token 兜底（允许空 token / 自定义 Header）→ 写回 cookie → `RemoteConnection(client, muxState)`。401/403 → `ConnectionFailure(needsPairing)`；mux 的 reconnect 只更新状态监听，不重建 client。

### 会话

`SessionsController` 首屏 `client.listSessions()`；同时订阅 `hostEvents` 与 `watchSessionControl()`，只合并 `title`、`agentPreset`、`modelSelection`、`permissions` 等列表相关投影；归档集合与工作区来自 `watchWorkspaces()`。排序：运行中优先，其余按最近更新。目录筛选来自 `SessionSummary.cwd` 的最后一段。每次拿到新目录后调 `SelectedSessionController.dropIfMissing`，清掉 Host 上已不存在的选择。`SelectedSessionController` 的 `build` 从 `SessionSelectionStore` 恢复同一主机的上次会话，`select/clear` 立即写回。

### 聊天

`ChatController(sessionId)`：`client.watch` → 每个事件 `transcript.apply(event)` → 整体替换 `ChatSnapshot`。UI 用 `buildChatEntries(items, turns, presented)` 生成行（`ChatItemEntry`、`ToolGroupEntry`、`TurnProcessEntry`、`TurnFooterEntry`、`TurnDeliverablesEntry`），pending 审批/提问/本地气泡由页面追加。

发送：附件先 `uploadFile` 拿 receipt → `prompt` → 立即插本地 pending 气泡 → Host 的 `user/message` 到达后去重；停止用 `cancel`，以 `turn/end(aborted)` 为准。`todos`/`goal` 读 `transcript.todos` / `transcript.goal`，不要读 `transcript.projections`（只在 snapshot 更新，会停在旧值）。

## 5. 新增东西放哪

- **新协议能力**：先确认 vendored client 已有 API；没有就先补客户端/封装，再加 state 方法，最后接 UI。协议探针放 `tool/`。
- **新页面**：`lib/ui/<域>/`；跨页状态放 `lib/state/<域>.dart`；页面只调 notifier 方法。
- **新视觉令牌**：先加在 `lib/ui/theme/`，再改页面；不要先在页面写常量再倒推。
- **新测试**：纯逻辑 `test/state` 或 `test/client`；widget `test/ui`；真 Host 验证用探针，不塞进 `flutter test`。

## 6. 文档漂移

2026-12-10 已按代码修正一批历史漂移：

- `docs/ARCHITECTURE.md`：补全目录树并去掉重复条目；删除不存在的 `listWorkspaces()`、`openTerminal()` 和未实现的全局错误边界；测试/状态不再写死数量。
- `docs/TESTING.md`：用 `tool/*_probe.dart` 替代不存在的 `test/integration/`；改用 `dshConnectProvider`；纠正 Widget 尺寸夹具说明；构建命令改用 `tool/build_apk.sh`。
- `docs/MAINTENANCE.md`：去掉不存在的 `lib/ui/common/strings.dart`。
- `docs/FEATURES.md`：拆开重复的 F5.5（F5.5 通知 / F5.6 测试 / F5.7 发布），去掉固定测试数。
- `AGENTS.md`：命令块补 `ANDROID_HOME` 默认值。

最容易漂的仍是：API 名、目录/文件路径、测试数量、测试夹具、状态快照。再发现时按同样格式记一条，并在同一个提交里修文档；不要照抄旧路径/数字。

## 7. 最后核对

2026-12-10（代码状态 `de41b9a`）。地图或文档修正后同提交更新。
