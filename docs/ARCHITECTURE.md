# dsh-android 架构

## 0. 一页全貌

```text
┌──────────────────────────── Android（Flutter）────────────────────────────┐
│ main.dart → DshAndroidApp(MaterialApp, 固定 zh_CN)                       │
│   RootGate                                                               │
│     ├─ 无活动主机 → WelcomePage（域名 + token）                           │
│     └─ 有主机     → HomeShell                                            │
│                        ├─ SessionsDrawer（会话列表/搜索/新建/主机切换）   │
│                        ├─ ChatPage（转录、输入、审批、提问、模型）         │
│                        └─ 二级页：文件、终端、工作区、设置               │
│                                                                          │
│  Riverpod Notifier（无 codegen）                                          │
│    HostsController ──> ConnectionManager ──> DshClient ──┐               │
│    SessionsController <── hostEvents / session/list       │ HTTP + WS    │
│    ChatController(sessionId) <── client.watch()           │               │
│    FilesController / TerminalController <── client.*      │               │
└────────────────────────────────────────────────────────────┼───────────┘
                                                             │
                                              ┌──────────────▼────────────┐
                                              │ 远程 dsh web（HTTPS/WSS） │
                                              │ --trusted-host <域名>     │
                                              └───────────────────────────┘
```

只支持一种 Host：用户填写的 `dsh web` 地址。不存在本机引擎、SSH、中继或扫码路径。

## 1. 目录

```text
lib/
  main.dart                 入口：绑定、edge-to-edge、ProviderScope
  app.dart                  MaterialApp、主题、固定中文 locale、RootGate
  app_info.dart             应用显示名（应用内不维护版本号）
  client/
    web_host.dart           WebHost 模型、地址/token 解析与规范化
    host_store.dart         主机列表（prefs）+ SecretStore（secure storage）
    connection.dart         WebHostConnector：cookie→token、错误映射、cookie 回写
  state/
    hosts.dart              主机列表/当前主机（HostsController）
    connection.dart         ConnectionController：唯一持有 DshClient
    sessions.dart           会话目录、归档集合、选择与目录筛选
    chat.dart               单会话转录：watch + ChatTranscript + 发送/审批/模型
    files.dart              工作区目录浏览 + 文本/图片预览
    terminal.dart           PTY attach、快照/输出帧、xterm 模型
    models.dart             模型目录（含 models/catalog 404 回退）
    agent_presets.dart      Agent 预设（模式）与内置中文名
    server_settings.dart    Host 默认发送方式（`ui-conversation.busyEnter`）
    commands.dart           斜杠命令目录
    drafts.dart             按「主机 + 会话」保存草稿
    attachments.dart        工具结果里的 durable 图片
    notifications.dart      通知偏好（分类/权限）与前台保活
    usage.dart              用量/上下文压力折叠；打开会话叠 session/control 用量帧
    settings.dart           外观偏好
  ui/
    theme/                  移植的 dsh-Go 设计令牌（配色/字体/圆角/玻璃/动效）
    common/                 通用组件（背景/玻璃卡/格式/返回）
    hosts/                  欢迎页、主机表单、编辑页、连接错误页
    shell/                  RootGate、HomeShell、会话抽屉/大屏侧栏、通知监听与点击跳转
    chat/                   ChatPage、条目折叠、消息行、Markdown、输入框、审批/提问、模型/模式、交付卡
    session/                会话操作弹层、工作区选择
    files/                  文件浏览、预览、下载/打开
    terminal/               xterm 终端页
    workspace/              工作区管理页
    settings/               设置、通知二级页、关于/许可
third_party/dsh_client/     纯 Dart DSH 客户端（vendor）
tool/                       probe/mock/inspect 探针、engine Maven 仓、构建脚本
test/                       client/state/ui 测试
docs/                       PLAN/ARCHITECTURE/FEATURES/UI_REFERENCE/BUILD/TESTING/MAINTENANCE/RELEASE/CHANGELOG/ADR
assets/fonts/               JetBrains Mono、DshIcons（dsh-Go 的图标子集）
```

