# dsh_client API Cookbook（远程直连 `dsh web`）

本文只覆盖新 Flutter 远程客户端需要的纯 Dart 层：**连接/cookie、会话、聊天、发送、审批/提问、模型、工作区、文件、终端、错误**。companion / tavern / speech / phone / remote 等不写。

**源码范围**：`third_party/dsh_client/lib`（vendored 自 `dsh-Go/packages/dsh_client`，commit `da5877f1`）。包自述验证版本为 DSH `0.2.0-rc.2` / `0.2.1-rc.2`（`third_party/dsh_client/pubspec.yaml:1-9`、`third_party/dsh_client/lib/dsh_client.dart:1`）；源码注释里另有 0.2.2 的兼容说明，遇到版本差异以实际 Host 回答为准。

**引用约定**：下文 `文件:行号` 都相对仓库根。`third_party/dsh_client/lib/src/` 下的文件会写成 `src/xxx.dart:行号`；`third_party/dsh_client/lib/dsh_client.dart` 会写成 `dsh_client.dart:行号`。所有 API 通过一行导入即可使用：

```dart
import 'package:dsh_client/dsh_client.dart';
```

导出清单见 `dsh_client.dart:16-66`。`terminal`、`files`、`workspace`、`workspaces`、`session_deletion` 都是 `DshClient` 的 extension，导入包后自动可见（`dsh_client.dart:55-64`）。

---

## 0. 先看结论（容易踩的坑）

| 结论 | 依据 |
|---|---|
| 没有 `DshClient.listWorkspaces()`。工作区列表来自 `watchWorkspaces()` 的第一帧 `WorkspaceBaseline`。 | `src/session_api.dart:901-903`；`src/models.dart:915-950` |
| 没有 `session/delete` RPC。永久删除只有 dsh-go Host 的可选 bridge：`GET /dsh-go/v1/sessions/deletion` + `POST /dsh-go/v1/sessions/delete`。 | `src/session_deletion_api.dart:12-69` |
| `ApprovalDecision.pass` 不是“永久允许”。它是 `{kind: 'next'}`，把回答机会让给其它客户端/下一个应答者。 | `src/models.dart:987-1001`；`src/session_api.dart:679-683` |
| `uploadFile()` 是“给下一条 prompt 用的附件 staging”；`uploadWorkspaceFile()` 只支持带 `WorkspaceUploadCarrier` 的通道，普通 HTTP 直连会抛 `WORKSPACE_UPLOAD_UNSUPPORTED`。 | `src/session_api.dart:301-319`；`src/workspace_upload.dart:11-20` |
| `readFile()` 是**流式回调**（不会返回完整 bytes）；要完整 bytes 用 `readFileBytes()`。 | `src/files_api.dart:90-135`、`225-229` |
| `listSessions()` 返回**包含归档和 subagent** 的全部会话；归档集合要另外从 `watchWorkspaces()` 拿。 | `src/session_api.dart:327-334`；`src/models.dart:602-606` |
| 业务/网关错误通常是 **HTTP 200 + `ok:false`**，不会表现为 4xx；只有认证/围栏/路由拒绝才是 HTTP 状态码。 | `src/carrier.dart:125-139`；`src/errors.dart:48-65` |
| Host 围栏默认只认 loopback 或 `--trusted-host` 的 `Host`；代理改写 `Host` 时用 `hostHeader`，但 cookie 会绑定到该 authority。 | `src/connection.dart:194-201`、`276-280`、`318-346`、`689-698` |

---

## 1. 连接与 cookie

### 1.1 `DshClient.connect` 的参数

签名（`src/session_api.dart:198-239`）：

```dart
static Future<DshClient> connect({
  Uri? baseUri,
  String? token,
  String? launchUrl,
  DshCookie? cookie,
  String? hostHeader,
  MuxOptions muxOptions = const MuxOptions(),
  DshTracer? tracer,
  bool backgroundSessionLists = false,
  bool backgroundLists = false,
  bool startMux = true,
  Duration readyTimeout = const Duration(seconds: 20),
}) async
```

| 参数 | 含义 | 源码依据 |
|---|---|---|
| `baseUri` | Host 根地址，只接受 `http`/`https`；规范化会去尾斜杠，保留 mount path。 | `src/connection.dart:700-709` |
| `token` | launch token。与 `launchUrl` 同时给时，显式 `token` 优先。 | `src/session_api.dart:211-218` |
| `launchUrl` | 接受整行 `dsh web: http://…?token=…` 或裸 URL；必须有 `token` query。 | `src/connection.dart:64-86` |
| `cookie` | 已持久化的 cookie，用于免 token 连接。 | `src/connection.dart:22-62` |
| `hostHeader` | 覆盖 `Host` 头（`host:port`），默认用 `baseUri` 的 authority。 | `src/connection.dart:202-228`、`689-698` |
| `muxOptions` | mux 的 ready 超时、ping、重连退避。 | `src/mux.dart:77-104` |
| `tracer` | 可选 wire trace，生产不要开。 | `src/connection.dart:109`、`584-586` |
| `backgroundSessionLists` / `backgroundLists` | 把只读列表解码 offload 到 isolate；默认 `false`，不影响协议。 | `src/session_api.dart:259-280` |
| `startMux` | `true` 时 connect 期间等首个 mux ready generation。 | `src/session_api.dart:233` |
| `readyTimeout` | 等 ready 的总超时，默认 20 秒；失败会 `close()` 后重抛。 | `src/session_api.dart:233-238` |

连接顺序（`src/session_api.dart:211-239`）：

1. `launchUrl` 解析出 `baseUri`/`token`（显式参数优先）。
2. 创建 `DshConnection(baseUri, hostHeader: hostHeader, cookie: cookie, tracer: tracer)`。
3. 有 `token`：`connection.login(token)`；否则必须有 `cookie`，没有就 `ArgumentError`。
4. `startMux` 为真：`mux.ready(timeout: readyTimeout)`。
5. 任一步失败：`client.close()` 后重抛。

`connectCarrier` 是给非 HTTP carrier 的版本，默认 `readyTimeout` 30 秒（`src/session_api.dart:241-257`）。`DshClient.withCarrier` 不会主动连接，直到第一次调用或 `mux.ready()`（`src/session_api.dart:185-192`）。

如果自己要传 `HttpClient`、自定义超时或 tracer，直接用 `DshConnection` + `DshClient(connection)`，再手动 `login` / `ready`：

```dart
final connection = DshConnection(
  baseUri,
  hostHeader: hostHeader,
  cookie: savedCookie,
  connectTimeout: const Duration(seconds: 10),
  requestTimeout: const Duration(seconds: 120),
);
final client = DshClient(connection, muxOptions: const MuxOptions());
```

`DshConnection` 的完整参数见 `src/connection.dart:202-222`。

### 1.2 `DshConnection.login` 与 cookie 生命周期

`login` 的 wire 行为（`src/connection.dart:318-346`）：

- 只发 `GET /?token=<launch token>`，不跟随 redirect（`followRedirects: false`）。
- 期望 Host 返回 `303`/`302` + `Set-Cookie: dsh-auth-…=v1.…; Max-Age=2592000; Path=/; HttpOnly; SameSite=Strict`。
- wrong token / 旧进程 token / 错误 host:port → `401`，抛 `DshHttpException(401, 'launch token rejected …')`。
- 非 303/302 → `DshHttpException`。
- 重定向里没有 `dsh-auth-` cookie → `DshProtocolException('login redirect carried no dsh-auth cookie')`。
- 成功后设置 `connection.cookie = minted` 并返回。

Cookie 的语义（`src/connection.dart:22-62`）：

| 字段/行为 | 说明 |
|---|---|
| `name` | `dsh-auth-<base64url(sha256(authority))>` |
| `value` | `v1.<payload>.<signature>`，对客户端不透明 |
| `authority` | 绑定时的 `host:port`，请求必须使用这个 `Host` |
| `expiresAt` | 由 `Max-Age` 或 `Expires` 解析；可能为 `null` |
| `isExpiredAt(now)` | 本地判断是否过期；过期不等于 Host 一定拒绝，但应重新登录 |
| `header` | 实际发送的 `name=value` |
| 有效期 | 默认 30 天；只要 `DSH_HOME` 不变，`dsh web` 重启后仍有效 |
| launch token | 每次 `dsh web` 进程启动都可能变化；不要持久化当长期凭据 |

**持久化建议**：cookie 是 bearer credential，放 secure storage，不要放日志/普通 prefs。登录成功后：

```dart
final cookie = client.connection.cookie;
if (cookie != null) {
  await secureStorage.write(key: 'host.<id>.cookie', value: jsonEncode(cookie.toJson()));
}
```

`DshCookie.toJson()` 产生：

```json
{
  "name": "dsh-auth-…",
  "value": "v1.…",
  "authority": "dsh.example.com:8443",
  "expiresAt": 1760000000000
}
```

`expiresAt` 只在非空时写入（`src/connection.dart:53-58`）。恢复：

```dart
final saved = DshCookie.fromJson(
  jsonDecode(await secureStorage.read(key: 'host.<id>.cookie')) as Map<String, Object?>,
);
```

`fromJson` 对缺失字段是宽容的（`asString(...) ?? ''`、`asEpochMs(...)`，`src/connection.dart:32-37`）。

**下次连接**：

1. 读取 cookie；如果 `isExpiredAt(DateTime.now())` 为真，直接丢弃并走 token。
2. 校验 `cookie.authority == connection.authority`（`src/connection.dart:276-280`）。authority 不一致时不必发请求，必然 401。
3. `DshClient.connect(baseUri: baseUri, cookie: saved, startMux: true)`。
4. 如果抛 `DshHttpException(401)`：用新 token 重新 `DshClient.connect(baseUri: baseUri, token: token)`，成功后保存新 cookie。
5. 如果是 403：不要拿 token 盲目重试，先检查 Host/Origin 围栏（见 1.4）。

**运行中 cookie 失效**：mux 会进入 `DshConnectionState.unauthorized`（HTTP 401/403  upgrade 失败，`src/mux.dart:289-299`），`watch()` 会等下一个 generation（`src/session_api.dart:1152-1159`）。重新登录应在同一个 connection 上做：

```dart
await client.connection.login(freshToken); // 覆盖 connection.cookie
client.mux.reconnect();                    // 清退 unauthorized，立即重连
```

`reconnect()` 的说明见 `src/mux.dart:198-215`。登录成功后也可以再 `mux.ready()` 等 ready。

**健康检查**：`DshConnection.checkHealth({Duration? timeout})` 发 `GET /`，返回：

- `DshHealth.ok`：200，cookie 有效。
- `DshHealth.unauthorized`：401/403。
- `DshHealth.unreachable`：连接失败/超时/其它状态。

见 `src/connection.dart:348-364`。适合把“网络不可达”和“cookie 失效”区分开。

### 1.3 `hostHeader` 要不要

`DshConnection` 的类注释（`src/connection.dart:194-201`）明确：

- Host 的围栏要求 `Host` 是 loopback 或启动时 `--trusted-host` 列出的值。
- 拒绝与 `Host` 不一致的 `Origin`，以及 `sec-fetch-site: cross-site`。
- 本客户端从不主动加 `Origin`；`dart:io` 默认也不加。

因此：

| 部署 | 是否需要 `hostHeader` |
|---|---|
| 远程域名直接到 `dsh web`，`dsh web --trusted-host dsh.example.com`，TLS 证书匹配 | **不需要**。Dart 会用 URL 的 authority 作为 `Host`。 |
| 反向代理/隧道把 `Host` 改写成了 Host 不认识的值 | 需要，设成 Host 信任的 `host:port`（例如 `127.0.0.1:3080` 或 `dsh.example.com:443`），并且代理要把请求送到 Host。 |
| 反代保留公开域名，但 Host 没加 `--trusted-host` | 可以显式把 `hostHeader` 设成 loopback/trusted 值（Host 只检查这个头），但这依赖代理保留该头，且要与 cookie authority 一致；更稳妥的是给 Host 加 `--trusted-host` 或修正代理的 Host/Origin 策略。 |

注意两点：

1. `authority = hostHeader ?? baseUri.authority`（`src/connection.dart:276-280`）。cookie 的 `authority` 也是这个值（`login` 解析 `Set-Cookie` 时传入，`src/connection.dart:336-340`）。**登录、后续连接必须使用同一个 `hostHeader`**；中途改值会让旧 cookie 变成另一个 authority 的凭据。
2. `_applyHost` 解析 `hostHeader` 时，没有端口就按 `80` 处理（`src/connection.dart:689-698`）。远程 HTTPS 建议显式写 `dsh.example.com:443`，避免歧义。

