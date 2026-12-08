# 测试与验收

## 0. 原则

- 先测**纯逻辑**（地址解析、凭据、错误映射、状态折叠），再测 widget，最后才用真实 Host 做端到端。
- 测试不能依赖真实 token、真实域名、外网。真实 Host 验证单独记录，不塞进 `flutter test`。
- 每个功能至少有一个“失败路径”断言：错误不是被静默吞掉。
- 修 bug 先写能复现的测试，再改代码。

## 1. 分层

| 层 | 位置 | 跑什么 | 不跑什么 |
|---|---|---|---|
| 单元 | `test/client/`, `test/state/` | 解析、映射、纯状态机 | 网络、插件 |
| Widget | `test/ui/` | 页面结构、输入校验、空/错态、交互回调 | 真实 HTTP/WS |
| 协议 | `test/integration/` | fake Host / 录制帧，登录→列表→watch→prompt | 真机专属能力 |
| 真机 | 手动清单 | 真实 `dsh web`、TLS、断网、长会话、文件、终端 | CI |

## 2. 命令

```bash
flutter pub get
flutter analyze
flutter test
flutter test test/client/web_host_test.dart   # 单文件
flutter build apk --debug                     # 构建底线
```

Android SDK 用户级安装：

```bash
export ANDROID_HOME="$HOME/Android/Sdk"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
flutter doctor
```

## 3. 测试基建约定

- `ProviderScope` 覆盖 `sharedPreferencesProvider`（`SharedPreferences.setMockInitialValues`）和 `hostStoreProvider`（内存实现）——不在测试里碰真实 Keystore。
- `dshClientFactoryProvider` 允许注入 fake client；连接层测试不建真 socket。
- Widget 测试固定 `MediaQuery` 尺寸：手机 390×844、平板 1024×768。
- 时间相关断言用固定 `DateTime`/可控 clock，不 `sleep`。

## 4. 真机验收清单

1. 冷启动 → 输入真实 HTTPS 域名 + token → 会话列表出现。
2. 杀进程重开 → 不重贴 token 能进入（cookie 生效）。
3. 错误 token → 提示“token 被拒绝”；错误 Host → 提示检查 `--trusted-host`。
4. 发一条消息 → 流式正文 → 停止 → 历史重进仍完整。
5. 审批/提问各应答一次；换客户端后旧卡片提示失效。
6. 断网 10 秒再恢复 → 自动重连，转录重建不重复。
7. 文件列表/预览/上传；终端执行 `pwd` 与 `ls`。
8. 切换主机不串会话、不串凭据。
9. 亮/暗/跟随系统切换；旋转/平板布局。
10. 长会话（>200 条）滚动与流式更新无明显卡顿。

## 5. 记录

在 `docs/CHANGELOG.md` 或提交说明里写：实际执行的命令、结果、未运行的项及原因（例如“无 arm64 设备，未跑真机”）。


## 6. 执行记录

### 2026-12-08，Redmi Note 5（Android 11，arm64，LineageOS）+ dsh 0.2.3-alpha.4