依赖方向：`ui/` → `state/` → `client/` → `third_party/dsh_client`。`client/` 不 import Flutter；
`state/` 不 import `ui/`（入口与主题除外）。所有跨页状态放 `state/`。

## 2. 连接

### 2.1 WebHost

```dart
class WebHost {
  final String id;      // web-<8 hex>
  final String name;    // 用户命名，默认 host
  final Uri baseUri;    // 规范化：scheme+host+port+path，无尾斜杠/query/fragment
  final bool hasToken;  // token 在 secure storage，不在模型里
  final DateTime lastUsedAt;
}
```

地址解析接受：

- `https://dsh.example.com`
- `https://dsh.example.com/?token=...`（保留地址，取出 token）
- `dsh web: https://dsh.example.com/?token=...`（整行粘贴）

规则：`http` 仅允许 loopback（`127.0.0.1`/`localhost`/`::1`）；非 loopback 必须 `https`；
拒绝 userinfo、非 http(s)、空 host。规范化去尾斜杠，保留 mount path。

### 2.2 凭据

| 凭据 | 存储 | 生命周期 | 用途 |
|---|---|---|---|
| launch token | secure storage `host.<id>.token` | 由 Host 决定，可能每次重启变化 | 首次登录 / cookie 失效时重登 |
| session cookie | secure storage `host.<id>.cookie`（JSON） | 默认 30 天，绑定 authority | 日常连接，避免重复贴 token |

连接顺序：加载 cookie → `DshClient.connect(baseUri, cookie, startMux: false)` → `login(token)` 仅在
无 cookie/401 时 → 等 mux ready。登录成功后把 `client.connection.cookie` 写回 secure storage。
cookie 的 authority 与当前 `baseUri.authority` 不一致时直接丢弃并尝试 token。

### 2.3 状态机

```text
disconnected ──connect()──> connecting ──ok──> connected
      ▲                         │                │
      │                         └─fail─> failed   │ mux 断开
      │                                          ▼
      └──────────── close()/切换主机 ────── reconnecting ──ok──> connected
                                                   │ 401/403
                                                   ▼
                                                needsPairing
```

- `ConnectionManager` 是唯一持有 `DshClient` 的对象；切换主机先 `close()` 旧 client。
- `DshMux` 自带退避重连；UI 只展示状态，不重复建 client。
- 401/403 标记 `needsPairing`，打开主机表单并保留地址，要求重新贴 token。
- 错误统一映射为中文可行动文案：token 被拒、Host 围栏（`--trusted-host`）、404、网络不可达、证书问题、超时。

## 3. 会话

`SessionsController`：

- 首屏 `client.listSessions()`；订阅 `client.hostEvents`，对 `SessionAdded/Removed/Status/Activity`
  等增量更新。
- 同时订阅 `client.watchSessionControl()`：只把 `title`、`agentPreset`、`modelSelection`、
  `sessionListMetadata`、`permissions` 合进会话目录。侧栏标题、空白标记、模式与模型因此
  在首轮结束后实时更新，不需要杀进程重进；逐 token 的 `contextPressure` 等投影故意忽略，
  避免列表随流式输出反复重建。`session/list` 刷新时按投影的 `asOfSeq` 合并，旧快照不能盖掉
  新标题。
- 主机切换：`HostsController.select/remove/update` 只改 active 主机；`RootGate` 监听 active 主机并复位侧栏目录筛选。
  `selectedSessionProvider` 只跟随 active 主机 id（改名、最近使用时间变化不重建），连接层按 `(id, url)` 重建
  `DshClient`，不同主机的 token/cookie 按 host id 隔离；主机列表当前项置顶，其余按 `lastUsedAt` 倒序。
- 选择恢复：`SelectedSessionController.select/clear` 把 `{hostId, sessionId}` 写进普通偏好
  `session.selection.v1`（`lib/state/session_selection.dart`）。冷启动（返回桌面后重进、进程被杀）读回同一主机的
  会话，别的主机的记录不套用；`SessionSelectionStore` 只保存一条记录，换主机后再选会话会覆盖它，与 dsh-Go 的
  `last_session_selection` 一致。`SessionsController` 每次拿到新目录后丢掉已不存在的会话 id，恢复出旧会话被删时不
  留下悬空选择。
