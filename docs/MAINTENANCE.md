# 维护契约

## 1. 依赖方向（不可破坏）

```text
ui/ ──> state/ ──> client/ ──> third_party/dsh_client
ui/ ──> ui/theme, ui/common
client/ 不 import Flutter
state/ 不 import ui/
```

- 例外只有 `main.dart` / `app.dart`（组装根）。
- 新页面放 `ui/<域>/`；跨页状态放 `state/<域>.dart`；不要在 widget 里建长生命周期 `DshClient`。
- 一个状态只有一个 owner；UI 只调用 notifier 的方法，不直接改字段。

## 2. 状态所有权

| 状态 | Owner | 生命周期 |
|---|---|---|
| 主机列表 / 当前主机 | `HostsController` | 全 App |
| `DshClient` / cookie / mux 状态 | `ConnectionController` | 当前主机；切换即关闭 |
| 会话目录 / 归档集合 | `SessionsController` | 当前连接 |
| 单会话转录 | `ChatController(sessionId)` | 打开会话期间 |
| Host 默认发送方式（`ui-conversation.busyEnter`） | `serverBusyEnterProvider` | 聊天输入条挂载期间；跟随连接与设置更新 |
| 文件 / 终端 / 工作区 | 各自 controller | 页面/连接期间 |
| 外观 | `SettingsController` | 全 App |

禁止：两个 controller 同时持有同一个 `DshClient` 并各自 close；UI 自己 new `DshClient`；把 token 放进普通 prefs/日志。

## 3. 新增一个功能的配方

1. 在 `FEATURES.md` 加 ID、验收、状态。
2. 需要新协议调用 → 先查 `API_COOKBOOK.md` 和 `third_party/dsh_client`；不要在 UI 里拼 JSON。
3. 纯逻辑先写单元测试；失败路径至少一个。
4. 状态放 `state/`，把依赖通过 provider 注入（client / store / clock）。
5. UI 放 `ui/<域>/`，用主题令牌，不写魔法色值/圆角。
6. 补 widget 测试与真机清单；更新 CHANGELOG。
7. `flutter analyze && flutter test` 全绿再提交。

## 4. 升级 dsh_client / DSH

1. 记录当前版本：`third_party/dsh_client/README.md` + DSH 版本（`dsh --version`）。
2. 从 dsh-Go 重新复制 `packages/dsh_client/lib`，保留本地修改说明。
3. 跑 `dart analyze third_party/dsh_client` 与 App 的单元/协议测试。
4. 用真实 Host 跑 TESTING §4 的 1–7 项；协议无版本协商，必须实测。
5. 更新 `API_COOKBOOK.md` 的差异、`CHANGELOG.md`、必要时新增 ADR。

## 5. 认证与安全边界

- 非 loopback 强制 HTTPS；token 只出现在 `GET /?token=` 和 secure storage。
- 日志、错误详情、诊断页不得包含 token、cookie、`Authorization`、完整 query。
- 删除主机必须同时删 token 与 cookie；地址变更必须清旧凭据。
- 401 不做“静默重试到成功”：提示重新配对，由用户提供新 token。
- 任何“为了方便”放宽 TLS/凭据校验的改动需要 ADR。

## 6. 文案与视觉

- 中文单语，不引入 ARB/locale 切换；Material 组件固定 `zh_CN`。
- 文案就近写在 widget 内；跨页复用的格式化放 `lib/ui/common/format.dart`（相对时间、字节、`maskSecrets`），不要另建 `strings.dart`。错误文案必须说“下一步做什么”。
- 颜色/圆角/间距从 `lib/ui/theme` 取；新令牌先加主题，再改页面。
- 视觉改动对照 `UI_REFERENCE.md` 的“必须一致”清单。

## 7. 提交与变更记录

- 提交信息：`<域>: <做了什么>`（例：`chat: 流式工具卡折叠`）。
- 用户可感知的改动写 `CHANGELOG.md` 的 `未发布` 段。
- 不提交：构建产物、`.dart_tool/`、真实凭据、个人域名/token、日志。
- 每个阶段结束更新 `PLAN.md` 状态与 `FEATURES.md`。

## 8. 已知边界

- 协议无版本协商：Host 升级可能改变字段；错误以 Host 回答为准。
  - 已知：DSH `0.2.3-alpha.4` 的 `session/modelCatalog` 返回 404，模型目录改走 `models/catalog`；
    `lib/state/models.dart` 已做回退，升级时用 `tool/probe.dart` 复测。
- 远程 Web 插件 UI（任意 React 组件）不可原生复刻；只渲染 `ChatTranscript` 与约定的声明式卡片。
- 文件/终端能力取决于 Host 版本与插件；缺失时给明确空态。