### 1.4 超时、startMux 与 ready

有两层不同的“ready”：

| 层 | 默认值 | 作用 | 依据 |
|---|---|---|---|
| `MuxOptions.readyTimeout` | 15 秒 | 每次 socket 打开后，等 `$events` 的第一帧 `ready`；超时关闭 socket 并按退避重连。 | `src/mux.dart:77-104`、`329-337` |
| `DshClient.connect(readyTimeout:)` | 20 秒 | 从调用 connect 到拿到第一个 generation 的总等待；超时抛 `DshTransportException` 并关闭 client。 | `src/session_api.dart:198-238` |
| `connectCarrier(readyTimeout:)` | 30 秒 | 同上，非 HTTP carrier。 | `src/session_api.dart:243-257` |
| `DshConnection.connectTimeout` | 10 秒 | TCP/WS 连接建立。 | `src/connection.dart:202-222` |
| `DshConnection.requestTimeout` | 120 秒 | 普通 HTTP 请求。 | 同上 |

`mux.ready()` 的行为（`src/mux.dart:172-196`）：

- 已有 generation：立即返回。
- 未连接：开始连接并等待；`timeout` 到期抛 `DshTransportException('no ready Host generation within …')`。
- state 为 `unauthorized`：立即抛 `lastError`，不会一直等。
- 失败后是否重试由 `MuxOptions.autoReconnect`（默认 true）和 `retryCaps` 控制（`src/mux.dart:77-104`、`284-305`、`444-460`）。

`startMux: false` 的用法：只做 HTTP 会话列表/改名等 unary RPC 时可以先不连 mux；但 `watch()`、`watchWorkspaces()`、`hostEvents`、审批都需要 mux，第一次调用/`ready()` 时会自动连（`src/mux.dart:220-232`、`src/session_api.dart:185-192`）。

`$events` 的 `ready` 是 generation 的起点；ready 之前的请求不会丢，但**断线期间的一次性通知不会重放**，pending waterfall（审批/提问）会用原 `eventId` 重投（`src/mux.dart:24-28`、`356-413`）。

后台通知（`lib/ui/shell/notification_watcher.dart`）直接订阅 `hostEventsProvider`
（`client.hostEvents`），按 `sessionId` 从会话目录取标题；审批/提问 waterfall 重投时用
`eventId` 去重。结束通知只用 `api-session/status` 的 `running→false` 轻量语义，不读会话
转录，因此没有完成原因和用时。

### 1.5 `close`

`DshClient.close()`（`src/session_api.dart:926-929`）：

```dart
await mux.close();
await carrier.close();
```

- `DshMux.close()`：停止重连、让所有逻辑流以 `DshClosedException` 失败、关闭 `states`/`hostEvents`/`generations` 广播、关闭底层 link（`src/mux.dart:241-268`）。
- `DshHttpCarrier.close()` → `connection.close()`：关闭 WebSocket/HTTP 连接池（`src/carrier.dart:195-196`、`src/connection.dart:576-580`）。
- `DshConnection.close` 只关闭**自己创建的** `HttpClient`；如果构造时传入了外部 `httpClient`，外部 client 不会被关闭（`src/connection.dart:213-214`、`576-580`）。
- close 后不能复用；需要重新 `DshClient.connect`。终端 attachment 会因 mux 关闭而收到 close/error，但 Host 侧 PTY 不会因此被杀（见第 8 节）。

---

## 2. 会话

### 2.1 方法总表

| 方法 | wire | 返回 | 关键语义 |
|---|---|---|---|
| `listSessions()` | `session/list` | `Future<List<SessionSummary>>` | 全部会话，含归档与 subagent；Host 顺序，注释称 newest first。`src/session_api.dart:327-334` |
| `createSession({cwd, workspaceId, agentPreset, sessionId})` | `session/create` | `Future<SessionCreated>` | `workspaceId` 优先；只传 `cwd` 是未分组目录；`sessionId` 用于 adopt/resume。`src/session_api.dart:336-353` |
| `renameSession(id, title)` | `session/rename` | `Future<String>` | 返回 Host 归一化后的 title；会固定标题，停止自动命名。`src/session_api.dart:375-383` |
| `archiveSession(id, {stopActivity})` | `workspace/archiveSession` | `Future<List<String>>` | 返回**完整归档集合**；运行中的会话在 `stopActivity:true` 时停止工作。`src/session_api.dart:355-364` |
| `unarchiveSession(id)` | `workspace/unarchiveSession` | `Future<List<String>>` | 返回完整归档集合。`src/session_api.dart:366-373` |
| `searchSessions(query)` | `session/search` | `Future<List<({String sessionId, String snippet})>>` | 只取 items。`src/session_api.dart:403-428` |
| `searchSessionsPage(query)` | 同上 | `({items, hasMore})` | 最多 20 条，`hasMore` 表示 Host 截断。 |
| `projections(id)` | `session/projections` | `Future<SessionProjections?>` | 非激活读取；未知会话返回 `null`。`src/session_api.dart:395-401` |
| `watchWorkspaces()` | `workspace/follow` | `Stream<WorkspaceUpdate>` | 工作区、归档集合、置顶集合的实时源。`src/session_api.dart:901-903` |
| `watchSessionControl()` | `session/control` | `Stream<SessionControlUpdate>` | 所有 resident session 的 projection 基线+增量。`src/session_api.dart:905-924` |
| `createWorkspace(path)` | `workspace/create` | `({Workspace workspace, bool created})` | 新建工作区。`src/session_api.dart:872-879` |

### 2.2 `SessionSummary` 结构

`src/models.dart:602-681`：

| 字段 | 类型/含义 |
|---|---|
| `sessionId` | string |
| `updatedAt` | `DateTime`，来自 epoch ms |
| `running` | Host 当前是否在跑 turn |
| `blank` | 还没有 turn（“New session”） |
| `agentAvailable` | Host 是否持有 live Agent |
| `cwd` | 可选，工作目录 |
| `parentSessionId` | 可选，subagent 的父 |
| `origin` | `'subagent'` 时为子会话 |
| `projections` | `SessionProjections`，可能是 cached/partial 的提示 |
| `projectionsKind` | `cached` / `sequenced` 等 |
| `raw` | 原始 JSON，兼容新字段 |

便捷 getter：

- `title` → `projections.title`
- `isSubagent` → `origin == 'subagent'`

**过滤显示**：`listSessions()` 不替你过滤归档，也不折叠 subagent。UI 应：

1. `listSessions()` 得到全部。
2. 从 `watchWorkspaces()` 的 `WorkspaceBaseline.archivedSessionIds` 得到归档集合。
3. 过滤 `session.isSubagent` 与归档 id。

归档集合是**完整集合**而不是 delta（`src/models.dart:967-971`），所以每次收到 `WorkspaceArchivedUpdate` 要整体替换，不要 add。

### 2.3 新建、改名、归档

`createSession`：

```dart
final created = await client.createSession(
  workspaceId: workspaceId, // 绑定工作区，path 会成为 cwd
  // cwd: '/srv/project',   // 或只给目录，不分组
  agentPreset: 'default',   // 可选
);
final sessionId = created.sessionId;
```

- `cwd`、`workspaceId`、`agentPreset`、`sessionId` 都不给时，Host 用 `dsh web` 进程的 cwd（`src/session_api.dart:336-340`）。
- 传 `sessionId` 是 adopt/resume 已存会话；另一个进程持有 writer 时会得到 `session/writer-held`（同上）。
- 复用空白会话：`sessionId` 指向同 cwd、还没开始第一轮的会话时，Host 直接复用；
  已归档或已有 `turn/start` 时 Host 会另建一条，返回的 id 与传入不同。cwd 不一致会
  返回 `session/conflict`。本 app 在 `reusableBlank` 里按工作区/cwd 匹配，收到
  `session/conflict` 时退回普通新建。
- 返回 `SessionCreated(sessionId, agentPreset)`（`src/models.dart:683-687`）。

归档：

```dart
final archived = await client.archiveSession(id, stopActivity: true);
// archived 是完整集合，直接替换本地 archivedSessionIds
final after = await client.unarchiveSession(id);
```

`stopActivity` 为 null 时不下发该字段，由 Host 决定（`src/session_api.dart:357-362`）。

改名返回 Host 归一化后的 title；UI 以返回值为准（`src/session_api.dart:375-383`）。

### 2.4 永久删除（可选能力）

**重要**：这个客户端没有 `session/delete`。删除是 dsh-go Host 的可选 bridge，stock/旧 Host 不支持；源码明确要求“绝不能 fallback 成归档”（`src/session_deletion_api.dart:1-3`）。

```dart
final supported = await client.supportsSessionDeletion();
if (supported) {
  await client.deleteSessionPermanently(sessionId);
}
```

`supportsSessionDeletion`（`src/session_deletion_api.dart:22-32`）：

- 只对 `DshHttpCarrier` 有效；其它 carrier 直接 `false`。
- `GET /dsh-go/v1/sessions/deletion`，超时默认 8 秒。
- 404/405/501 → `false`。
- 200 且 `content-type: application/json`、`version == 1`、`supported == true` → `true`。
- 其它状态 → `DshHttpException`。

`deleteSessionPermanently`（`src/session_deletion_api.dart:38-69`）：

- 先校验 `sessionId`（非空、≤256、无控制字符）。
- `POST /dsh-go/v1/sessions/delete`，body `{"sessionId":"…"}`，不跟随 redirect，默认 30 秒。
- 成功要求 HTTP 200 + `deleted: true` + `sessionId` 回显一致；否则 `DshProtocolException`。
- 非 200：若 body 有 `error.code`，抛 `DshRemoteException(code)`；404/405/501 抛 `DshRemoteException('unavailable')`；其它 `DshHttpException`。
- 不会重试；丢响应后结果未知。
- Host 会一并删除 chat 启动的 subagent 会话（注释，`src/session_deletion_api.dart:34-35`）。

UI 应在确认框里明确“永久删除不可恢复”，并在不支持时隐藏/禁用该操作，不要拿归档冒充删除。

### 2.5 搜索

`searchSessions` / `searchSessionsPage`（`src/session_api.dart:403-428`）：

- Host 对当前 user/assistant 文本做排名；**每个会话最多一个 hit**，按最佳匹配排序。
- snippet 是 whitespace-normalized 的纯文本，最多 240 code points。
- 最多 20 条；Host 截断时 `hasMore=true`。
- 匹配是 FTS5 `unicode61` token/phrase；CJK 查询只能命中标点之间的整段（源码注释）。
- 索引在 Host 上是 opt-in；stock `dsh web` profile 以 `openAt: never` 挂载，调用会失败为 `gateway/internal`（“session search is disabled …”）。
- 空 query 或 >500 字符 → `gateway/bad-request`。

因此搜索要：

1. 捕获 `DshRemoteException`，只有 `gateway/internal` 且 message 含 disabled 时显示“此 Host 未启用搜索”。
2. 不要因为搜索失败就让会话列表不可用。

### 2.6 `SessionProjections`

`projections(sessionId)` 是不激活 Agent 的读取；未知会话返回 `null`（`src/session_api.dart:395-401`）。结构见 `src/models.dart:545-600`：

| getter | 内容 |
|---|---|
| `title` | 标题 |
| `agentPreset` | preset |
| `permissionPreset` | `read-only` / `workspace-write` / `danger-full-access` / `auto` / `custom` |
| `lastUsedModel` | 上次请求用的 `ModelSelection` |
| `nextModel` | 下一次请求会用的 model（fallback 到 lastUsed） |
| `todos` | `List<TodoItem>` |
| `blank` | sessionListMetadata.blank |
| `queuedMessages` | inbox 的 `next-turn` + `next-step` 消息 |
| `inbox` | `{'next-turn': [...], 'next-step': [...]}` |
| `tokenUsage` | 原始 map：`uncachedInputTokens` / `cacheReadTokens` / `cacheWriteTokens` / `outputTokens`，均为会话累计值 |
| `imageLimits` | 原始 map，图片数量/大小限制 |
| `withValue(key, value, seq)` | 合并 `session/control` 的一帧，旧 seq 不覆盖 |

`SessionSummary.projections` 是列表行的**部分/可能过期**的 hints；聊天页/设置页需要准确值时调 `projections(sessionId)` 或用 `watchSessionControl()`。

`tokenUsage` 由 Host 的 token-meter 折叠每个 Assistant settlement 的 provider 原始 usage
（`dsh-token-meter`: `inputTokens` → `uncachedInputTokens`，`cacheReadTokens` /
`cacheWriteTokens` 原样，retry 的 `llm/retry-started` 会替换上一次尝试而不是叠加）。字段可以缺席，本 app 缺省成 0；
`cacheReadTokens` / `cacheWriteTokens` 全 0 时既可能没有缓存流量，也可能 provider 不报缓存，无法区分。