- `client.watchWorkspaces()` 获取归档集合与工作区；`SessionSummary.isSubagent` 的会话折叠到父会话。
- 排序：最近更新优先；运行中置顶（与 dsh-Go 一致）。目录筛选来自 `SessionSummary.cwd` 的
  最后一段（`sessionDirectories`）。`SessionDirectoryFilter` 默认跟随当前打开会话的 cwd；
  用户显式选目录或「全部目录」后固定，切换主机恢复默认。`activeSessionDirectoryFilterProvider`
  是侧栏列表与聊天 `/new` 的共同来源，选择后对普通/归档列表同时生效。
- 新建：`client.createSession(workspaceId|cwd)`；同工作区/同 cwd 里还没开始第一轮的空白
  会话优先复用（`reusableBlank`），随后选中并打开聊天页。Host 返回的 id 可能与传入不同
  （空白已开始/已归档时另建）；模式由 Host 默认值决定，新对话页可再切换（见 4.5）。
- 重命名/归档/删除：以 Host 返回值为准；失败显示错误，不乐观改本地唯一状态。

## 4. 聊天

### 4.1 数据

`ChatController`（`NotifierProvider.autoDispose.family<ChatState, String>`）：

```dart
final transcript = ChatTranscript();
StreamSubscription<DshEvent> sub;
```

- `client.watch(sessionId, options: WatchOptions(activate: true, ...))`。
- 每个事件 `transcript.apply(event)`；`state = state.from(transcript, ...)`。
- `ChatTranscript` 已处理：durable seq 合并、assistant-stream 草稿、工具调用状态、审批/提问、历史 `hasMore`、
  running 推导、turn traces、todos、goal。UI 只消费 `items` 和 pending 集合。
- `todos` / `goal` 必须读 `transcript.todos` / `transcript.goal`：它们按 `todo/write`、`turn/start`、
  `goal/change` 等事件折叠；`transcript.projections` 只在 snapshot 时更新，直接读会把上一次快照的
  待办/目标一直挂在页面上（待办条在下一轮 `turn/start` 应该消失）。
- 重连由 `watch()` 内部处理；收到 `SessionSnapshotEvent` 时整体替换而不追加。
- 历史分页：`client.history(sessionId, beforeSeq: transcript.oldestSeq)`。

### 4.2 发送

```text
输入 → 附件先 uploadFile(sessionId, bytes) 得 receiptIds
     → client.prompt(sessionId, text, images, fileReceiptIds, mode)
     → 立即插入本地 optimistic user 气泡（requestId 对应）
     → Host 的 user/message 到达后由 transcript 去重/替换
```

- 主键语义：输入为空时是停止；一旦有文字/附件就变回发送，`mode` 取输入条「排队 / 插话」胶囊。
  默认方式来自 Host 设置 `ui-conversation.busyEnter`（`lib/state/server_settings.dart` 调
  `settings/describe`；连接、重连和 `settings/document-updated` 时重读，读不到回退
  `PromptMode.queue`）。用户手动切换只对当前一轮有效，一轮结束回到 Host 默认。空闲发送强制
  `queue`，因为 `steer` 只对运行中的 turn 有定义。
- 停止：`client.cancel(sessionId)`，以 `turn/end(aborted)` 为准。
- 草稿：按 `hostId/sessionId` 存 prefs；切换会话恢复。

### 4.3 审批与提问

- 从 `ChatTranscript.pendingApprovals/pendingQuestions` 渲染卡片。
- 审批：`respondApproval(request, decision)`。`allowOnce` = `allowed-once`（仅本次）；
  `reject` = `rejected`；`pass` 的 wire 是 `{kind:'next'}`，表示**把回答权让给其他客户端/下一个应答者**，
  不是永久允许。界面文案必须按这个语义写。
