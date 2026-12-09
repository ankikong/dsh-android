# 协议调用与探针

**用途**：改 `dsh_client` 调用、排查 Host 能力差异、升级 vendored client 前读。完整参考是 `docs/API_COOKBOOK.md`（行号会漂）；本文件只给本仓库的调用位置、坑和验证手段。

## 1. 版本与事实源

- vendored 客户端：`third_party/dsh_client`（包版本 0.1.0，来自 dsh-Go commit `da5877f1`，见其 `README.md`）。
- 包自述验证过 DSH 0.2.0-rc.2 / 0.2.1-rc.2；本 app 最近实测 DSH 0.2.3-alpha.4（`docs/TESTING.md`）。协议**没有版本协商**，Host 的实际回答为准。
- 改之前先读 `docs/API_COOKBOOK.md` 对应节；本文件只补充本仓库用法。所有 API 从一行导入即可：`import 'package:dsh_client/dsh_client.dart';`（terminal/files/workspace 等是 extension，导入后自动可见）。

## 2. 在 App 里怎么拿 client

在 `lib/state/` 的 provider 里：

```dart
final conn = ref.watch(connectionProvider).value;
final client = conn?.client;
if (client == null) throw StateError('未连接主机');
```

- 页面不直接拿 `DshClient`，也不缓存跨主机；只 watch 对应 state provider。
- `lib/client/connection.dart` 负责把 HTTP/传输错误映射成 `ConnectionFailure`（中文 `message` + 下一步 `hint`，detail 已脱敏）；业务错误要自己变成可行动文案，不要静默吞。
- 业务/网关错误常见是 **HTTP 200 + `ok:false`**；只有认证/围栏/路由错误才是 4xx/5xx。不要只判状态码。

## 3. 能力探测

| 能力 | 怎么探测 | 缺失/降级 |
|---|---|---|
| 模型目录 | `client.listModels()`；404 时 `rpc.call('models/catalog')` 后 `ModelCatalog.fromJson`（`lib/state/models.dart`） | 显示错误/空目录，不伪造 |
| 归档集合/工作区 | `client.watchWorkspaces()` 第一帧；**没有** `listWorkspaces()` | 没有归档信息时按空处理并提示 |
| 永久删除会话 | `client.supportsSessionDeletion()` | 只提供归档，不静默降级 |
| 工作区上传 | `uploadWorkspaceFile()` 在普通 HTTP 直连抛 `WORKSPACE_UPLOAD_UNSUPPORTED` | 用 `uploadFile()` 传附件到会话 |
| 交付文件卡 | `deliverables/presented` durable 事件 | 没有事件就没有卡片 |
| 终端 | `listTerminals` → 需要时 `createTerminal` → `attachTerminal`（cookbook §8） | 能力缺失给空态/错误 |
| 会话模式 | `client.listAgentPresets()`；内置预设名由客户端补 | 不伪造自定义预设 |

## 4. 协议坑（按踩中概率）

| 坑 | 正确理解 | 本仓库落点 |
|---|---|---|
| `ApprovalDecision.pass` | wire 是 `{kind:'next'}`，把回答权让给其他客户端/下一个应答者，**不是永久允许** | `lib/state/chat.dart`、`docs/ARCHITECTURE.md` §4.3 |
| `readFile()` | 流式回调，不返回完整 bytes | 要完整内容用 `readFileBytes()`；预览见 `lib/state/files.dart` |
| `uploadFile()` | 给下一条 prompt 的附件 staging，不是工作区文件 | 发送流程见 `docs/ARCHITECTURE.md` §4.2 |
| `listSessions()` | 含归档 + subagent | 归档来自 `watchWorkspaces()`；subagent 按 `isSubagent` 折叠 |
| 删除会话 | 没有 `session/delete` RPC | 只有 dsh-go bridge；见能力表 |
| 业务错误 | HTTP 200 + `ok:false` | 看错误体文案，不要只判状态码 |
| `hostHeader` | 代理改写 Host 时使用；cookie 绑定到该 authority | 改地址按重新配对处理；改 header 后确认 cookie 仍匹配同一 authority |
| `todos`/`goal` | 读 `transcript.todos` / `transcript.goal` | 读 `transcript.projections` 会停在旧快照 |
| 模型目录 | `session/modelCatalog` 在 0.2.3-alpha.4 返回 404 | `models/catalog` 回退在 `lib/state/models.dart` |

## 5. 探针

探针只用于开发验证，不落盘凭据。先起一个临时 `dsh web`（loopback + 临时 `DSH_HOME`），把启动行放进环境变量，避免把 token 放进命令历史或文档：

```bash
export DSH_PROBE_URL='dsh web: http://127.0.0.1:PORT/?token=…'
```

| 探针 | 证明什么 |
|---|---|
| `dart run tool/probe.dart` | 登录/mux/会话/模型目录；连接层改动先用它 |
| `dart run tool/chat_probe.dart` | 建会话 → watch → prompt → 事件/转录摘要 |
| `dart run tool/mock_openai_server.dart --port 18080` | 本地 OpenAI 兼容 mock：文本、bash 工具、提问、交付、慢流 |
| `dart run tool/mock_model_probe.dart` | provider 配置 → 模型目录 → 流式回复 |
| `dart run tool/interaction_probe.dart` | 流式 → bash/审批 → 提问 → 停止（需先起 mock） |
| `dart run tool/deliverables_probe.dart` | `present` → `deliverables/presented` → 卡片折叠（需先起 mock） |
| `dart run tool/inspect_session.dart <url> …` 等 | 只读查看会话/事件/投影/图片/entry，调试 UI 数据源 |

`probe`、`chat_probe`、`mock_model_probe`、`interaction_probe`、`deliverables_probe` 都支持第一个参数或 `DSH_PROBE_URL`；`inspect_*` 直接把地址作为参数。

mock 流程示例：

```bash
dart run tool/mock_openai_server.dart --port 18080
# 另一个终端
export DSH_PROBE_URL='dsh web: http://127.0.0.1:PORT/?token=…'
dart run tool/interaction_probe.dart
```

mock 按最后一条用户消息选场景（`run`/`ask`/`deliver`/`slow`，其他回短文本）；`deliver` 会在临时目录写文件，验证完可清掉。真实模型/真实 token 只在用户明确提供时使用；不要把 key 写进仓库、探针或文档。

## 6. 升级 dsh_client

1. 记录当前版本与来源（`third_party/dsh_client/README.md`）。
2. 从 dsh-Go 重新复制 `packages/dsh_client/lib`，保留本地修改说明。
3. `dart analyze third_party/dsh_client`；`flutter analyze && flutter test`。
4. 起临时 Host 跑 `probe`、`chat_probe`，再按 `docs/TESTING.md` §4 跑 1–7 项。
5. 更新 `docs/API_COOKBOOK.md` 的差异、`docs/CHANGELOG.md`；难回退的协议变化新增 ADR。

不要直接改 vendored client 来适配 UI；先确认是 Host 差异还是客户端缺能力。若确需本地补丁，在 `third_party/dsh_client/README.md` 记「改了什么、为什么、上游是否已修」。