派生值在客户端算（与 DSH Web 统计页 `cacheHit` 同式）：

- 输入 = `uncachedInputTokens + cacheReadTokens + cacheWriteTokens`（`SessionUsage.input`）。
- 缓存命中率 = `cacheReadTokens / 输入`；分母含缓存读，天然在 (0, 1]。
- 上下文压力分母是 `contextPressure.contextWindow`（`request/context` 报），不是 `tokenUsage`。

### 2.7 `watchWorkspaces()`：工作区与归档集合

返回 `Stream<WorkspaceUpdate>`，每个 generation 重新打开，**第一帧一定是 `WorkspaceBaseline`**；baseline 替换旧状态（`src/session_api.dart:901-903`、`src/models.dart:915-950`）。

帧类型（`src/models.dart:916-981`）：

| 类型 | 字段 | 语义 |
|---|---|---|
| `WorkspaceBaseline` | `workspaces`, `archivedSessionIds`, `pinnedSessionIds` | 完整基线，替换旧状态 |
| `WorkspaceUpsert` | `workspace` | 新增/更新一个工作区 |
| `WorkspaceRemoved` | `workspaceId` | 删除工作区 |
| `WorkspaceOrder` | `workspaceIds` | 完整顺序 |
| `WorkspaceArchivedUpdate` | `archivedSessionIds` | **完整归档集合**，替换 |
| `WorkspacePinnedUpdate` | `pinnedSessionIds` | 完整置顶集合，替换 |
| `UnknownWorkspaceUpdate` | `raw` | 未知帧；`type == 'replace'` 时可交给 `workspaceReplaceFrame()` 解析成 baseline |

`workspaceReplaceFrame()` 在 `src/workspaces_api.dart:186-194`，用于 non-owner Peer 的 access 变化 `replace` 帧。

`Workspace` 结构（`src/models.dart:883-913`）：

```dart
workspaceId, path, title, sessionIds, createdAt?, updatedAt?
```

`sessionIds` 是用 `workspaceId` 创建的会话；只传 `cwd` 的会话不会出现在这里（`src/workspaces_api.dart:8-10`）。

**工作区列表**：没有 `listWorkspaces()`。首帧 baseline 就是列表；后续按 upsert/remove/order 维护。若 UI 必须在首屏阻塞拿一次列表，可以只取第一帧 baseline 后取消订阅；但正常情况下应保持长订阅，断线重连时 baseline 会再来一次并整体替换。

**新建工作区**：

```dart
final result = await client.createWorkspace('/srv/project');
// result.workspace.workspaceId / path / title
// result.created 是 Host 报告的是否新建
```

见 `src/session_api.dart:872-879`。

**其它工作区操作**（`src/workspaces_api.dart:109-181`）：

| 方法 | wire | 备注 |
|---|---|---|
| `browseDirectory([path])` | `directoryPicker/list` | 目录选择器，返回 `DirectoryLevel` |
| `createDirectory(parent, name)` | `directoryPicker/createDirectory` | 返回绝对路径；`name` 必须是单个 path segment |
| `renameWorkspace(id, title)` | `workspace/rename` | 返回更新后的 `Workspace` |
| `deleteWorkspace(id)` | `workspace/delete` | 只删注册，不删目录/会话 |
| `moveWorkspace(id, {beforeId})` | `workspace/insertBefore` | 返回完整顺序 |
| `pinSession(id)` / `unpinSession(id)` | `workspace/pinSession` / `unpinSession` | 返回 pin 集合；归档会清 pin |

错误码常量在 `WorkspaceErrors`（`src/workspaces_api.dart:89-107`）：`workspace/invalid-path`、`workspace/name-conflict`、`workspace/not-found`、`directory-picker/unavailable`、`directory-picker/unreadable`、`directory-picker/exists`、`directory-picker/create-failed`。

### 2.8 `watchSessionControl()` 与会话列表增量

`watchSessionControl()`（`src/session_api.dart:905-924`）返回：

- `SessionControlBaseline(Map<String, SessionProjections>)`：每个 generation 的完整基线，替换旧值。
- `SessionControlProjection(sessionId, key, value, seq)`：单 key 增量；0.2.2 会用 `changes` 列表批量发多个 key。

适合维护“所有会话的 running / 标题 / model / 权限”等投影。注意 `_resilient` 在断线后会重开，baseline 会再来；baseline 表示该 generation 的完整投影，旧值应被替换。本 app 的**会话目录**只把 `title`、`agentPreset`、`modelSelection`、`sessionListMetadata`、`permissions` 合进列表；`contextPressure` 等逐 token 投影不合并，否则侧栏会在流式输出时反复重建。

打开中的**聊天页**另订一份 `watchSessionControl()`（`ChatController`）：`watch()` 的 `session/follow` 快照只在订阅时给一次投影，之后 Host 只推增量帧，所以圆环/用量弹层必须把 `tokenUsage`、`contextPressure`、`contextBreakdown`、`sessionStats` 叠到快照上（`lib/state/usage.dart` 的 `LiveUsageProjections`）。帧按 `seq` 与快照的 `asOfSeq` 比较：只有更新的帧生效，重连基线不会把新值盖回去。会话目录与聊天页各读各的，互不重建。

### 2.9 `hostEvents`：`$events` 的会话/状态事件

`client.hostEvents` 是 `mux.hostEvents`（`src/session_api.dart:321-322`），广播但**不重放**（`src/mux.dart:140-153`）。与列表相关的事件：

| 事件 | 字段 | 用途 |
|---|---|---|
| `SessionAddedEvent` | `summary` | 新建/adopt；可能发两次（源码注释） |
| `SessionRemovedEvent` | `sessionId` | 从列表移除 |
| `SessionStatusEvent` | `sessionId`, `running` | 运行状态 |
| `SessionActivityEvent` | `sessionId`, `updatedAt` | 最近活动时间 |
| `SessionErrorEvent` | `sessionId`, `message` | toast/banner |
| `SettingsUpdatedEvent` | `namespace`, `revision` | Host 设置文档变化；按 `namespace` 重读对应设置 |

解析见 `src/models.dart:2029-2058`。这些事件不包含“归档”信息；归档仍然走 `watchWorkspaces()`。

### 2.10 Agent 预设（模式）

`dsh_client` 的 `features_api` / `editors_api` 已经封装：

```dart
Future<List<AgentPresetInfo>> listAgentPresets();
Future<String> selectAgentPreset(String sessionId, String preset);
Future<SessionCreated> createSession({String? agentPreset, ...});
```

| API | wire | 语义 |
|---|---|---|
| `listAgentPresets()` | `agentPresets/list` | 内置 `standard`/`ptc`/`minimal`/`cordis` 只返回 id（`name`/`description` 为 null），客户端要补中文名；`isDefault` 是 Host 当前的新任务默认值。 |
| `selectAgentPreset()` | `agentPresets/select` | 只对**空白会话**有效；会话第一轮开始后返回 `agent-preset/locked`（“This session has already started”）。 |
| `createSession(agentPreset:)` | `session/create` | 创建时可直接指定模式；不传则用 Host 默认值。 |

会话的当前模式在投影 `agentPreset`；是否还没开始看 `sessionListMetadata.blank`。注意
`SessionSummary.blank` 是 `session/list` 的**顶层字段**，不是每次都由投影重算；合并
`session/control` 时必须用 `sessionListMetadata.blank` 同步它，否则已开始的会话会一直按
“空白会话”处理（模式胶囊不会锁）。`session/control` 会在 `selectAgentPreset` 后推
`agentPreset`，但已打开的 `watch()` 快照不会重发，所以 UI 要读会话目录/control，
而不是只读 `ChatTranscript.projections`。

本 app 的用法：新对话页与输入框上方显示模式胶囊，空白会话点击切换，开始后只读并解释原因；不把模式塞进 `session/rename` 或权限预设。

---

## 3. 聊天：`watch()` 与 `ChatTranscript`

### 3.1 `watch` 签名与 `WatchOptions`

```dart
Stream<DshEvent> watch(String sessionId, {WatchOptions options = const WatchOptions()})
```

见 `src/session_api.dart:662-674`。`WatchOptions`（`src/session_api.dart:63-115`）：

| 参数 | 默认 | 含义 |
|---|---|---|
| `assistantStream` | `true` | 是否收 `AssistantStreamEvent` 的 token 增量 |
| `activate` | `false` | 在支持的 Host 上请求交互激活；只读观察保持 false |
| `activationAllowed` | null | 每次 discovery/reconnect 后的二次许可回调 |
| `onActivationChecked` | null | 报告当前 generation 的 release 检查结果 |
| `turnWindow` | `TurnWindow(50, 2)` | 初始窗口：至少 50 条消息/2 个 turn |
| `maxMessages` | `500` | 初始窗口的硬上限；Host 默认 50，太小会 mid-turn 切断 |
| `includeHostEvents` | `true` | 转发本会话的审批/提问/status/error |
| `includeConnectionEvents` | `true` | 转发 `ConnectionStateEvent` |
| `includeSyncEvents` | `false` | 发本地 `SessionSyncEvent`（控制面用）；普通 UI 不需要 |
| `hostRequestGrace` | 3 秒 | 重连后多久对未重投的 pending 请求做撤回 |

`activate` 的 release gate 只接受 `0.2.2-alpha.2` / `0.2.2-rc.1`（`src/session_activation.dart:91-115`）；其它版本请求返回 `false`，不会影响普通 prompt。新 App 可先用默认 `activate: false`，需要时再开。

### 3.2 事件类型与顺序

`watch()` 是**单订阅** Stream（`_SessionWatch` 用普通 `StreamController`，`src/session_api.dart:1007-1031`）。UI 若多处消费，自己转 broadcast。

`session/follow` 这条逻辑流的一次 generation 顺序：

1. **`SessionSnapshotEvent`**：`session/follow` 的第一帧必须是 snapshot；否则 watcher 自己 resync（`src/session_api.dart:1193-1199`）。
2. 之后是：
   - `SessionLogEvent`：durable 事件，`seq` 严格连续（watcher 会补洞/去重）；
   - `AssistantStreamEvent`：`AssistantStreamStarted` → `AssistantChunkEvent`（revision/index 连续）→ `AssistantStreamEnded`；
   - 本会话的 `ApprovalRequestedEvent` / `UserQuestionRequestedEvent` / `HostRequestCancelledEvent`；
   - `SessionStatusEvent` / `SessionErrorEvent` / `SessionRemovedEvent`；
   - 未知帧 `UnknownFrameEvent`（前向兼容）。

但 `watch()` 这个 `Stream<DshEvent>` 还会混入本地转发的事件，**它们可能在 snapshot 之前到达**：

- `includeHostEvents: true`（默认）时，启动 watch 会先把 `mux.pendingRequests` 里已 pending 的审批/提问转发出来（`src/session_api.dart:1038-1044`）；
- `hostEvents` 订阅同时生效，本会话的 `SessionStatusEvent`/`SessionErrorEvent` 等可能先到；
- 重连时 `ConnectionStateEvent`（`reconnecting`/`connecting`/`connected`）可能先到；
- `includeSyncEvents: true` 时，`SessionSyncEvent`（本地 readiness，不是 Host 数据）可能先到。

所以 UI 必须按事件类型处理，不能假设“第一个 `DshEvent` 一定是 snapshot”；`ChatTranscript` 已经能接受这种交错，但只拿 snapshot 做“首屏已就绪”的判断要谨慎。

关键点：**snapshot 里的 `events` 不会逐条再发**。`ChatTranscript.apply(snapshot)` 会自己把 `snapshot.events` 折进日志（`src/transcript.dart:327-350`）。`src/models.dart:2100-2113` 的 `parseFollowFrame` 只负责把 `snapshot`/`event`/`assistant-stream` 解析成事件。

`SessionSnapshotEvent` 的字段（`src/models.dart:1227-1300`）：

| 字段 | 含义 |
|---|---|
| `sessionId` | 会话 |
| `header` | `SessionHeader`（id/version/createdAt/isSeeded/cwd/parentSession/origin/agentPreset） |
| `cursor` | 快照切点最后一条 durable 事件的 seq；空日志为 -1 |
| `events` | 窗口内的 durable 事件，按 seq |
| `hasMore` | 窗口之前还有更老的历史 |
| `projections` | 快照时的投影 |
| `assistantRevision` | assistant-stream 的 revision 基线 |
| `activeAttempt` | 正在流式的 attempt（含已收到的 chunks）；没有则 null |
| `isResync` | 是否是重连后的重建快照 |
| `followEpoch` | watch 内部的 ownership，普通 UI 忽略 |