- 提问：`answerQuestion(request, answers)`；超时/拒绝走 `rejectQuestion`。
- 只有当前 `$events` generation 的 owner 能应答；失败显示「已被其他客户端处理」。

### 4.4 模型

`client.listModels()` → 按 provider 分组面板；`client.setModel(sessionId, ...)`。
模型选择在会话级。输入框显示 `ChatSnapshot.model ?? SessionProjections.nextModel ??
ModelCatalog.defaultSelection`：新建会话第一次请求前投影为空，必须回退到 Host 默认模型；
首轮后 `session/control` 推 `modelSelection`，已打开页面随投影更新。

### 4.5 模式（Agent 预设）

- `agentPresetProvider` 读 `client.listAgentPresets()`；内置 `standard`/`ptc`/`minimal`/`cordis`
  的 `name`/`description` 为 null，由 `lib/state/agent_presets.dart` 补中文名和说明，
  自定义预设用 Host 返回值。
- 新对话空态和展开的输入框上方各有一个模式胶囊（`lib/ui/chat/agent_preset_chip.dart`），
  点开 `agent_preset_sheet.dart`。空白会话（`SessionSummary.blank`）可切换，调用
  `client.selectAgentPreset()`；第一轮开始后 Host 返回 `agent-preset/locked`，弹层只解释
  “模式已固定”，不伪造可切换。
- 当前模式以会话目录的 `agentPreset` 投影为准：`selectAgentPreset()` 后 Host 只推
  `session/control`，已打开的 `watch()` 快照不会重发，读 `ChatTranscript.projections`
  会一直停在旧值。

### 4.6 交付文件卡

- 数据源只有 `deliverables/presented`（`present` 工具成功后的 durable 事件）：`{turn, callId, files}`，
  只存路径与说明，不复制内容。`ChatController._publish` 用 `presentedByTurn(transcript.events)` 折成
  `ChatSnapshot.presentedByTurn`（按 turn 去重）。
- `buildChatEntries(items, turns, presented: …)` 只在**已有 `turn/end`** 的轮末尾插入
  `TurnDeliverablesEntry`：有 `TurnFooterEntry` 时放在脚注前（脚注仍是回合最后一行），被中止/出错的
  轮没有脚注，就接在最后一条可见行后；运行中的轮不占位，等结束后再出现。
- `DeliverablesCard` 默认折叠：标题行 `交付文件 · N 个文件`，展开后每行文件名 + 说明（无说明回退扩展名）；
  点行用 `FilePreviewPage` 预览，旧相对路径由 `resolveSessionPath(path, cwd: session.cwd)` 解析。
- 与本卡不同，`workspace/changes` 的改动摘要/逐文件 diff 由 Host 按 `sessionId + seq` 提供且只在会话存活
  时有效；本 app 暂未接（后续如需，必须接受“历史会话没有摘要”的降级）。

## 5. 文件 / 工作区 / 终端

- **工作区**：`client.watchWorkspaces()` 的首帧 `WorkspaceBaseline` 提供工作区与归档集合；**没有**
  `listWorkspaces()`。切换只影响新建会话的默认绑定；管理页在 `lib/ui/workspace/workspaces_page.dart`。
- **文件**：`workspaceFiles/list` → `DshWorkspaceListing`（`lib/state/files.dart`）；
  文本用 `readWorkspaceText`，图片/二进制用 `readWorkspaceWindow`。上传**附件到会话**用
  `client.uploadFile` 拿 receipt 再 prompt；普通 HTTP 直连**不支持** `uploadWorkspaceFile`
  （只有 `WorkspaceUploadCarrier` 隧道支持），不要把它当工作区上传。
  二进制文件预览页的「用其他应用打开」先下载到 `cache/open/dl-<key>-<versionKey>/`：同会话同路径
  按 Host 的 `version` 复用，下载完成写 `meta.json`，半截下载不复用；版本变化换目录（旧目录保留一天）。
  APK 先查 `canRequestPackageInstalls()`（Android 8+ 是逐应用授权），没有权限时弹「去设置」打开
  `ACTION_MANAGE_UNKNOWN_APP_SOURCES`，有权限才下载；原生侧用
  `application/vnd.android.package-archive` 直接进系统安装器，不再走选择器。清单声明
  `REQUEST_INSTALL_PACKAGES`。其他文件仍用 `FileProvider + ACTION_VIEW` 选择器，
  不申请存储权限，`AndroidManifest.xml` 只暴露 `cache/open/`。