工具链：Flutter 3.47.7 / Dart 3.13.5 / JDK 21 / AGP 9.1.0 / Gradle 9.3.1。

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 静态检查 | `flutter analyze` | No issues found |
| 单元 + widget | `flutter test` | 64 passed |
| 连接探针 | `dart run tool/probe.dart "dsh web: http://127.0.0.1:42687/?token=…"` | mux ready，sessions 0，`models/catalog` 0 provider（临时 Host 无 key） |
| 聊天探针 | `dart run tool/chat_probe.dart …` | session 创建、prompt accepted、收到 snapshot/turn/stream/error；转录 2 项 |
| Debug APK | `tool/build_apk.sh` | 构建成功，安装启动 |
| Release APK | `tool/build_apk.sh --release` | 80 MB，安装启动；dart 侧同 debug |
| 配对 | 输入 `http://127.0.0.1:42687` + token | 进入会话列表；地址/token 校验生效 |
| cookie 免 token | 杀进程重开 | 2s 内进入首页（instrumented 计时 2059ms） |
| 聊天发送 | 输入 `test123` → 发送 | 用户气泡持久化；Host 返回无 key 错误卡；无崩溃 |
| 文件 | 会话操作 → 工作区文件 | 列出 `/tmp`；图片文件预览成功 |
| 草稿 | 输入后切会话/重开页面 | 按 host+session 恢复；`test/state/drafts_test.dart` |
| 目录筛选（状态层） | `test/state/sessions_test.dart` | cwd 分组/去尾斜杠/最后一段标签/子代理忽略/按目录过滤 |
| 目录筛选（widget） | `test/ui/sessions_pane_test.dart` | 「全部目录」→ 选择 alpha → 列表只剩 alpha → 切回全部 |
| 完成轮折叠（widget） | `test/ui/chat_entries_test.dart` / `tool_group_test.dart` | 完成轮收为「已完成 · N 次工具调用」；运行中轮不折叠；孤儿 `tool` 占位过滤 |
| 实时思考（widget） | `test/ui/message_rows_test.dart` | 流式时自动显示思考正文；结束后收起为预览 |
| 斜杠命令 | `test/state/commands_test.dart` / `test/ui/slash_palette_test.dart` | `/comp` 前缀过滤、中文别名、面板点击；真机 `/` 面板显示「压缩 /compact」 |
| Goal/Todo/子代理 | `test/ui/dock_bars_test.dart` / `test/ui/message_rows_test.dart` | 目标条、待办 1/3+展开、subagent 结果解析与打开回调 |
| 工具详情/等待 | `test/state/waiting_test.dart` / `test/ui/message_rows_test.dart` | 仅请求已开始且无首 token 时 `waitingForFirstToken=true`；收到 reasoning 或 turn 结束后为 false；bash description/命令/超时 |
| 图片预览 | `test/ui/tool_images_test.dart` + 真实 Host `read_image` | resultParts 含 `ImagePart`；缩略图点击打开 `InteractiveViewer` 全屏 |
| 权限/用量/脚注 | `test/state/usage_test.dart` / `test/ui/usage_ring_test.dart` / `test/ui/turn_footer_test.dart` | 上下文 25%、权限中文名、最终回答下方「步数 · 耗时」与复制菜单；真机 40% 环、用量弹层、权限弹层 |
| 主机 Header/HTTP | `test/client/connection_test.dart` / `web_host_test.dart` | http 地址允许；空 token 匿名尝试；headers 进 secure storage 并传给连接器 |
| 输入焦点/折叠 | 真机操作 | 点顶栏/菜单/抽屉返回后不自动弹键盘；未聚焦时输入框为单行 `＋ / 提示 / 圆环 / 发送`；用户提示词在折叠轮上方外露 |
| 真机远程 Host | 2026-12-08 实际 `dsh web` | 完成轮显示「已完成 · 13 次工具调用」；孤儿工具不再成排；目录筛选显示「全部目录 48」 |
| 多主机（状态层） | `test/state/hosts_test.dart` | 编辑非活动主机不抢 active；当前主机置顶、其余按最近使用；删除活动主机切到剩余主机并清凭据；改地址清 cookie/token，仅改名保留 |
| 大屏 | `wm size 1800x2880` + `wm density 320`（900dp） | 侧栏常驻 + 内容分栏正常，无溢出 |
| 终端 | 会话操作 → 终端 → `pwd` | 显示 `/tmp`；键盘输入/输出正常 |
| 会话操作 | 三点菜单 | 文件/终端/重命名/归档；无 bridge 时删除隐藏 |
| 工作区管理 | 设置 → 管理工作区 | 页面可打开（真实 Host 增删未单独回归） |
| 构建设施 | `tool/build_apk.sh` | 首次构建从 40+ 分钟降到约 1 分钟（本地 engine 仓） |

### 未执行 / 待补

- 真实模型流式回复（临时 Host 无 provider key；不擅自使用用户 key）。
- 审批 / 提问 waterfall 的真实 Host 应答。
- 停止 UI、附件上传、多主机 UI 真机切换（状态层已测）、断网恢复、401 重新配对。
- 长会话（>200 条）性能与滚动回归。
- 正式 release 签名与 Play/商店分发。

### 2026-12-08，mock model 协议回归（不依赖真实 API key）

为避免使用真实 provider key，新增两个开发探针：

- `tool/mock_openai_server.dart`：本地 OpenAI-compatible 服务，按 prompt 返回流式文本、`bash`
  工具调用或 `ask_user_question` 工具调用；带工具结果时返回最终文本。
- `tool/interaction_probe.dart`：连接临时 `dsh web`，写入 `llm-pi-ai` 自定义 provider
  （`http://127.0.0.1:18080/v1` + 占位 key），创建会话并自动应答审批/提问。

运行：

```bash
dart run tool/mock_openai_server.dart --port 18080 &
DSH_HOME=/tmp/dsh-mock-home dsh --profile web --host 127.0.0.1 --port 0 --no-open
dart run tool/interaction_probe.dart "dsh web: http://127.0.0.1:PORT/?token=..."
```

结果：

| 场景 | 结果 |
|---|---|
| 流式文本 | `AssistantChatItem: Hello from mock`，逐段 `AssistantChunkEvent` |
| bash 工具 | `ToolChatItem: bash status=succeeded result=mock-tool-ok`，随后最终文本 |
| ask_user_question（真机 UI） | 提问卡显示「要继续执行吗？」→ 选「继续」→ 提交回答 → 工具行变「完成」，最终文本出现 |
| 停止（协议） | `cancel sent` 后 `NoticeChatItem: aborted: Stopped`；真机停止键因 mock 流时长与 adb 延迟未稳定复现，待补 |
| 审批（真机 UI） | 输入 `approval test` → 审批卡显示 `允许本次操作使用 danger-full-access…` → 点「允许一次」→ 工具成功、最终文本出现 |

该探针同时验证了 `models/catalog` 下自定义 provider 的模型会出现（`mock:mock-model`），
以及 `session/selectModel` 对自定义模型生效。