`SessionLogEvent`（`src/models.dart:1336-1482`）常见子类：

`TurnStartedEvent`、`TurnEndedEvent`、`StepStartedEvent`、`StepEndedEvent`、`UserMessageEvent`、`AssistantMessageEvent`、`AssistantAttemptEvent`、`ToolCallEvent`、`ToolResultEvent`、`TitleChangedEvent`、`ModelSelectedEvent`、`ApprovalAskedEvent`、`ApprovalDecidedEvent`、`LlmRetryEvent`、`TodoWriteEvent`、`InboxSplicedEvent` 等；未知类型保留为 `UnknownEvent`，不丢数据。

`AssistantStreamEvent`（`src/models.dart:1872-1960`）：

- `AssistantStreamStarted`：attempt 开始，带 turn/step/startedAfterSeq。
- `AssistantChunkEvent`：`index` 每个 attempt 从 0 密集递增；`chunk` 是 `StreamChunk`（text/reasoning/tool-call/usage/finish 等）。
- `AssistantStreamEnded`：`committed` 表示已提交为 durable `assistant/message`/`assistant/attempt`，`committedSeq` 对应 seq；未提交就丢弃 draft。
- `revision` 每个 follow 从基线 +1；跳号会触发 watcher resync（`src/session_api.dart:1314-1320`）。

`ConnectionStateEvent`（`src/models.dart:1192-1196`）：`idle`/`connecting`/`connected`/`reconnecting`/`unauthorized`/`closed`，带可选 `error`。

`SessionSyncEvent`（`src/models.dart:1214-1219`）：只在 `includeSyncEvents` 时可见，表示“当前 epoch 还没有完整 snapshot”，不能当作数据。

### 3.3 `ChatTranscript.apply` 的调用方式

`ChatTranscript` 是纯 reducer，不碰网络。典型用法：

```dart
final transcript = ChatTranscript();
final sub = client.watch(sessionId).listen((event) {
  final changed = transcript.apply(event); // true: items 可能变了
  if (changed) scheduleUiUpdate(transcript);
});
```

`apply` 的返回值和分支（`src/transcript.dart:324-421`）：

| 事件 | 行为 |
|---|---|
| `SessionSnapshotEvent` | 初始快照：清空 `_log`，写入 header/projections/cursor/hasMoreHistory；重建 `activeAttempt` 的 draft。`isResync` 时**不清空** `_log`，按 seq 合并。 |
| `SessionLogEvent` | 按 seq 写入；seq 比 cursor 新才推进 cursor；处理 inbox splice、title、turn 起止、draft 提交清理。 |
| `AssistantStreamStarted` | 新建 draft。 |
| `AssistantChunkEvent` | 追加 chunk；`index < nextIndex` 的重复帧忽略。 |
| `AssistantStreamEnded` | 未提交，或 `committedSeq` 已在 log：删 draft；否则只停止 streaming，等 durable 消息到达。 |
| `ApprovalRequestedEvent` | `pendingApprovals[eventId] = request`。 |
| `UserQuestionRequestedEvent` | `pendingQuestions[eventId] = request`。 |
| `HostRequestCancelledEvent` | 从两个 pending map 删除。 |
| `SessionStatusEvent` | 覆盖 `_runningOverride`。 |
| `ConnectionStateEvent` | 更新 `connectionState`。 |
| 其它 | 返回 false（UI 不必重建）。 |

`ChatTranscript` 的公开状态（`src/transcript.dart:165-226`）：

| 成员 | 类型/含义 |
|---|---|
| `items` | `List<ChatItem>`：durable 折叠结果 + 流式 draft |
| `events` | 当前已加载的 durable 事件（按 seq） |
| `oldestSeq` / `newestSeq` | 当前日志最老/最新 seq |
| `cursor` | follow 快照切点 seq |
| `hasMoreHistory` | 是否还有更老历史 |
| `pendingApprovals` | `Map<String, ApprovalRequest>`，key 是 eventId |
| `pendingQuestions` | `Map<String, UserQuestionRequest>` |
| `running` | 是否有 turn 在跑；Host 状态优先，否则由 `turn/start`/`turn/end` 推导 |
| `inbox` | `List<QueuedPrompt>`：已接受但还没进 transcript 的 prompt |
| `projections` | 最新快照/投影 |
| `header` | 快照的 `SessionHeader` |
| `title` | 最新 `session/title`，否则 projections.title |
| `todos` | 由 projections + `todo/write` 折叠 |
| `goal` | goal projection 折叠 |
| `turns` | `TurnTrace` 列表（耗时/工具/审批） |
| `connectionState` | 最近一次 `ConnectionStateEvent` 的状态 |

`projections` 是 follow **快照**里的值，不随 `todo/write`、`turn/start`、`goal/change` 更新；
待办与目标必须读 `transcript.todos` / `transcript.goal`（按事件折叠）。直接读
`transcript.projections.todos` 会把上一轮/上一次快照的待办一直留在页面上，`turn/start` 也不会清空
（dsh-Go 的 `chat_state.dart` 同样用 `_transcript.todos`）。

### 3.4 `items` 的类型

`src/transcript.dart:16-163`：

| 类型 | 关键字段 | 用途 |
|---|---|---|
| `UserChatItem` | `seq`, `time`, `text`, `images`, `files`, `requestId`, `sourceKind`, `key='u$seq'` | 人类 prompt。`requestId` 可匹配 `prompt()` 的返回值，做乐观 echo 替换。只有 `sourceKind == 'user'` 默认显示。 |
| `AssistantChatItem` | `id`, `rowKey`, `seq?`, `time?`, `text`, `reasoning`, `streaming`, `interrupted`, `isFinalAnswer`, `screenLine`, `usage`, `model` | 一步的助手文本/思考。durable 的 `id='a<seq>'`；draft 的 `id='d<attemptId>'`，`rowKey='m<turn>.<step>'`。 |
| `ToolChatItem` | `callId`, `name`, `arguments`, `status`, `seq?`, `resultParts`, `failure`, `approvalOutcome`, `pendingApproval`, `meta` | 工具卡。`status` 见下。`resultText` 拼接 TextPart。 |
| `NoticeChatItem` | `seq`, `kind`, `text`, `failure` | 轮次级提示：`error`/`aborted`/`blocked`/`max-tokens`/`retry`/`interrupted`。 |

`ToolStatus`（`src/transcript.dart:94-111`）：

- `streaming`：参数还在流；
- `running`：已派发，等结果；
- `awaitingApproval`：有 pending approval；
- `succeeded` / `failed`；
- `denied`：审批被拒/取消/不可用；
- `cancelled`：turn 结束前没结果。

**注意乐观 echo**：`ChatTranscript` 本身不删除你在 UI 里先插入的“发送中”气泡。它给出的 `UserChatItem.requestId` 用来匹配 `client.prompt()` 返回的 requestId；匹配上后由 App 自己移除临时项（`src/transcript.dart:41-42`、`src/models.dart:1541-1552`）。

`transcript.inbox` 是另一个列表：已经 Host 接受但还没写入 `user/message` 的 prompt（`next-step` 在前，`next-turn` 在后），`QueuedPrompt.id` 可用于 `updateQueue`（`src/transcript.dart:806-821`）。

### 3.5 `pendingApprovals` / `pendingQuestions` / `running`

- `pendingApprovals`：每个 `ApprovalRequestedEvent` 加入，`HostRequestCancelledEvent` 删除；重连后 Host 会用**同一个 eventId** 重投 pending 请求，所以必须按 eventId 去重（`src/session_api.dart:1003-1006`、`1064-1108`）。
- `pendingQuestions`：同上。
- `running`：如果最近有 `SessionStatusEvent`，用它；否则由 `turn/start`/`turn/end` 推导（`src/transcript.dart:215-226`）。`SessionSnapshotEvent` 会清空 override，改由快照后的状态。
- `SessionRemovedEvent` 只是事件，watch 不会自动关闭；UI 收到后应退订并退出会话（`src/session_api.dart:1104-1105`）。

### 3.6 `hasMoreHistory` 与 `history()` 分页

`history` 签名（`src/session_api.dart:632-660`）：

```dart
Future<HistoryPage> history(
  String sessionId, {
  required int throughSeq,
  int? beforeSeq,
  int? maxMessages,
  TurnWindow? turnWindow,
})
```

语义（注释 `src/session_api.dart:632-635`）：

- 给 `beforeSeq`：取 `seq < beforeSeq` 的事件，最多一页。
- 不给 `beforeSeq`：取结束于 `throughSeq` 的 tail page。
- `throughSeq` 是你当前持有的最新 seq（follow cursor）。
- `maxMessages` / `turnWindow` 控制窗口；`TurnWindow(minMessages, minTurns)`。

`HistoryPage`：`events` + `hasMore`（`src/models.dart:728-734`）。

上翻分页：

```dart
final page = await client.history(
  sessionId,
  throughSeq: transcript.cursor,   // 或 transcript.newestSeq
  beforeSeq: transcript.oldestSeq, // 当前最老 seq
  maxMessages: 200,
);
transcript.prependHistory(page);   // 按 seq 合并，更新 hasMoreHistory
```

`ChatTranscript.prependHistory`（`src/transcript.dart:431-439`）：

- 把 page.events 按 seq 写入 `_log`；
- `hasMoreHistory = page.hasMore`；
- 重新计算 title，并使 items 失效。

`hasMoreHistory` 只在**首次** snapshot 时从 `snapshot.hasMore` 设置；resync 时不覆盖（`src/transcript.dart:327-334`）。所以翻页判断用 transcript 的字段，不要用最新 resync 快照的 hasMore 覆盖。

### 3.7 `SessionSnapshotEvent` 的重连语义

`_SessionWatch` 的保证（`src/session_api.dart:991-1006`）：

1. 每个 follow generation 先发一个 `SessionSnapshotEvent`。
2. resync 时，`events` 覆盖“客户端上次已交付的 durable 事件之后”的内容；watch 会调用 `session/page` 补洞，所以按 seq 合并不会有空洞。
3. snapshot 之后的 durable 事件严格连续；重复丢弃，空洞先补历史再交付。
4. assistant-stream revision 连续；跳号强制 resync，新 snapshot 带 `activeAttempt`。
5. 本会话的审批/提问会转发，包括打开 watch 时已 pending 的；重连后可能用同一 eventId 重发，按 eventId 去重。

具体行为：

- 重连时 `isResync = _lastSeq >= 0`（`src/session_api.dart:1193-1199`）。
- `_onSnapshot` 如果 `lastSeq >= 0` 且 `snapshot.cursor > lastSeq`，会计算缺口并用 `history()` 填充（`src/session_api.dart:1268-1293`、`1335-1360`）。
- `ChatTranscript.apply` 对 `isResync=true` 不清空 log，只按 seq 合并；对首次 snapshot 清空（`src/transcript.dart:327-350`）。
- snapshot 会清空并重建 assistant draft；`activeAttempt` 的 chunks 会重新播放为“已收内容”（`src/transcript.dart:340-348`）。
- 收到 pending approval/question 重投时，`pendingApprovals`/`pendingQuestions` 会覆盖同 eventId；`HostRequestCancelledEvent` 到达后删除。
- 重连后 `ConnectionStateEvent` 可能先于 snapshot 到达；UI 应先显示“重连中”，等 snapshot 后再认为数据完整。

失败策略（`src/session_api.dart:1152-1167`、`1193-1259`）：

- 401/403 或 `DshCarrierRefusedException`：等下一个 ready generation（重新登录后 `mux.reconnect`）。
- `DshTransportException` / `DshProtocolException` / HTTP 5xx/408/429 / `gateway/internal` / `details.retryable`：退避重试；连续 6 次无 snapshot 结束 watch。
- 其它 Host 终态错误（如 `session/not-found`）：watch 以 error 结束，UI 显示并离开。

### 3.8 交付事件（`deliverables/presented`）

`present` 工具成功（tool result 不是 error）后，Host 在会话日志里追加一条 durable 事件：

```json
{"seq": 19, "type": "deliverables/presented", "data": {
  "turn": 1, "callId": "call_…", "files": [{"path": "/abs/report.md", "description": "调研报告"}]
}}
```

- 只声明路径与可选说明，**不复制文件内容**；新数据是绝对路径，旧数据可能相对会话 cwd。
- 审阅/计费语义上没有 surface 影响，但走 durable 事件流：`watch()` 与 `session/page` 都会交付，
  `ChatTranscript.events` 保留为 `UnknownEvent`（`SessionLogEvent.fromJson` 不特判）。
