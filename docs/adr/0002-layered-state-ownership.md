# ADR-0002: 分层目录与单一状态所有权

- 状态：接受
- 日期：2026-12-07
- 关联：F0.1

## 背景

聊天、连接、文件、终端共享一个 `DshClient`，如果页面各自建连接或各自缓存会话，很容易出现
重复连接、凭据串线、状态不同步。需要一个能长期扩展且可测试的边界。

## 决定

采用 `ui/ -> state/ -> client/ -> dsh_client` 的单向依赖：

- `client/`：纯 Dart 基础设施（地址、存储、连接），不 import Flutter。
- `state/`：Riverpod 手写 Notifier，拥有全部跨页状态；`ConnectionController` 是唯一持有
  `DshClient` 的对象。
- `ui/`：只做渲染与交互，调用 notifier 方法；不拼协议 JSON。
- 通过 provider 注入 `SharedPreferences`、`HostStore`、`DshClient` 工厂，便于测试。

## 后果

- 正面：连接生命周期单点、可注入、可单测；页面可替换。
- 负面：状态文件会比页面多一层跳转；需要严格 review 依赖方向。
- 守卫：代码评审 + `TESTING.md` 的测试基建；后续可加 import 方向检查。