- **终端**：`listTerminals` → 没有运行中的就 `createTerminal` → `attachTerminal`。
  第一帧 `TerminalSnapshot.screen` 写入新的 xterm `Terminal`；后续 `TerminalOutput` 直接写模型；
  `TerminalStatus` 更新 info/writable；`onOutput` → `attachment.write`，`onResize` → `attachment.resize`。
  离开页面只 detach，PTY 仍在主机运行（`lib/state/terminal.dart`）。
- **删除会话**：stock `dsh web` 没有 `session/delete`。只有装了 dsh-go bridge 的 Host 才支持
  `supportsSessionDeletion()` + `POST /dsh-go/v1/sessions/delete`；不支持时只提供归档，
  绝不把“删除”静默降级成归档。
- Host 能力缺失（404/未实现）时显示明确空态，不伪造成功。

## 6. UI 系统

- 设计令牌移植自 dsh-Go：`DshPalette`、`AppAccent`（默认雾蓝）、`DshSurfaces`、`DshColors`、
  `AppType`、圆角/方圆形、玻璃、动效曲线。
- 单主题：`ThemeData` 亮/暗两套，`themeMode` 三态；语言固定 `zh_CN`。
- 字体：系统无衬线 + 打包 JetBrains Mono（代码）+ DshIcons（图标）。
- 页面：`Scaffold` + 自定义背景渐变；一级页 HomeShell；二级页统一 `AppPage` 风格（圆角返回、标题）。
- 自适应：<840dp 抽屉/全屏二级页；≥840dp 侧栏常驻 + 内容分栏。
- 无障碍：触控目标 ≥44dp、语义标签、对比度 ≥4.5（正文）。

## 7. 错误、日志与隐私

- 不记录/回显 token、cookie、完整 URL query。
- 连接失败保留可执行原因：检查地址、`--trusted-host`、token 是否最新、证书是否可信。
- 当前没有全局错误边界/错误日志页；异常由各页面错误态呈现。若后续新增，必须只存本机、脱敏、限制条数，并先补 `FEATURES` 验收。
- 删除主机时同时删除 secure storage 中的 token/cookie。

## 8. 测试

- **单元**：地址/token 解析、主机/凭据存取、连接错误映射/cookie 回退、会话排序、转录折叠。
- **Widget**：用户气泡、Markdown、工具展开、审批卡、输入框、交付卡等。
- **协议/真机**：`tool/probe.dart`、`tool/chat_probe.dart`、`tool/interaction_probe.dart`、
  `tool/queue_steer_probe.dart` 对临时 `dsh web` / mock provider 跑登录、会话、watch、prompt、
  审批/提问、运行中 queue/steer；真机验证文件与终端。详见 `docs/TESTING.md`。
- **构建**：`flutter analyze`、`flutter test`、`tool/build_apk.sh`（debug + release）。测试数量持续变化，以实际输出为准。

## 9. 当前实现状态（2026-12-09）

- 核心链路已通：配对/cookie、会话列表/新建、聊天 watch/发送、审批/提问、文件预览、终端。
- 后续增量与 WIP 以 `docs/FEATURES.md` 的状态列为准；本节不再维护逐项清单。
- 构建链见 `docs/BUILD.md`：AGP 9 兼容钉版 + 本地 engine Maven 仓。

## 10. 非目标实现说明

不做 i18n：不存在 locale provider/ARB；所有文案为中文常量。保留 `flutter_localizations` 仅为
Material 组件（日期/选择器）中文，`supportedLocales` 固定 `zh_CN`。