- 解析不要自己写：`presentedFilesOf(event)` 校验单条事件，`presentedByTurn(events)` 按 `turn`
  去重归组（同一轮同路径保留最新声明）。
- 这是唯一随事件直接返回的“本轮交付物”。`workspace/changes` 只带 `turn`，摘要与逐文件 diff
  由 Host 的 `workspaceChanges` 服务提供（Web 通过 `GET /api/changes.summary?sessionId=…&seq=…`），
  且只在会话存活期间可读；本 app 暂未接改动卡。
- 卡的数据流见 `ARCHITECTURE.md` §4.5；代码入口 `lib/ui/chat/deliverables_card.dart`。

---

## 4. 发送、上传、停止

### 4.1 `prompt`

签名（`src/session_api.dart:433-465`）：

```dart
Future<String> prompt(
  String sessionId,
  String text, {
  List<PromptImage> images = const [],
  List<String> fileReceiptIds = const [],
  String? requestId,
  PromptMode mode = PromptMode.queue,
  String? timeZone,
})
```

| 参数 | wire | 说明 |
|---|---|---|
| `text` | `content[{type:'text',text}]` | 非空才发；可以只发图片/文件 |
| `images` | `content[{type:'image',mediaType,data,name?}]` | `PromptImage`；`PromptImage.fromBytes(bytes, mediaType: ..., name: ...)` 自动 base64 |
| `fileReceiptIds` | `content[{type:'file',receiptId}]` | 来自 `uploadFile()` 的 `receiptId` |
| `requestId` | `request.requestId` | 不传则生成 UUID；相同 id 重试是幂等的 |
| `mode` | `request.mode` | `queue` / `steer` |
| `timeZone` | `request.clientTimeZone` | 可选；建议传 IANA 名 |

返回：prompt 进入 Agent inbox 后返回 `requestId`；它会作为 `user/message.source.rpcId` 回显（`src/models.dart:188-205`、`src/transcript.dart:41-42`）。

约束：

- `content` 必须至少有一个非空白 text 或附件，否则 Host 回 `gateway/bad-request`（`src/session_api.dart:433-436`）。
- 图片类型 png/jpeg/webp/gif；默认上限 20 MiB/图、20 图、200 MiB/消息，具体看 `SessionProjections.imageLimits`（`src/session_api.dart:33-35`）。
- 子代理会话如果已有 `subagentRoute`，会改走父路由（`src/session_api.dart:447-450`）；普通 App 不需要手动设置。

### 4.2 `uploadFile`

签名（`src/session_api.dart:489-510`）：

```dart
Future<FileReceipt> uploadFile(String sessionId, List<int> bytes, {String? name})
```

`FileReceipt(receiptId, attachment)`，`attachment` 为 `FileAttachment(attachmentId?, name?, bytes?, raw)`（`src/session_api.dart:117-121`、`src/models.dart:147-164`）。

实现顺序：

1. 先走 Host 原始字节路由 `POST /api/session/uploadFileBinary?sessionId=…&name=…`，流式写盘，不 base64 膨胀；超时 10 分钟（竞争 turn 流量）。
2. Host 返回 404（老版本没有该路由）→ 记住并降级到 `fileUploads/upload`，body 是 base64（`src/session_api.dart:512-548`）。
3. 内联 fallback 上限 30 MiB；Host 没有流式路由且文件更大 → `DshProtocolException`（`src/session_api.dart:476-502`）。
4. 流式路由返回 200 但 `ok != true` → `DshRemoteException`；没有 `receiptId` → `DshProtocolException`。

所以附件流程：

```text
选择文件 → bytes = await file.readAsBytes()
        → receipt = await client.uploadFile(sessionId, bytes, name: fileName)
        → client.prompt(sessionId, text, fileReceiptIds: [receipt.receiptId])
```

### 4.3 `cancel`

```dart
Future<void> cancel(String sessionId)
```

`session/cancel`；中断正在运行的 turn，以 `turn/end` + `reason.kind == 'aborted'`、`reason.reason.kind == 'user'` 落地；即使当前空闲也会返回 accepted（`src/session_api.dart:467-474`、`src/models.dart:1490-1525`）。

UI 的停止按钮应：

1. 调 `cancel`；
2. 等 `TurnEndedEvent`（或 `NoticeChatItem(kind:'aborted')`）再恢复输入；
3. 不要本地直接伪造 turn 结束。

### 4.4 运行中 `queue` / `steer`

`PromptMode`（`src/session_api.dart:23-31`）：

| 值 | wire | 语义 |
|---|---|---|
| `queue` | `'queue'` | 等下一轮 turn；进入 Agent inbox 的 `next-turn`。 |
| `steer` | `'steer'` | 注入当前运行 turn 的下一个 step；进入 `next-step`。 |

运行中默认方式由 Host 设置 `ui-conversation.busyEnter` 决定（见 §4.5），用户显式切换输入条胶囊时覆盖当前一轮。如果 prompt 刚被接受、还没写入 `user/message`，它会出现在 `ChatTranscript.inbox`：

- `next-step` → `QueuedPrompt.steering == true`；
- `next-turn` → `steering == false`。

`updateQueue`（`src/session_api.dart:606-627`）可以修改/删除/改插话仍在队列中的项：

```dart
await client.updateQueue(sessionId, itemId, editText: '改过的文本');
await client.updateQueue(sessionId, itemId, remove: true);
await client.updateQueue(sessionId, itemId, steer: true);
```

`itemId` 用 `QueuedPrompt.id`（即 `Message.id`，`src/transcript.dart:806-821`）。动作 wire：`{'kind':'edit'}` / `{'kind':'remove'}` / `{'kind':'steer'}`。

**未确认**：空闲时 `steer` 是否等同 `queue`，源码只描述“running turn's next step”，没有明确 idle 行为；UI 最好只在 `running` 时提供 steer。

### 4.5 Host 默认发送方式（`ui-conversation.busyEnter`）

DSH Web「设置 → 忙碌时的发送行为」保存在 Host 的设置命名空间 `ui-conversation`，字段
`busyEnter`（`queue` / `steer`，schema 默认 `queue`）。`settings/describe` 里该命名空间的
`value.busyEnter` 是生效值（schema 默认 + Host 组合层 + 用户覆盖层），`user` 是用户覆盖层。
dsh_client 已封装：

```dart
final section = await client.settingsSection('ui-conversation');
final mode = section?.value['busyEnter'] == 'steer'
    ? PromptMode.steer
    : PromptMode.queue;
```

- 读取：`settings/describe`（`src/features_api.dart:631-641`）；旧 Host 没有该命名空间或
  `settings/describe` 时返回 `null`/抛错，调用方回退 `queue`。
- 刷新：连接/重连、以及 `hostEvents` 的 `SettingsUpdatedEvent(namespace: 'ui-conversation')`
  时重读（`lib/state/server_settings.dart`）。
- App 只读不写：输入条胶囊切换只对当前一轮生效，不回写 Host 的默认设置。

---

## 5. 审批与提问

### 5.1 `ApprovalRequest` / `ApprovalDecision`

`ApprovalRequest`（`src/models.dart:1020-1071`）：

| 字段 | 含义 |
|---|---|
| `eventId` | 回答/去重的 key |
| `sessionId` | Agent id；普通会话等于 sessionId |
| `toolName` | 工具名 |
| `callId?` | 对应的 `tool/call` |
| `reason?` | 原始原因 |
| `displayReason` | 本地化展示文本，`en` 总有 |
| `raw` | 原始 JSON |
| `describe([locale])` | 展示文本：displayReason[locale] → displayReason['en'] → reason → `Allow <tool>?` |

`ApprovalDecision`（`src/models.dart:987-1001`）：

| enum | wire | 结果 |
|---|---|---|
| `allowOnce` | `allowed-once` | 一次性允许 |
| `reject` | `rejected` | 明确拒绝，工具失败 |
| `pass` | `next` | 让其它客户端/下一个应答者回答；**不是永久允许** |

`respondApproval`（`src/session_api.dart:679-683`）：

```dart
Future<void> respondApproval(ApprovalRequest request, ApprovalDecision decision)
```

wire：

- `allowOnce` → `{'kind':'result','value':'allowed-once'}`
- `reject` → `{'kind':'result','value':'rejected'}`
- `pass` → `{'kind':'next'}`

底层 `respondHostEvent`（`src/session_api.dart:720-739`）：

- 用当前 generation 的 `clientId` 调 `$events/result`；
- 成功后 `mux.resolvePendingRequest(eventId)` 本地移除；
- Host 对已 settle 的请求也可能答 ok；
- stale 错误 message 含 `identifies no active event stream` 时最多重试 3 次（300ms）。

`ApprovalOutcome`（`src/models.dart:1004-1018`）：`allowedOnce` / `rejected` / `cancelled` / `unavailable` / `unknown`，用于工具卡状态。

**注意**：现有 `docs/ARCHITECTURE.md` 写“`pass` 表示永久允许”，与源码不符；以本节为准。

### 5.2 `UserQuestionRequest` / `QuestionAnswer`

`UserQuestionRequest`（`src/models.dart:1132-1167`）：

| 字段 | 含义 |
|---|---|
| `eventId` | 回答 key |
| `sessionId` | 会话 |
| `questions` | `List<UserQuestion>` |
| `waitCallId?` | 问题卡对应的 tool call |
| `timed` | 前台计时等待；需要先 `userQuestions/attachWait` 再倒计时 |
| `raw` | 原始 JSON |

`UserQuestion`（`src/models.dart:1079-1119`）：

```dart
id, question, detail?, header?, options: List<QuestionOption>, multiSelect, intent?
```

`QuestionOption` 是 `(label, description?)`；`intent` 例如 `{kind:'plan-review', approve:'<label>'}`。

`QuestionAnswer`（`src/models.dart:1121-1130`）：

```dart
QuestionAnswer(String id, {List<String> selected = const [], String? custom})
```

toJson：`{'id': id, 'selected': selected, if (custom != null) 'custom': custom}`。

### 5.3 回答 API

| 方法 | wire | 返回/备注 |
|---|---|---|
| `answerQuestion(request, answers)` | `$events/result` + `{kind:'result', value:{answers:[...]}}` | `Future<void>`；tool call 仍打开时用。`src/session_api.dart:685-690` |
| `rejectQuestion(request, {name='UserQuestionError', message='declined', code?})` | `{kind:'rejected', error:{name,message,code?}}` | 本地计时到期可传 `code:'ASK_TIMED_OUT'`。`src/session_api.dart:692-702` |
| `claimQuestionWait(sessionId, callId)` | `userQuestions/attachWait` 流 | 项为 `{remainingMs:n}`；取消订阅释放 claim。`src/session_api.dart:704-707` |
| `answerContinuedQuestion(sessionId, callId, answers)` | `userQuestions/answer` | `Future<bool>`，tool call 已经返回后的 continued 回答；`src/session_api.dart:709-718` |

`answerContinuedQuestion` 的 `callId` 通常取 `UserQuestionRequest.waitCallId`；源码注释提到从 `userQuestions` projection 取，但 `SessionProjections` 没有 typed getter，需要读 `values['userQuestions']`（**未确认**具体形状）。

**未确认**：`QuestionAnswer` 是否必须覆盖每个 question、`multiSelect` 与 `custom` 的组合约束，源码只定义了模型，没有客户端校验；应由 Host 的 `gateway/arguments-invalid` 兜底。

---

## 6. 模型目录与选择

### 6.1 读取目录

```dart
Future<ModelCatalog> listModels()
```

`session/modelCatalog`（`src/session_api.dart:744-749`），无参数。

`ModelCatalog`（`src/models.dart:783-858`）：

| 字段 | 含义 |
|---|---|
| `defaultSelection` | 从未选过 model 的会话使用的默认；**新建会话第一次请求前投影 `modelSelection` 还是空的，输入框必须回退到这里** |
| `routableProviders` | 当前有可用 model 的 provider id |
| `groups` | `List<ProviderGroup>`，按 provider 分组 |
| `failures` | `List<({String provider, String name, String message})>`，目录读取失败项 |
| `models` | `groups.expand((g) => g.models)` |

`ProviderGroup`（`src/models.dart:776-781`）：`id`, `name`, `models`。

`ModelInfo`（`src/models.dart:754-774`）：

| 字段 | 含义 |
|---|---|
| `provider`, `id`, `name`, `description?` | provider/模型 id/显示名/说明 |
| `efforts` | `List<ReasoningEffort>`；DeepSeek 常见 `off`/`low`/`high`/`max` |
| `minimumReasoning` | `({String effort, int maxTokens, bool? adaptive})?` |
| `defaultEffort?` | 默认推理强度 |

`ReasoningEffort`（`src/models.dart:736-741`）：`id`, `name`, `description?`。

**注意**：0.2.1-rc.2 只列有可用凭据的 provider；没有 DeepSeek key 时两个列表都空（0.2.0-rc.2 还会列 `deepseek-official`）。设置 key 后要重新 `listModels()`（`src/models.dart:783-787`）。

### 6.2 选择模型

```dart
Future<ModelSelection> setModel(
  String sessionId, {
  required String provider,
  required String model,
  String? reasoningEffort,
})
```

`session/selectModel`，返回 `selected`（`src/session_api.dart:751-758`）。

```dart
Future<ModelSelectionResult> setModelResult(
  String sessionId, {
  required String provider,
  required String model,
  String? reasoningEffort,
})
```

返回（`src/models.dart:522-529`）：

- `selected`：`ModelSelection(provider, model, reasoningEffort?)`；
- `defaultSave`：`ModelDefaultSave?`，状态 `saved`/`skipped`/`failed`/`unknown` + `code?`（`src/models.dart:500-520`）。老 Host 可能没有这个字段。

语义：

- 选择是**会话级**；下一次请求使用 `SessionProjections.nextModel`（`src/models.dart:568-571`）。
- 会话尚未选择时，生效模型 = `SessionProjections.nextModel ?? ModelCatalog.defaultSelection`。`session/control` 在首轮后推 `modelSelection`，所以已打开页面不需要等重启。
- 保存“下一会话默认”失败不会撤销已接受的会话选择（`src/session_api.dart:760-762`）。
- 不可用路由会直接失败；UI 应把 `provider/model/reasoningEffort` 作为不可变三元组。

---

## 7. 文件与工作区

### 7.1 目录选择器：`listDirectory` vs `browseDirectory`

有两个相近入口，名字不同：

**`DshClient.listDirectory([String? path])`**（`src/session_api.dart:881-899`）：

```dart
Future<DirectoryListing> listDirectory([String? path])
```

- wire `directoryPicker/list`；`path` 省略时是 Host 的 home。
- 返回 `DirectoryListing(path, home, entries, truncated)`。
- `entries` 是 `List<({String name, String path, bool hidden})>`；`path` 是绝对路径，客户端不要自己拼接（`src/session_api.dart:123-129`）。
- `truncated` 表示 Host 截断。

**`DshClient.browseDirectory([String? path])`**（`src/workspaces_api.dart:117-119`）：

- 同一个 `directoryPicker/list`，但返回 `DirectoryLevel`，多了 `crumbs`（根 → 当前的 breadcrumb）、`parent`、`name`、`truncated`（`src/workspaces_api.dart:46-87`）。
- UI 需要 breadcrumb 时用它；只需要一层列表时 `listDirectory` 更轻。

常见错误：

- 相对路径/不存在 → `directory-picker/unreadable`；
- Host 使用原生 picker → `directory-picker/unavailable`；
- 新建子目录同名 → `directory-picker/exists`；
- 创建失败 → `directory-picker/create-failed`（`src/workspaces_api.dart:89-107`）。

### 7.2 会话工作区文件：浏览、读文本、读 bytes

`workspaceFiles/*` 用 `workspaceFileScopeId` = **sessionId** 作为作用域（`src/workspace_api.dart:193-240`）。

| 方法 | wire | 返回 | 说明 |
|---|---|---|---|
| `listWorkspace(sessionId, path)` | `workspaceFiles/list` | `DshWorkspaceListing` | `path == ''` 表示根，wire 发 `'.'`；返回直接子项。`src/workspace_api.dart:194-199` |
| `readWorkspaceText(sessionId, path, {offset=1, limit=500})` | `workspaceFiles/read` | `DshWorkspaceText` | 1-based 行窗口；最多 5000 行/页、2 MiB/页。`src/workspace_api.dart:201-213` |
| `readWorkspaceWindow(sessionId, path, {offset=0, required length})` | `workspaceFiles/readBytes` | `DshWorkspaceBytes` | 字节窗口，Host 上限 2 MiB。`src/workspace_api.dart:215-240` |
| `watchWorkspace(sessionId, path)` | `workspaceFiles/changes` | `Stream<DshWorkspaceWatchFrame>` | 文件/目录变更；每个 generation 以 `ready` 开头。`src/workspace_api.dart:242-291` |
| `statFile(sessionId, path)` | `workspaceFiles/stat` | `DshFileStat` | 绝对路径/大小/version。`src/files_api.dart:52-58` |
| `readFile(sessionId, path, {onChunk, onProgress, maxBytes})` | 内部 `readBytes` + fallback | `Future<int>` 字节数 | 流式回调，不返回完整 bytes。`src/files_api.dart:90-135` |
| `readFileBytes(sessionId, path, {maxBytes})` | 内部 `readFile` | `Future<Uint8List>` | 小文件一次读全。`src/files_api.dart:225-229` |
| `renderOfficePdf(sessionId, path)` | `officeToPdf/render` | `({Uint8List pdf, List<String> missingFonts})` | Office 预览，3 分钟超时。`src/files_api.dart:202-222` |

`DshWorkspaceEntry`（`src/workspace_api.dart:30-56`）：`name`, `type`（`file`/`directory`/`other`）, `size?`；`isFile`/`isDirectory`。

`DshWorkspaceListing`（`src/workspace_api.dart:58-82`）：`path`, `entries`, `truncated`；Host 默认最多 2000 项。

`DshWorkspaceText`（`src/workspace_api.dart:84-127`）：`text`, `lines`, `eof`, `offset`（1-based）, `absolutePath`, `version`, `bytes?`。`text` 是页内行用 `\n` 连接、最后无换行。

`DshWorkspaceBytes`（`src/workspace_api.dart:129-148`）：`data`, `eof`, `offset`, `absolutePath`, `version`, `bytes?`。

**路径规则**：

- `listWorkspace` 的 `path` 为空表示根（wire `'.'`）；其它相对路径相对于会话工作区根。
- `readWorkspaceText` / `readWorkspaceWindow` / `statFile` / `readFile` 的 `path` 可以是绝对路径，也可以是相对会话工作区/工作目录的路径（`src/workspace_api.dart:19-20`、`src/files_api.dart:53-54`）。
- `statFile` 注释说“工作区外的文件也允许”；`workspace_api` 头部说 workspace-scoped。两者是否完全一致**未确认**，UI 应对 `workspace-file/not-allowed` 做兜底，不要假设绝对路径一定可读。

**聊天里的文件链接**：UI 先按 dsh-Go 的规则把 Markdown destination 解析成工作区路径
（`lib/ui/chat/markdown_links.dart`），相对路径用会话 `cwd` 展开；裸域名再 `statFile` 一次，
有同名文件就预览，否则问用户要不要开浏览器。预览仍走 `readWorkspaceText`
（`not-text` / `too-large` 时退 `readWorkspaceWindow`）。`path:12` 这类行号后缀是 UI 层
剥掉的，Host 的 `workspaceFiles/*` 只认文件名。

**回复里的图片**：正文只画入口，点开后才读。工作区图片复用文件预览页的
`readWorkspaceText`/`readWorkspaceWindow`（`readBytes` 单窗 2 MiB，客户端自动分窗）；
`http(s)`/`data:image` 不走 Host。

**错误码**（`src/workspace_api.dart:201-205`、`src/files_api.dart:83-89`、`201-204`）：

- `workspace-file/not-text`：二进制；
- `workspace-file/too-large`：单页超过 2 MiB；
- `workspace-file/not-found`；
- `workspace-file/not-allowed`；
- `workspace-file/changed`：读取过程中 version 变了；
- `workspace-file/unsupported`：连接/Host 不支持读 bytes；
- `workspace-file/watch-unsupported`：Host 后端不支持 watch。

`readFile` 的 HTTP fallback：如果 HTTP carrier 对 `workspaceFiles/readBytes` 的 multipart 解码失败，且尚未交出任何 chunk，则改走 `GET /api/file?path=<absolute>`（整文件，Host 图片字节上限默认 20 MiB），把 403/404/413 映射成 `workspace-file/not-allowed` / `not-found` / `too-large`（`src/files_api.dart:125-158`）。

`watchWorkspace` 的帧：

- `DshWorkspaceWatchReady`：Host 开始 watch；每次重开都先发一个，收到后应重新读取（断线期间的变更不会补发）。
- `DshWorkspaceWatchChange`：`absolutePath`, `version?`, `absent`；目录帧只表示“子项变了”，需要重新 list（`src/workspace_api.dart:172-187`）。

### 7.3 上传

**用于 prompt 的附件上传（直连 HTTP 可用）**：

```dart
final receipt = await client.uploadFile(sessionId, bytes, name: fileName);
await client.prompt(sessionId, text, fileReceiptIds: [receipt.receiptId]);
```

见第 4.2 节。

**直接上传到会话工作区（普通 HTTP 直连不可用）**：

```dart
Future<WorkspaceUploadedFile> uploadWorkspaceFile(
  String sessionId,
  List<int> bytes, {
  required String name,
})
```

`DshClient.uploadWorkspaceFile`（`src/session_api.dart:311-319`）先检查 `carrier is WorkspaceUploadCarrier && supportsWorkspaceUpload`；`DshHttpCarrier` 没有实现这个接口，所以直连 HTTP 会抛：

```text
DshRemoteException(WORKSPACE_UPLOAD_UNSUPPORTED)
```

`WorkspaceUploadedFile` 是 `name/path/bytes`（`src/workspace_upload.dart:1-20`），且没有 receipt，必须把返回的相对路径写进 prompt。**在本项目的“远程直连 dsh web”范围内，客户端层没有等价的工作区上传 RPC**；如果产品必须“上传到工作区”，只能用附件 `uploadFile` + prompt，或让 Host 侧另有文件写入端点（不在本 vendor 的公开 API 中）。这一点与 `docs/PLAN.md` 的 F4.5 需要对齐。

### 7.4 工作区列表、新建、绑定

- 列表：没有 `listWorkspaces()`；用 `watchWorkspaces()` 的首帧 `WorkspaceBaseline.workspaces`（见 2.7）。
- 新建：`createWorkspace(path)`（`src/session_api.dart:872-879`）。
- 绑定新会话：`createSession(workspaceId: id)`；`workspaceId` 的 `path` 会成为 cwd（`src/session_api.dart:336-340`）。
- 只传 `cwd`：不进入任何工作区（`src/workspaces_api.dart:8-10`）。
- 删除工作区：只删注册，目录和会话保留，会话变成未分组（`src/workspaces_api.dart:142-148`）。

---

## 8. 终端

终端是 `DshClient` 的 `TerminalApi` extension（`src/terminal_api.dart:542-675`），不是 `DshClient` 的成员。

### 8.1 打开流程

```text
terminalEnvironment(sessionId)  // 可选：cwd/limits
terminalShells(sessionId)       // 可选：可用 shell
newTerminalId()                 // 生成 id；可先持久化，create 幂等
createTerminal(sessionId, id: ..., cols: 80, rows: 24, shellPath: ...)
attachTerminal(sessionId, id, environment: env)
  → frames.first is TerminalSnapshot（整屏快照）
  → 后续 TerminalOutput / TerminalStatus / TerminalAck
```

| 方法 | wire | 返回 | 依据 |
|---|---|---|---|
| `terminalEnvironment(sessionId)` | `terminal/environment` | `TerminalEnvironment` | `src/terminal_api.dart:563-565` |
| `terminalShells(sessionId)` | `terminal/shells` | `List<TerminalShell>` | `src/terminal_api.dart:567-571` |
| `listTerminals(sessionId)` | `terminal/list` | `List<TerminalInfo>` | 含 exited；`src/terminal_api.dart:573-578` |
| `createTerminal(sessionId, {id, cols, rows, shellPath})` | `terminal/create` | `TerminalInfo` | `src/terminal_api.dart:580-603` |
| `renameTerminal(sessionId, id, title)` | `terminal/rename` | `Future<void>` | 1–120 字符；`src/terminal_api.dart:605-607` |
| `closeTerminal(sessionId, id)` | `terminal/close` | `Future<void>` | 结束进程树，释放 slot；重复调用成功；id 不能再 create。`src/terminal_api.dart:609-612` |
| `retainTerminal(sessionId, id)` | `terminal/retain` | `Stream<void>` | 订阅期间占住终端，避免 idle 回收；每帧 `{type:'retained'}` 发一个 void。`src/terminal_api.dart:614-644` |
| `attachTerminal(sessionId, id, {environment})` | `terminal/attach` | `TerminalAttachment` | 最新的 attachment 拿输入权。`src/terminal_api.dart:646-675` |

`newTerminalId()` 生成 UUID（`src/terminal_api.dart:294-297`）；Host 接受 `[\w-]{1,128}`。创建对同一个 open id 是幂等的；已关闭的 id 不能再次 create。

`TerminalEnvironment`（`src/terminal_api.dart:61-106`）：`cwd`, `maxInputBytes`（默认 65536）, `maxBufferedBytes`（2 MiB）, `maxCols`（500）, `maxRows`（200）, `scrollback`（1000）。`TerminalInfo`（`src/terminal_api.dart:117-180`）：`id/title/shell/cwd/cols/rows/state/exitCode?/error?/running`。

### 8.2 写入、resize、关闭

`TerminalAttachment`（`src/terminal_api.dart:319-536`）：

| 方法 | 返回 | 说明 |
|---|---|---|
| `write(String data)` | `bool` | 写入 shell（含控制字符）。不是 writable 或空串返回 false；大粘贴按 UTF-8 边界分片（默认 8192 字节/帧）。 |
| `resize(int cols, int rows)` | `bool` | 请求 PTY 尺寸；clamp 到 Host 的 `maxCols/maxRows`；已经当前尺寸返回 false。 |
| `close()` | `Future<void>` | **detach**：取消订阅、发 cancel；PTY 继续运行，可重新 attach。幂等。 |

`TerminalAttachment.frames` 发出：

| 帧 | 字段 | 说明 |
|---|---|---|
| `TerminalSnapshot` | `sequence`, `screen`, `info`, `writable`, `window?` | 每个 attachment 的第一帧；把 `screen`（含转义序列）喂给新的 terminal emulator。 |
| `TerminalOutput` | `sequence`, `data` | 快照后的输出；sequence 必须连续，否则 attachment 以 `invalidOutput` 失败。 |
| `TerminalStatus` | `info`, `writable` | 尺寸/标题/退出/输入权变化。 |
| `TerminalAck` | `sequence`, `refusal?` | Host 接受/拒绝输入命令；`refusal == 'read-only'` 表示另一个 attachment 拿了输入权。 |

输入命令从 1 开始按 attachment 编号；Host 的 ack 乱序、输出 seq 缺口都会让 `frames` 抛 `TerminalStreamException`（`invalidOutput`）；输入缓冲满抛 `inputFull`。`frames` 以 Host 关闭/错误/`terminal/unavailable` 结束（`src/terminal_api.dart:311-318`、`448-507`）。

**detach 与 close 的区分**：

- `attachment.close()`：只是断开这个 attachment，PTY 和进程继续跑；重新 `attachTerminal` 会从新快照恢复。
- `client.closeTerminal(sessionId, id)`：结束进程树并释放 slot（`src/terminal_api.dart:609-612`）。

`retainTerminal` 不是 attach 的替代；它只防止 idle 回收，不提供输入/输出。页面切走但想保留终端时，可同时保留一个 retain 订阅。

`supportsTerminals`（`src/terminal_api.dart:542-547`）：HTTP 直连 carrier 支持 uplink，且 `allowsEndpoint('terminal/attach')` 默认为 true，所以通常为 true。`terminalsOffOnHost` 只对无 uplink 的 remote carrier 有意义（`src/terminal_api.dart:549-556`），本项目直连不用。

---

## 9. 错误、Host 能力差异

### 9.1 异常形态

`src/errors.dart:11-104`：

| 异常 | 字段 | 什么时候出现 | 处理 |
|---|---|---|---|
| `DshRemoteException` | `code`, `message`, `details` | Host 回答 `{ok:false,error:{code,message,details}}`，或逻辑流 `error` 帧 | 按 `code` 分支；先看 `isGatewayError` |
| `DshHttpException` | `statusCode`, `body` | HTTP carrier 拒绝（401/403/404/415/5xx） | 401 重登；403 查围栏；404 端点不支持；5xx 重试 |
| `DshTransportException` | `message`, `cause?` | socket/DNS/TLS/超时 | 可重试，显示网络错误 |
| `DshProtocolException` | `message` | 信封/JSON/multipart/rpcId 不匹配 | Host 版本不兼容或代理破坏响应；不要盲目重试 |
| `DshCarrierLostException` | `message` | 物理 WS 断开，逻辑流失败 | 可重试；watch/mux 会自动重开 |
| `DshCarrierRefusedException` | `code`, `message` | carrier 需要用户操作（账号、peer、被接管、版本不兼容） | 停自动重连，等用户处理；HTTP 直连一般不会遇到 |
| `DshClosedException` | `message` | 调用方 close | 正常退出 |

`DshRemoteException`：

```dart
final code = e.code;         // 如 'session/not-found'
final details = e.details;   // Map<String, Object?>
final gateway = e.isGatewayError; // code.startsWith('gateway/')
```

`toString()` 是 `DshRemoteException(code): message`，日志可用；不要把 `details` 里的敏感内容直接展示。

### 9.2 常见错误识别

| 现象 | 判断 | 处理 |
|---|---|---|
| HTTP 401 | cookie 缺失/过期/authority 不匹配；launch token 错/旧 | 用新 token `connection.login`；然后 `mux.reconnect()`；仍失败则重新配对 |
| HTTP 403 | Host/Origin 围栏；反代 Host 不被信任；cross-site | 检查 `--trusted-host`、反代 Host/Origin、`hostHeader`；不要循环重登 |
| HTTP 404 | RPC 端点不被此 Host 提供；旧版本 | 功能降级/隐藏；`uploadFileBinary` 404 会自动 fallback，不要当通用错误 |
| HTTP 415 | content-type 不对 | 客户端不匹配；按 bug 处理 |
| HTTP 5xx/408/429 | 临时故障 | 退避重试；watch 内部有 6 次上限 |
| `gateway/bad-request` | 参数/内容不合法（空 prompt、空 query 等） | 修正请求，不要重试 |
| `gateway/arguments-invalid` | wire 参数名/形状不对，或老 Host 不认新字段 | 检查字段；老 Host 可降级 |
| `gateway/internal` | Host 内部错误；也可能是功能未启用（如 search 被禁用） | 看 message；可重试，但 search disabled 不重试 |
| `session/not-found` | 会话不存在/被删 | 结束 watch，回列表 |
| `session/writer-held` | 另一个进程持有 writer | 只读或提示关闭另一端 |
| `session/agent-busy` | 子代理需要父路由 | `watch` 会尝试 `adoptSubagentRoute`；普通会话少见（`src/agents_api.dart:236-257`） |
| `credential/rejected` | launch 环境已提供 key，禁止写入 | 不要重试；提示去掉环境变量或改 Host 配置 |
| `workspace-file/*` | 文件不存在/非文本/超大/变更/不允许 | 按 code 给 UI 提示 |
| `terminal/limit-reached` | 终端数量到上限（details.limit） | 关闭旧终端 |
| `terminal/unavailable` | 终端已关闭/不存在 | 重新 create，不要复用 id |
| `WORKSPACE_UPLOAD_UNSUPPORTED` | 普通 HTTP carrier 不支持工作区上传 | 改用 `uploadFile` 附件，或隐藏该功能 |
| `METHOD_NOT_ALLOWED` | remote tunnel 的 allow-list 拒绝 | 本项目直连 HTTP 不会出现；remote 需换 API |

**401 的特殊路径**：mux 的 WS upgrade 失败会转成 `DshHttpException`（`src/connection.dart:533-574`），`DshMux` 看到 401/403 会进入 `unauthorized` 并停止自动重连（`src/mux.dart:289-299`、`339-344`）。因此 UI 不能只等自动重连，必须提示重新配对。

### 9.3 业务错误是 HTTP 200

`DshHttpCarrier.call` 的 wire（`src/carrier.dart:125-187`）：

```text
POST /api/<endpoint>
{"type":"client-request","rpcId":"<uuid>","method":"<endpoint>","payload":{"args":{...}}}

200 {"type":"server-response","rpcId":"<uuid>","result":{"ok":true,"value":...}}
200 {"type":"server-response","rpcId":"<uuid>","result":{"ok":false,"error":{"code","message","details"}}}
```

即：**HTTP 200 不代表业务成功**。`DshRpc.call` 会在 `ok:false` 时抛 `DshRemoteException`（`src/rpc.dart:51-69`、`src/rpc_envelope.dart:7-22`）。只有认证/围栏/路由才是 4xx（`src/carrier.dart:125-139`）。

`$events/result` 也是 unary RPC，但 `clientId` 必须来自当前 generation（`src/mux.dart:46-55`、`src/session_api.dart:726-739`）。

### 9.4 Host 能力差异

**先说结论**：直连 HTTP 时，`DshCarrier.allowsEndpoint` 默认恒为 true（`src/carrier.dart:50-54`），所以 `client.supportsEndpoint(...)` 对本地直连**不能**区分 Host 版本/插件是否启用；它主要用于 remote tunnel 的 allow-list。真正的能力差异要靠：

- 实际调用的错误码（404 / `gateway/internal` / `workspace-file/unsupported` 等）；
- 明确的 capability probe（如 `supportsSessionDeletion`）；
- 版本自述（没有通用版本协商）。

源码可确认的差异点：

| 能力 | 差异/降级 | 依据 |
|---|---|---|
| 文件上传 | 老 Host 没有 `/api/session/uploadFileBinary` → 404 后自动走 base64 `fileUploads/upload`；>30 MiB 且无流式路由直接失败 | `src/session_api.dart:489-548` |
| 工作区上传 | 只支持 `WorkspaceUploadCarrier`（remote tunnel 的 `workspace.upload.v1`）；HTTP 直连不支持 | `src/session_api.dart:301-319` |
| 会话搜索 | Host 索引 opt-in；stock profile 禁用时 `gateway/internal` | `src/session_api.dart:406-414` |
| 永久删除 | dsh-go bridge 可选；404/405/501 = 不支持 | `src/session_deletion_api.dart:22-69` |
| 目录浏览 | Host 可能用 native picker → `directory-picker/unavailable` | `src/workspaces_api.dart:98-103` |
| 文件 watch | 后端可能不支持 → `workspace-file/watch-unsupported` | `src/workspace_api.dart:247-249` |
| Office 预览 | 需要 `officeToPdf/render`；不支持时 `workspace-file/unsupported` | `src/files_api.dart:202-210` |
| 终端 | remote Host 可被 owner 关掉（`TERMINAL_DISABLED`）；直连 HTTP 通常可用 | `src/terminal_api.dart:542-561` |
| 模型目录 | 无凭据时 0.2.1-rc.2 两个列表都空；设置 key 后需重读 | `src/models.dart:783-787` |
| 交互激活 | `activate` 的 release gate 只认 0.2.2-alpha.2 / 0.2.2-rc.1 | `src/session_activation.dart:91-115` |
| 文件读 bytes | 某些连接不支持 `workspaceFiles/readBytes` → `workspace-file/unsupported` | `src/files_api.dart:79-108` |

**能力探针的推荐顺序**：

1. 连接成功后先 `listSessions()` + `watchWorkspaces()` 首帧，确认基本 API。
2. 模型页 `listModels()`；空目录且无凭据时引导配置 key（不在本次范围）。
3. 删除前 `supportsSessionDeletion()`。
4. 搜索失败只降级搜索，不影响列表。
5. 文件/终端失败显示明确空态（不伪造成功）。

---

## 10. 五个最小可用 Dart 片段

以下片段都是纯 Dart 层（不 import Flutter），默认文件顶部有：

```dart
import 'dart:async';
import 'dart:convert';
import 'package:dsh_client/dsh_client.dart';
```

这 5 段已从本文抽取到一个临时纯 Dart 包（`path` 依赖本仓库的 `third_party/dsh_client`），用 Dart 3.13.5 跑 `dart analyze` 通过（0 issue）；但未在真实 Host 上运行。

### 片段 1：连接、恢复 cookie、保存 cookie

```dart
Future<DshClient> connectHost({
  required Uri baseUri,
  required String? token,
  required String? cookieJson,
  String? hostHeader,
  required Future<void> Function(String json) saveCookie,
}) async {
  DshCookie? saved;
  if (cookieJson != null) {
    try {
      saved = DshCookie.fromJson(jsonDecode(cookieJson) as Map<String, Object?>);
    } on FormatException {
      saved = null;
    }
  }
  if (saved != null && saved.isExpiredAt(DateTime.now())) saved = null;
  final authority = hostHeader ?? _authorityOf(baseUri);
  if (saved != null && saved.authority != authority) saved = null;

  DshClient? client;
  if (saved != null) {
    try {
      client = await DshClient.connect(baseUri: baseUri, cookie: saved, hostHeader: hostHeader);
    } on DshHttpException catch (error) {
      // 401 才回退 token；403 是 Host/Origin 围栏，重登没用。
      if (error.statusCode != 401) rethrow;
    }
  }
  if (client == null) {
    if (token == null || token.isEmpty) {
      throw StateError('cookie 无效且没有 token，需要用户重新粘贴 token');
    }
    client = await DshClient.connect(baseUri: baseUri, token: token, hostHeader: hostHeader);
  }

  final cookie = client.connection.cookie;
  if (cookie != null) await saveCookie(jsonEncode(cookie.toJson()));
  return client;
}

String _authorityOf(Uri uri) {
  final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
  final defaultPort = uri.scheme == 'https' ? 443 : 80;
  return uri.port == defaultPort ? host : '$host:${uri.port}';
}
```

要点：`connect` 失败会自己 close；401 后用 token 重新建 client；保存的是 `connection.cookie`，不是用户输入的 token。

### 片段 2：列会话并过滤归档/subagent

```dart
Future<List<SessionSummary>> listVisibleSessions(DshClient client) async {
  final all = await client.listSessions();

  // 只取一次 baseline。长期 UI 应保持订阅，并在断线重连后接收新的 baseline。
  final baseline = await client
      .watchWorkspaces()
      .where((update) => update is WorkspaceBaseline)
      .cast<WorkspaceBaseline>()
      .first;

  final archived = baseline.archivedSessionIds.toSet();
  return [
    for (final session in all)
      if (!session.isSubagent && !archived.contains(session.sessionId)) session,
  ];
}
```

要点：`listSessions()` 不会过滤归档；`baseline.archivedSessionIds` 是完整集合。

### 片段 3：watch + `ChatTranscript` + 上翻历史

```dart
class ChatFeed {
  ChatFeed(this.client, this.sessionId);

  final DshClient client;
  final String sessionId;
  final ChatTranscript transcript = ChatTranscript();
  StreamSubscription<DshEvent>? _subscription;

  void start(void Function() onChanged) {
    _subscription = client.watch(sessionId).listen(
      (event) {
        if (transcript.apply(event)) onChanged();
      },
      onError: (Object error, StackTrace stack) {
        // session/not-found、协议不兼容等终态：显示错误并停止输入。
      },
    );
  }

  Future<void> loadOlder() async {
    final oldest = transcript.oldestSeq;
    if (!transcript.hasMoreHistory || oldest == null) return;
    final page = await client.history(
      sessionId,
      throughSeq: transcript.cursor,
      beforeSeq: oldest,
      maxMessages: 200,
    );
    transcript.prependHistory(page);
  }

  Future<void> stop() async {
    await _subscription?.cancel();
  }
}
```

要点：`apply` 返回 true 才重建 UI；快照里的 `events` 由 transcript 自己折叠；重连由 watch 内部处理。

### 片段 4：发送、上传附件、停止

```dart
Future<String> sendPrompt(
  DshClient client,
  String sessionId,
  String text, {
  List<int>? fileBytes,
  String? fileName,
  bool steer = false,
  String? requestId,
  String timeZone = 'Asia/Shanghai',
}) async {
  final receiptIds = <String>[];
  if (fileBytes != null) {
    final receipt = await client.uploadFile(sessionId, fileBytes, name: fileName);
    receiptIds.add(receipt.receiptId);
  }
  return client.prompt(
    sessionId,
    text,
    fileReceiptIds: receiptIds,
    mode: steer ? PromptMode.steer : PromptMode.queue,
    requestId: requestId, // 重试时沿用同一个值；null 表示让客户端生成
    timeZone: timeZone,
  );
}

Future<void> stopTurn(DshClient client, String sessionId) => client.cancel(sessionId);
```

要点：`prompt` 返回 requestId；同一 requestId 重试幂等；停止后以 `turn/end(aborted)` 为准。

### 片段 5：审批与提问应答

```dart
Future<void> answerPending(DshClient client, ChatTranscript transcript) async {
  for (final request in transcript.pendingApprovals.values) {
    // allowOnce / reject / pass（pass = 交给其它客户端，不是永久允许）
    await client.respondApproval(request, ApprovalDecision.allowOnce);
  }

  for (final request in transcript.pendingQuestions.values) {
    final answers = <QuestionAnswer>[
      for (final question in request.questions)
        QuestionAnswer(
          question.id,
          selected: question.options.isEmpty
              ? const <String>[]
              : [question.options.first.label],
        ),
    ];
    await client.answerQuestion(request, answers);
  }
}
```

要点：真实 UI 要根据用户点选/自定义输入构造 `selected`/`custom`；`pass` 不要做成“永久允许”；重连后同一 eventId 可能重投，按 `pendingApprovals` 的 key 去重。

---

## 11. 未确认与实现注意

### 11.1 明确标注「未确认」

- **`timeZone` 的格式**：`prompt` 只把它放进 `clientTimeZone`，客户端不校验；传 IANA 名（如 `Asia/Shanghai`）最稳，Host 是否接受缩写未确认（`src/session_api.dart:461`）。
- **空闲时 `steer`**：源码只说明“注入 running turn 的 next step”；空闲时是否等同 queue 未确认（`src/session_api.dart:23-31`）。
- **提问答案完整性**：`QuestionAnswer` 是否必须覆盖每个 question、`multiSelect` 与 `custom` 的组合约束，源码没有客户端校验（`src/models.dart:1121-1130`）。
- **`answerContinuedQuestion` 的 callId 来源**：注释说从 `userQuestions` projection 取，但 `SessionProjections` 没有 typed getter；`waitCallId` 是否就是 continued 的 callId 未确认（`src/session_api.dart:709-718`）。
- **工作区路径是否允许越界**：`statFile` 注释说工作区外允许，`workspace_api` 说 workspace-scoped；以 `workspace-file/not-allowed` 为准（`src/files_api.dart:53-58`、`src/workspace_api.dart:19-20`）。
- **`activate` 在 0.2.1**：release gate 只接受 0.2.2 的两个版本；0.2.1 上 `activate: true` 实际不会激活，但普通 prompt 仍应可用（未在真实 Host 上验证 prompt 是否依赖 activation）。
- **0.2.2+ 的 `session/control` 批量 `changes`**：解析已实现（`src/session_api.dart:915-923`），但旧版是否也发 `changes` 未确认。
- **Host 版本上限**：客户端只验证到 0.2.1-rc.2；0.2.2 的注释是兼容性说明，不是完整验证。

### 11.2 对现有架构文档的修正

`docs/ARCHITECTURE.md` 里以下写法需要按本 cookbook 改：

1. **`client.listWorkspaces()` 不存在**。用 `watchWorkspaces()` 的首帧 baseline。
2. **`ApprovalDecision.pass` 不是永久允许**。它是 `{kind:'next'}`。
3. **`client.readFile` 不是“读文本/返回字符串”**。文本用 `readWorkspaceText`；bytes 用 `readFileBytes`/`readFile(onChunk:)`。
4. **`client.listDirectory` 返回 `DirectoryListing`，不是 `DirectoryLevel`**；需要 breadcrumb 时用 `browseDirectory`。
5. **上传到工作区不能用 `uploadWorkspaceFile`（HTTP 直连）**；它只支持 remote carrier 的 `workspace.upload.v1`。

### 11.3 推荐的 App 分层映射

| App 层 | 使用 |
|---|---|
| `ConnectionController` | `DshClient.connect` / `connection.login` / `mux.reconnect` / `close`；持久化 cookie |
| `SessionsController` | `listSessions` + `watchWorkspaces`（归档/置顶/工作区）+ `hostEvents`（added/removed/status） |
| `ChatController` | `watch` + `ChatTranscript.apply` + `history`/`prependHistory` + `prompt`/`cancel`/`respondApproval`/`answerQuestion` |
| `ModelsController` | `listModels` + `setModelResult` + `projections().nextModel` |
| `FilesController` | `listDirectory`/`browseDirectory` + `listWorkspace`/`readWorkspaceText`/`readFileBytes` + `uploadFile` |
| `WorkspaceController` | `watchWorkspaces` baseline/upsert/remove/order/archived + `createWorkspace` |
| `TerminalController` | `terminalEnvironment`/`terminalShells`/`createTerminal`/`attachTerminal` + `TerminalAttachment.write/resize/close` |

---

## 附录 A：wire 速查

### A.1 unary RPC

```text
POST /api/<namespace>/<method>
content-type: application/json

{"type":"client-request","rpcId":"<uuid>","method":"<namespace>/<method>",
 "payload":{"args":{"<wireName>": ...}}}

200 {"type":"server-response","rpcId":"<uuid>",
     "result":{"ok":true,"value":...}}        // void 时 value 省略
200 {"type":"server-response","rpcId":"<uuid>",
     "result":{"ok":false,"error":{"code","message","details"}}}
```

依据：`src/carrier.dart:125-187`、`src/rpc.dart:1-12`、`src/rpc_envelope.dart:7-22`。

### A.2 mux

```text
client -> host {"type":"open","streamId":"<uuid>","endpoint":"session/follow","payload":{"args":{...}}}
               {"type":"item","streamId":"..","value":...}
               {"type":"end","streamId":".."}
               {"type":"cancel","streamId":".."}
host -> client {"type":"item","streamId":"..","value":...}
               {"type":"end","streamId":".."}
               {"type":"error","streamId":"..","error":{"code","message","details"}}
```

`$events` 每个 generation 的第一项必须是 `ready`：`{"type":"ready","clientId":"..","host":{"home":".."}}`；之后是 `emit`/`waterfall`/`cancel`。依据：`src/mux.dart:1-28`、`src/models.dart:1966-2027`。

### A.3 常用 endpoint 对照

| 功能 | endpoint/路径 |
|---|---|
| 会话列表 | `session/list` |
| 新建会话 | `session/create` |
| 改名 | `session/rename` |
| 归档/取消归档 | `workspace/archiveSession` / `workspace/unarchiveSession` |
| 搜索 | `session/search` |
| 投影 | `session/projections` |
| 历史 | `session/page` |
| 实时跟读 | `session/follow`（mux） |
| 发送/停止 | `session/prompt` / `session/cancel` |
| 审批/提问应答 | `$events/result` / `userQuestions/answer` / `userQuestions/attachWait` |
| 模型 | `session/modelCatalog` / `session/selectModel` |
| 工作区 | `workspace/follow` / `workspace/create` / `workspace/rename` / `workspace/delete` |
| 会话控制投影 | `session/control`（mux） |
| 目录选择 | `directoryPicker/list` / `directoryPicker/createDirectory` |
| 工作区文件 | `workspaceFiles/list` / `read` / `readBytes` / `stat` / `changes` |
| 终端 | `terminal/environment` / `shells` / `create` / `attach` / `write` / `resize` / `close` / `list` / `retain` |
| 附件上传 | `POST /api/session/uploadFileBinary`（fallback `fileUploads/upload`） |
| 永久删除（可选） | `GET /dsh-go/v1/sessions/deletion` / `POST /dsh-go/v1/sessions/delete` |

## B. 实测版本差异（2026-12-08，dsh 0.2.3-alpha.4）

用 `tool/probe.dart` / `tool/chat_probe.dart` 对临时 `DSH_HOME` 启动的真实 `dsh --profile web` 实测：

| 项 | 0.2.1-rc.2（cookbook 主体） | 0.2.3-alpha.4（本机实测） | 本 app 处理 |
|---|---|---|---|
| 登录 + mux ready | 可用 | 可用 | `DshClient.connect` |
| `session/list` | 可用 | 可用（空列表） | 直接用 |
| `session/create` + watch + prompt | 可用 | 可用（无 API key 时收到 `SessionErrorEvent`，转录正确收到用户消息） | 直接用 |
| 模型目录 | `session/modelCatalog` | **404**；`models/catalog` 返回同形 `ModelCatalog` | `lib/state/models.dart` 404 回退 |
| `session/selectModel` | 可用 | Remote 仍暴露 | 直接用 |

`tool/chat_probe.dart` 的实际输出（无 key 的临时 Host）：

```text
session: session-…
event: SessionSnapshotEvent
event: InboxSplicedEvent / SessionStatusEvent / TurnStartedEvent
prompt accepted: …
event: AssistantStreamStarted / TitleChangedEvent / SessionErrorEvent
event: AssistantChunkEvent / AssistantAttemptEvent / AssistantStreamEnded / TurnEndedEvent
items=2 running=false approvals=0
- UserChatItem 你好，简单介绍一下你自己
- NoticeChatItem error: llm-deepseek: no API key for provider route "deepseek-official"; ...
```

结论：协议主链路（登录、会话、watch、prompt、转录）在 alpha.4 上成立；模型目录必须带
`models/catalog` 回退，不能把 `session/modelCatalog` 当唯一路径。
