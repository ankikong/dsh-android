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
| 协议 | `tool/*_probe.dart` | 临时 Host / mock provider：登录→列表→watch→prompt→审批/提问 | 真机专属能力 |
| 真机 | 手动清单 | 真实 `dsh web`、TLS、断网、长会话、文件、终端 | CI |

## 2. 命令

```bash
flutter pub get
flutter analyze
flutter test
flutter test test/client/web_host_test.dart   # 单文件
tool/build_apk.sh                             # 构建底线；不要直接用 flutter build 拉 engine
```

Android SDK 用户级安装：

```bash
export ANDROID_HOME="$HOME/Android/Sdk"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
flutter doctor
```

## 3. 测试基建约定

- `ProviderScope` 覆盖 `sharedPreferencesProvider`（`SharedPreferences.setMockInitialValues`）和 `hostStoreProvider`（内存实现）——不在测试里碰真实 Keystore。
- `dshConnectProvider` 允许注入 fake client；连接层测试不建真 socket。
- Widget 测试默认 surface 800×600；布局依赖宽度时显式设 `tester.view.physicalSize` 并 `addTearDown(tester.view.reset)`（例：`test/ui/host_switcher_test.dart` 用 1200×2400、dpr 3）。手机 390×844、平板 1024×768 是人工验收基准，不是统一夹具。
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
11. 会话里返回桌面、`force-stop` 后重开 → 回到上次会话；换主机不串会话。

## 5. 记录

在 `docs/CHANGELOG.md` 或提交说明里写：实际执行的命令、结果、未运行的项及原因（例如“无 arm64 设备，未跑真机”）。


## 6. 执行记录

### 2026-12-27，v1.0.3 发布构建

`pubspec.yaml` 升到 `1.0.3+4`（1.0.2+3 的下一版，versionCode 单调递增）。

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 静态检查 | `flutter analyze` | No issues found |
| 单元 + widget | `flutter test` | 252 passed |
| Release（universal） | `PUB_HOSTED_URL=https://pub.dev tool/build_apk.sh --release --both` | `app-release-universal.apk` 82 MB；`aapt2`：`versionCode='4'`、`versionName='1.0.3'`；ABI arm64-v8a / armeabi-v7a / x86_64；SHA-256 `16e0be2b…b191e0` |
| Release（arm64） | 同上 | `app-release-arm64.apk` 29 MB；`versionCode='4'`；`libapp.so` / `libflutter.so` 仅在 `lib/arm64-v8a`（aapt2 的 native-code 另列出其他 ABI 极小的 `libdatastore_shared_counter.so`）；SHA-256 `97eb769d…b984e7` |
| 签名 | `apksigner verify --print-certs` | 证书 `CN=DSH Android, OU=Release, O=ankikong`，SHA-256 `5a1b783e…5aa3fe`，与 1.0.2 同证书 |
| 覆盖升级 | redroid14 x86_64：`adb install -r app-release-universal.apk` + 启动 | 1.0.2（versionCode 3）原地升到 1.0.3（versionCode 4），`topResumedActivity` 为 `cn.ankikong.dsh/cn.ankikong.dsh_android.MainActivity` |
| b980400 | 未覆盖安装 | 保留机上 1.0.2+3 与已配置的主机/token；需要时单独 `install -r` |

### 2026-12-17，Markdown 文件预览默认渲染

`FilePreviewPage` 对 `.md` / `.markdown` 默认用聊天同款 `MarkdownView` 渲染，页头可切「源码」；
渲染内容包在 `ChatSessionScope` 里，相对链接/图片按当前 Markdown 文件所在目录解析。

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 状态单测 | `flutter test test/state/files_test.dart` | 通过：`.md` / `.markdown` 大小写不敏感，`.txt` / `.md.bak` 等不误判 |
| Widget | `flutter test test/ui/file_preview_test.dart` | 12 项通过：Markdown 默认渲染并可切源码、非 Markdown 仍显示源码且无切换、渲染后的相对链接按 `docs/notes.md` → `docs/other.md` 解析；原有二进制/文本断言不变 |
| 静态检查 | `flutter analyze` | No issues found |
| 全量 | `flutter test` | 252 passed |
| 构建 | `tool/build_apk.sh --debug --arm64` | 产出 `build/app/outputs/flutter-apk/app-debug-arm64.apk`（150M） |
| 真机 b980400 | `adb -s b980400 install -r app-debug-arm64.apk` 后用机上已配置主机打开「工作区文件」→ `AGENTS.md` | 默认显示渲染后的标题/列表/行内代码/链接，无 `#`/`**` 源码；右上角「源码」显示带行号原文，点「预览」恢复渲染 |
| 真机相对链接 | 渲染页点 `docs/README.md` | 推入 `FilePreviewPage`，标题 `README.md`，路径 `/data/src/dsh-android/docs/README.md`，正文默认渲染（表格/链接） |

### 2026-12-15，运行中默认发送方式跟随 Host（临时 Host 0.2.3-alpha.4）

DSH Web 的「繁忙时的发送行为」对应 Host 设置 `ui-conversation.busyEnter`。App 读
`settings/describe` 的该命名空间；连接、重连和 `settings/document-updated` 时刷新。

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 解析单测 | `flutter test test/state/server_settings_test.dart` | 1 项通过：`steer` → 插话，`queue`/缺失/空串/未知值 → 排队 |
| 输入条 widget | `flutter test test/ui/composer_test.dart` | 9 项通过：新增 Host 默认插话、一轮结束回到 Host 默认、运行中 Host 改默认时未手切跟随/手切保留本轮 |
| 静态检查 | `flutter analyze` | No issues found |
| 全量 | `flutter test` | 247 项通过 |
| 协议（默认） | 临时 `dsh web` 0.2.3-alpha.4（`DSH_HOME=/tmp/dsh-settings-home`）+ `dart run tool/probe.dart "dsh web: http://127.0.0.1:PORT/?token=…"` | `busyEnter: queue` |
| 协议（改配置） | 临时脚本 `settingsSection` / `setSetting('ui-conversation', ['busyEnter'], 'steer')`，再跑 `tool/probe.dart` | `busyEnter: steer`；`hostEvents` 收到 `SettingsUpdatedEvent(ns=ui-conversation, rev=1)`，改回 `queue` 后再收到 `rev=2` |
| 模拟器端到端 | redroid14 x86_64 + 临时 Host 0.2.3-alpha.4（`busyEnter=steer`）+ mock provider；`adb reverse tcp:17901` 配对后打开会话，API 发 `slow stream please` 触发运行中 | 输入框输入文字展开后显示「插话」，发送键提示「插话发送」，确认读到 Host 默认值 |
| 模拟器热更新 | 保持该会话运行，在 Host 把 `busyEnter` 改回 `queue` | 约 1.5s 内输入条自动变成「排队」、提示「排队发送」，确认 `settings/document-updated` 会触发重读 |

未跑：Redmi Note 5 物理机点按（端到端在 redroid14 验证；物理机未单独回归）。

### 2026-12-12，v1.0.2 发布构建

`pubspec.yaml` 升到 `1.0.2+3`（1.0.1+2 的下一版，versionCode 单调递增）。

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 静态检查 | `flutter analyze` | No issues found |
| 单元 + widget | `flutter test` | 224 passed |
| Release（universal） | `tool/build_apk.sh --release --both` | `app-release.apk` 82 MB；`aapt2`：`versionCode='3'`、`versionName='1.0.2'`；ABI arm64-v8a / armeabi-v7a / x86_64；SHA-256 `660bc004…b911c7` |
| Release（arm64） | 同上 | `app-release-arm64.apk` 29 MB；`versionCode='3'`；只含 `lib/arm64-v8a`；SHA-256 `4842c904…6c00ce` |
| 签名 | `apksigner verify --print-certs` | 证书 `CN=DSH Android, OU=Release, O=ankikong`，SHA-256 `5a1b783e…5aa3fe`，与 1.0.1 同证书 |
| 覆盖升级 | redroid14 x86_64：`adb install -r app-release.apk` | 1.0.1（versionCode 2）原地升到 1.0.2（versionCode 3），启动后 `topResumedActivity` 为本 app |
| b980400 | 未覆盖安装 | 保留机上 1.0.1+2 与已配置的主机/token；需要时单独 `install -r` |

### 2026-12-12，过程行统一（Redmi Note 5 b980400，release arm64）

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 静态检查 | `flutter analyze` | No issues found |
| 单元 + widget | `flutter test` | 224 passed |
| 过程行对齐（widget） | `flutter test test/ui/process_row_test.dart` | 思考、运行、工具组、整轮折叠的标签都在 36；四行箭头右缘相同；思考预览单行省略 |
| Release APK | `tool/build_apk.sh --release --arm64` | 29.7 MB，`install -r` 覆盖安装（数据/token 保留） |
| 真机（展开已完成轮） | 打开上次会话 → 点「已完成 · 3 次工具调用」→ 截屏量像素 | 子行「思考」「运行」标签同在 230px（83.6dp，含整轮展开缩进）；四行箭头右缘都在 1030px；工具行有细节时也走同名圆点分隔 |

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
| 权限/用量/脚注 | `test/state/usage_test.dart` / `test/ui/usage_ring_test.dart` / `test/ui/turn_footer_test.dart` | 上下文 25%、权限中文名、最终回答下方「步数 · 耗时」与复制菜单；`LiveUsageProjections` 叠帧/旧帧丢弃/切会话清空；真机 40% 环、用量弹层、权限弹层 |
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

### 2026-12-09，聊天文件链接（真机 + 临时 Host）

对齐 dsh-Go「回复里的文件链接可以点开」：链接解析在 `lib/ui/chat/markdown_links.dart`，
点击路由在 `lib/ui/chat/markdown_link_actions.dart`，预览仍用 `lib/ui/files/files_page.dart`。

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 链接解析 | `flutter test test/ui/markdown_links_test.dart` | 46 项通过：相对/绝对/`file://`/Windows 盘符/percent、`path:12` / `:12:5` 行号后缀、裸域名、外链白名单 |
| 点击路由 | `flutter test test/ui/markdown_link_actions_test.dart` | 文件链接推 `FilePreviewPage` 且路径按 cwd 展开；无会话 scope 不推；裸域名弹「在浏览器打开 host？」；无连接时显示「未连接主机，连接后重试。」而不是转圈 |
| 预览错误文案 | `test/state/files_test.dart` | not-found / not-allowed / 文件夹 / 未连接主机都有中文下一步 |
| 静态检查 | `flutter analyze` | No issues found |
| 全量 | `flutter test` | 124 项通过 |
| 构建 | `tool/build_apk.sh --debug --arm64` | `app-debug-arm64.apk` 构建成功（108 MB） |
| 真机连接 | Redmi Note 5 / Android 11；`adb reverse tcp:17800` 连本机临时 `dsh web` 0.2.3-alpha.4 | 配对成功，会话列表出现 |
| 文件链接 | 打开回复「文件在这里：[README.md](README.md)」→ 点 `README.md` | 推入 `FilePreviewPage`：标题 `README.md`，页头显示 `/tmp/dsh-link-e2e/workspace/README.md · 62 B`，正文带 1/2/3 行号 |
| 相对路径 | 回复里写 `README.md`，会话 cwd 为临时 workspace | 预览读到 cwd 下的文件，说明按会话 cwd 展开 |
| 行号后缀 | 回复里点 `markdown_link_actions.dart:18` | 标题不再带 `:18`，页头显示真实文件与 3.7 KB，正文从 1 开始带行号；修复前一直转圈 |
| 缺失文件 | 回复里点 `missing`（指向 `lib/does/not/exist.dart`） | 立即显示「文件不存在或已被移动。」+「重试」，不转圈 |
| 裸域名 | 点 `example.com` | 弹「在浏览器打开 example.com？」，取消后回到会话，没有拉起浏览器 |
| 返回栈 | 预览页左上返回 | 回到原会话，滚动位置与内容保持 |

未点：显式 `https` 外链的浏览器打开（避免验证时跳出 App）；真实模型生成的链接（临时 Host 用 mock provider，
未使用真实 API key）。

**转圈根因**：Riverpod 3 默认会对失败的 provider 自动重试（指数退避）；`FilePreviewPage`
在 `isLoading && hasError` 时走 `when` 的 loading 分支，所以 `not-found` 会表现为一直转圈。
`filePreviewProvider` 现在 `retry: (_, _) => null`，失败立即交给页面的错误态；另外 15 秒
超时兜底网络卡住。

### 2026-12-09，正文图片入口（点击进预览页）

回复里的图片走 `lib/ui/chat/markdown_image.dart`：网络 / `data:image` / 工作区文件；
正文只画一行入口，点击后才读文件并进预览页（工作区图复用 `FilePreviewPage`）。

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 分类/解码 | `flutter test test/ui/markdown_image_test.dart` | 8 项通过：http(s)、data:image、相对/绝对/file://、Windows 盘符、未知 scheme、data 解码 |
| Widget | 同上 | 正文只有「内嵌图片 / notes.png / a.png」入口，`Image` 数为 0；点 `data:image` 进 `ImagePreviewPage`，点工作区图进 `FilePreviewPage` |
| 真机 | Redmi Note 5 + 临时 `dsh web` 0.2.3-alpha.4；回复 `![预览](/tmp/dsh-link-preview-fixed.png)` 和 `![缺失](/tmp/dsh-link-missing.png)` | 正文显示两个文件名入口，没有内联 `ImageView`；点第一个进 `FilePreviewPage`，页头 `/tmp/dsh-link-preview-fixed.png · 600.4 KB`，图片可缩放 |
| 构建 | `tool/build_apk.sh --debug --arm64` | 构建成功 |

注：改成入口前，正文内联解码两张长截图会拖慢列表，且旧版没有图片 builder 时直接显示破图。

### 2026-12-09，二进制文件用其他应用打开（widget；真机待补）

不能预览的二进制文件在预览页显示「用其他应用打开」：先按 `readFile` 的 1 MiB 窗口下载到
`cache/open/<时间戳>/<文件名>`，再通过 `dsh/files` 通道调用 FileProvider + `ACTION_VIEW`
交给系统选择器；不需要存储权限，缓存只保留一天。

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 文件名/错误文案 | `flutter test test/ui/download_open_test.dart` | 路径分隔符/控制字符/空名；no-app / not-found / 磁盘写入 / 远端错误 |
| Widget | `flutter test test/ui/file_preview_test.dart` | 二进制预览显示「用其他应用打开」和图标；文本预览不显示 |
| 静态检查 | `flutter analyze` | No issues found |
| 全量 | `flutter test` | 137 项通过 |
| 构建 | `tool/build_apk.sh --release --arm64` | `app-release-arm64.apk` 29 MB，release 签名 |
| 清单检查 | `aapt2 dump xmltree --file AndroidManifest.xml` | `androidx.core.content.FileProvider`，authority `cn.ankikong.dsh.fileprovider`，只暴露 `cache/open/` |

未跑：真机系统选择器（Redmi Note 5 处于锁屏，无法解锁；debug 包也没有已配对 Host）。

### 2026-12-14，二进制文件保存到其他目录（Redmi Note 5，Android 11）

不能预览的文件在「用其他应用打开」之外新增「保存到其他目录」：点开后先按 Host version
缓存下载（缓存命中不重复下载），再通过 `dsh/files` 的 `saveFile` 调 `ACTION_CREATE_DOCUMENT`
弹系统「另存为」；原生从缓存复制到用户选的 URI，返回 true（已保存）/ false（取消）。
走 Storage Access Framework，不需要存储权限。

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 通道/错误文案 | `flutter test test/ui/download_open_test.dart` | 16 项通过：saveFile 参数、取消返回 false、no-save / save-failed / busy / not-found / 平台不支持 |
| Widget | `flutter test test/ui/binary_preview_test.dart test/ui/file_preview_test.dart` | 二进制预览同时显示两个按钮；保存未连接时提示且不调 saveFile；文本预览不显示 |
| 静态检查 | `flutter analyze` | No issues found |
| 全量 | `flutter test` | 243 项通过 |
| 构建/安装 | `tool/build_apk.sh --debug --arm64` + `adb install -r` | 构建成功，覆盖安装成功，原有主机配置保留 |
| 真机保存 | 工作区 `assets/fonts/DshIcons.ttf`（54,496 B） | 点保存显示「下载中…」→ 系统「另存为」预填 `DshIcons.ttf` → 保存后 App 提示「已保存到所选目录。」；`sha256sum` 与源文件一致 |
| 真机取消 | 同上，系统「另存为」按返回 | 回到预览页，无错误提示，按钮恢复可用 |
| 回归 | 同上，点「用其他应用打开」（缓存命中） | 直接弹系统选择器，不重复下载 |

### 2026-12-09，交付文件卡（`present`）

`present` 工具成功后 Host 追加 durable `deliverables/presented`；App 用 `presentedByTurn`
按轮折成 `ChatSnapshot.presentedByTurn`，`buildChatEntries` 在结束轮末尾插入
`TurnDeliverablesEntry`，UI 是默认折叠的 `DeliverablesCard`。

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 事件解析 | `presentedFilesOf` / `presentedByTurn`（`test/ui/chat_entries_test.dart` 通过传入的折后数据覆盖选择语义） | 同一轮按路径去重；结束轮卡片在最终回答后、脚注前 |
| 条目折叠 | `flutter test test/ui/chat_entries_test.dart` | 4 项新增：正常结束轮插卡、运行中不插、结束后补卡、中止轮挂最后一行 |
| Widget | `flutter test test/ui/deliverables_card_test.dart` | 默认折叠（文件名不可见）→ 点标题展开 → 文件名/说明/扩展名回退 → 点行回调；末尾括号说明剥离 |
| 静态检查 | `flutter analyze` | No issues found |
| 全量 | `flutter test` | 142 项通过 |
| 构建 | `tool/build_apk.sh`（debug 通用） | `app-debug.apk` 188 MB，安装启动 |
| 协议探针 | 临时 `dsh web` 0.2.3-alpha.4 + `tool/mock_openai_server.dart --port 18080` + `dart run tool/deliverables_probe.dart "dsh web: …"` | 输出 `event deliverables/presented seq=19`、`card turn=1 files=/tmp/dsh-deliver-workspace/report.md` |
| 真机/模拟器 | redroid14 x86_64（720×1280）+ `adb reverse tcp:47119` 连临时 Host；会话发送 `deliver the mock report` | 折叠卡显示「交付文件 · 1 个文件」；点开出现 `report.md / mock 交付文件`；点行进 `FilePreviewPage`，页头绝对路径 + 正文 3 行 |

未跑：物理机（Redmi Note 5 未解锁）；真实模型（临时 Host 用 mock provider，未用真实 API key）；
中止轮交付卡只覆盖单测，未在设备上造出中断场景。改动摘要卡（`workspace/changes`）未接。

### 2026-12-09，待办条不消失（数据源修复）

现象：截图（18:46）里上一轮已结束，底部待办条仍显示 `0/5 把 presented 事件按轮折进…`。

| 项 | 证据/操作 | 结论 |
|---|---|---|
| 会话数据 | 本会话 `session-da5110…` 日志：`todo/write` seq 508（18:30）写入 5 条，1 `in_progress` + 4 `pending`，0 `completed`；`turn/end` seq 1062（18:45）；下一轮 `turn/start` seq 1064（18:47:39） | 0/5 是数据本来如此：那一轮没有把待办标完成；不是 UI 丢状态 |
| DSH 语义 | `foldTodos`：`todo/write` 覆盖列表、`turn/start` 清空、`turn/end` 保留 | 回合结束后保留清单是有意行为（dsh-Go `TodoDockSummary.of` 同样只在列表为空时隐藏） |
| 代码 | `ChatController._publish` 原来读 `_transcript.projections.todos`；该投影只在 snapshot 更新，`todo/write`/`turn/start` 改的是 `_transcript.todos` | 旧列表在新一轮开始后也不会消失，轮内状态变化不刷新；`goal` 同样读错源 |
| 修复 | 改读 `_transcript.todos` / `_transcript.goal`；`goal` 操作取的 ref 一并改为折叠值 | 下一轮 `turn/start` 立即清空待办条，`goal/change` 实时生效 |
| 单测 | `flutter test test/state/todos_goal_fold_test.dart` | `todo/write` 立即生效、`turn/start` 清空、快照投影保持 null；`goal/change` 生效、`clear` 清空 |
| 静态检查 | `flutter analyze` | No issues found |
| 全量 | `flutter test` | 144 项通过 |
| 构建 | `tool/build_apk.sh --release --both` | `app-release.apk` 81 MB（universal：arm64-v8a/armeabi-v7a/x86_64）、`app-release-arm64.apk` 29 MB；`apksigner` 证书 `CN=DSH Android, OU=Release, O=ankikong`（正式 keystore，非 debug 回退）；`versionName=1.0.0 versionCode=1`；模拟器安装 release 包并启动通过 |

未跑：修复后的真机待办条复现（需要等下一轮开始）；数据与折叠语义已用本会话日志核对。

### 2026-12-09，APK 安装权限与下载缓存

| 项 | 命令/操作 | 结果 |
|---|---|---|
| APK 识别/错误文案 | `flutter test test/ui/download_open_test.dart` | `.apk` 大小写、`a.apks`/`a.apk.zip` 排除；`install-permission`/`no-settings` 有中文下一步 |
| 下载缓存 | `flutter test test/ui/download_cache_test.dart` | 同路径+版本复用；版本/文件名/会话变化不复用；空版本不复用；meta 损坏、文件缺失不复用；同版本重下只清这一版本目录 |
| 权限引导 widget | `flutter test test/ui/binary_preview_test.dart` | 无安装权限时先弹「需要允许安装应用」→「去设置」，不调用 `openFile`、不下载；有权限但未连接提示连接；普通二进制不检查安装权限 |
| 静态检查 | `flutter analyze` | No issues found |
| 全量 | `flutter test` | 154 项通过 |
| 模拟器：权限 | redroid14 x86_64 + 临时 `dsh web` 0.2.3-alpha.4（cwd 放 28.2 MB `update.apk`）；文件列表 → `update.apk` → 「下载并安装」 | 未授权时弹「需要允许安装应用」；点「去设置」进入本应用的 *Install unknown apps* 页，打开 Allow from this source |
| 模拟器：安装 | 返回后再次点「下载并安装」 | 下载完成（`cache/open/dl-f52f4cd5-849b88ab/update.apk` 29,614,340 B + `meta.json`），系统安装器弹出「Do you want to install this app?」 |
| 模拟器：缓存复用 | 取消安装 → 回预览页 → 再点「下载并安装」 | 2 秒内进入安装器；缓存目录与 `meta.json.savedAt` 不变，未重新下载 28 MB |
| 构建 | `tool/build_apk.sh`；`tool/build_apk.sh --release --both` | debug 成功；release universal 81 MB + arm64 29 MB，`apksigner` 仍是正式证书，`aapt2` 确认 `REQUEST_INSTALL_PACKAGES`；模拟器安装 release 并启动通过 |

未跑：物理机（Redmi Note 5 未解锁）；真实安装完成（只到系统安装确认弹窗，未真的覆盖安装）。

### 2026-12-09，侧栏底部合并与目录筛选默认跟随

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 状态层 | `flutter test test/state/sessions_test.dart` | 默认取当前会话 cwd（去尾斜杠）；无当前会话/会话无 cwd 时为全部；显式目录不随当前会话切换 |
| Widget | `flutter test test/ui/sessions_pane_test.dart` | 选中 alpha 时默认只显示 alpha；选「全部目录」后恢复；手动固定 alpha 后切到 beta 仍只显示 alpha；选「跟随当前会话」恢复按 beta 过滤 |
| 底栏布局 | 同上 | `新建会话` 主按钮 + `已归档` 图标键 + `设置` 图标键中心线一致；归档视图切换后图标/提示变成「取消归档/返回最近会话」 |
| 静态检查 | `flutter analyze` | No issues found |
| 全量 | `flutter test` | 157 项通过 |
| Debug 构建 | `tool/build_apk.sh --debug --arm64` | `app-debug-arm64.apk` 150 MB，debug 签名；Redmi Note 5 安装（`cn.ankikong.dsh.debug`）并启动到欢迎页 |
| Release 构建 | `tool/build_apk.sh --release --arm64` | `app-release-arm64.apk` 29 MB，`CN=DSH Android` 正式证书，`versionName=1.0.0` |

未跑：配对 Host 后的侧栏真机截图（本次只验证 debug 包安装/启动；筛选语义由 widget 固定 320×800 与 264dp 底栏宽度覆盖）。

### 2026-12-09，新对话模式选择 + 默认模型/标题实时更新

临时 `dsh web` 0.2.3-alpha.4（`DSH_HOME=/tmp/dsh-probe-home`，127.0.0.1:36797）+ mock provider；
redroid14 x86_64（720×1280）通过 `adb reverse tcp:36797` 连接。mock 模型用于发消息，未调用真实
provider key。

| 项 | 命令/操作 | 结果 |
|---|---|---|
| 状态层 | `flutter test test/state/sessions_test.dart test/state/agent_presets_test.dart` | `session/control` 基线/增量更新 title、agentPreset、nextModel、blank；逐 token 投影被忽略；旧列表快照不覆盖新投影；内置模式中文名/默认值/模型回退 |
| Widget | `flutter test test/ui/agent_preset_chip_test.dart` | 模式胶囊显示「PTC 模式」，弹层列出四种模式与说明；已开始会话显示「已固定」，行不可选 |
| 静态检查 | `flutter analyze` | No issues found |
| 全量 | `flutter test` | 166 项通过 |
| 构建 | `tool/build_apk.sh --debug` | universal debug 188 MB；redroid 安装并启动 |
| 新对话模式 | 新建会话 → 空态显示「标准模式 · 开始前可切换」→ 点开弹层 | 列出标准/PTC/极简/创造；标准带「新任务默认」；选 PTC 后胶囊变「PTC 模式」，Toast「已切换到「PTC 模式」」 |
| 默认模型 | 展开空态输入框 | 胶囊显示 `deepseek-flash`（`ModelCatalog.defaultSelection`），不再是「选择模型」；模型弹层当前项 `deepseek-official/deepseek-flash` |
| 首轮标题/模型 | 选 mock 模型 → 发送 `hello` | 顶栏标题变为 `Hello from mock`，侧栏会话行同步（无需杀进程）；模型胶囊保持 `mock-model` |
| 模式锁定 | 首轮后点模式胶囊 | 胶囊显示锁；弹层显示「已固定」与「要换模式请新建会话」，所有模式行变灰不可点 |
| 键盘空态 | 空态点输入框弹出键盘 | 空态可滚动，不再出现 `BOTTOM OVERFLOWED` |
| Release 构建 | `tool/build_apk.sh --release --both` | universal 82 MB + arm64 29 MB；`apksigner` 证书 `CN=DSH Android, OU=Release, O=ankikong`；`aapt2`：`cn.ankikong.dsh`、versionName `1.0.0`、versionCode `1`；release universal 安装到 redroid 并启动到欢迎页 |

未跑：物理机（Redmi Note 5 未解锁）；真实模型（临时 Host 用 mock provider）；Host 没有可用 provider
时的模式/模型空态（代码按空目录处理，未单独造 Host）。

### 2026-12-10，运行中发送（排队/插话）与窄屏输入条

现象：DSH 工作时输入条主键一律是停止，输入了文字也没有发送入口，插话和「等本轮结束再发」都做不到。

| 项 | 证据/操作 | 结论 |
|---|---|---|
| Widget | `flutter test test/ui/composer_test.dart` | 6 项：运行中空输入=停止；输入文字后主键=发送，工具提示「排队发送 / 插话发送」；生成中点发送会走 `chatProvider.send`（未连接时提示「发送失败」）；空闲输入=发送；一轮结束后回到排队；360dp 长模型名 + 2 条排队 + 用量环时发送键不出屏 |
| 旧实现对照 | 用 `HEAD` 的 `composer.dart` 跑同一文件 | 4 项失败（运行中仍是停止键、文案是旧提示），确认测试能捕获该问题 |
| 窄屏溢出 | 360dp（1080×1920 @3x）临时探针 | 修复前运行中展开输入条 `RenderFlex overflowed by 45px`，发送键右边缘 389 > 360；修模型胶囊为剩余宽度 + 文字省略后无异常，右边缘 344 |
| 协议 | 临时 `dsh web` 0.2.3-alpha.4 + `tool/mock_openai_server.dart` + `tool/queue_steer_probe.dart` | 慢速流式回复运行中，`queue` / `steer` 均 accepted；inbox 里 `queue` → `next-turn`（steering=false），`steer` → `next-step`（steering=true）；输出 `RESULT queue_in_next_turn=true steer_in_next_step=true` |
| 静态检查 | `flutter analyze` | No issues found |
| 全量 | `flutter test` | 179 项通过 |

未跑：真机 UI 的点按端到端（按键切换/发送调用已由 widget 覆盖，Host 侧接收已由协议探针覆盖；本机
设备可用，但本次没做 UI 自动化）。Host 拒绝 `steer` 时的错误文案沿用输入条通用「发送失败」提示。

### 2026-12-10，v1.0.1 发布构建

`pubspec.yaml` 升到 `1.0.1+2`（首个发布，此前无 tag）。

| 项 | 证据/操作 | 结论 |
|---|---|---|
| Release（universal） | `tool/build_apk.sh --release --both` | `app-release.apk` 84.9 MB；`aapt2 dump badging`：`versionCode='2'`、`versionName='1.0.1'`；`apksigner` 证书 `CN=DSH Android, OU=Release, O=ankikong` |
| Release（arm64） | 同上 | `app-release-arm64.apk` 29.6 MB，`versionCode`/`versionName` 与证书同上 |
| 覆盖安装 | `adb -s 127.0.0.1:5555 install -r app-release.apk` | 从 1.0.0（versionCode 1）原地升到 1.0.1（versionCode 2），签名一致 |
| 启动 | `am start -n cn.ankikong.dsh/cn.ankikong.dsh_android.MainActivity` | 进程存活，`topResumedActivity` 为该 Activity |

未跑：真机（Redmi Note 5）；CI 发版工作流（tag 由工作流自动创建）。

### 2026-12-11，通知二级页 + 分类/系统声音震动（Redmi Note 5，Android 11）

| 项 | 证据/操作 | 结论 |
|---|---|---|
| 状态层 | `flutter test test/state/notifications_test.dart` | 12 项：默认/老配置迁移、分类持久化、权限拒绝不改状态、关闭总开关停保活、测试提醒只在总开关打开时发 |
| 页面/widget | `flutter test test/ui/notifications_page_test.dart` | 8 项：入口汇总与跳转、子开关禁用、权限提示条、测试提醒调用、三类全关提示、再次授权后收掉旧提示 |
| 真机入口 | 设置 → 通知设置 | 一级页只剩一个入口；二级页总开关/三类/提醒方式说明/测试提醒/保活/系统入口齐全，不再有 App 内铃声/震动开关 |
| 提醒通道 | App 启动后 `dumpsys notification --noredact` | 只有一个 `dsh_alerts_v3`「DSH 提醒」：importance=4、`mSound=content://settings/system/notification_sound`、`mVibration=[0,250,200,250]`、`mVibrationEnabled=true`，无通道组 |
| 测试提醒 | 打开总开关后点「发送测试提醒」 | 通知记录为 `channel=dsh_alerts_v3`；`dsh_alerts`、`dsh_alert_sound[_vibrate]`、`dsh_alert_vibrate`、`dsh_alert_silent` 均为 `mDeleted=true` |
| 系统入口 | 通知页「系统通知设置」 | 系统页只显示一个「DSH 提醒」和「DSH 保活」；点进提醒通道，高级里有「提示音：默认通知提示音」「振动：开」；页面显示「已删除 6 个类别」（本机经历过开发中间通道；1.0.1 升级只会删 1 个） |
| 全新安装 | redroid 卸载重装最终包后 `dumpsys notification` | 只有 `dsh_alerts_v3`，没有 `mDeleted` 的旧类别；清理不存在的旧通道不会在系统里留下「已删除类别」 |
| 保活 | 打开/关闭「状态栏保活」 | `dumpsys activity services`：`isForeground=true foregroundId=4101`，通道 `dsh_keepalive` importance=2；关闭后服务记录消失 |
| 持久化 | `am force-stop` 后重开 | 总开关/三类保持，一级页摘要同步；验证后已把真机总开关恢复为关闭 |
| 静态/全量 | `flutter analyze`、`flutter test` | No issues；199 项通过 |
| 构建 | `tool/build_apk.sh --debug --arm64` | Kotlin 编译通过，APK 覆盖安装成功 |

未做听觉确认：设备处于勿扰（`zen_mode=1`）+ 振动模式、通知音量为 0，测试提醒不会出声；通道的 `mSound` / `mVibration` / `mImportance` 已由 `dumpsys` 和系统通道设置页核对。

### 2026-12-11，Android 13+ 通知权限（redroid14，Android 14，x86_64）

| 项 | 证据/操作 | 结论 |
|---|---|---|
| 首次拒绝 | 设置 → 通知设置 → 打开「允许通知」→ 系统弹窗选 DON'T ALLOW | 开关保持关闭；提示「通知权限未授予，请到系统设置里允许通知」+「去设置」；`dumpsys package` 为 `granted=false` |
| 再次允许 | 再点开关 → ALLOW | 开关打开，三类提醒可操作；`granted=true` |
| 系统里撤销 | `pm revoke ... POST_NOTIFICATIONS`，home 后切回 | 通知页显示「系统通知已关闭」提示条和「去设置」 |
| 去设置 | 点提示条「去设置」 | 打开系统「DSH 远程」通知页，显示未允许通知 |
| 清理 | `pm clear` + `pm revoke` | 恢复未配置状态 |

未复测：再次授权后旧 snackbar 收掉（安装包为修复前；该行为由 `test/ui/notifications_page_test.dart` 覆盖）。

### 2026-12-12，全局后台通知 + 通知点击跳转（双机真机回归待补）

| 项 | 证据/操作 | 结论 |
|---|---|---|
| 状态层 | `flutter test test/state/notifications_test.dart` | 13 项：默认/迁移含「任务结束」、四个分类持久化、`turnEnd` 开关门控、测试提醒（`TurnCompletionTracker` 已随全局通知移除） |
| watcher | `flutter test test/ui/notification_watcher_test.dart` | 8 项：其它会话审批/提问/失败提醒、前台静默、审批 `eventId` 去重、`running→false` 结束、无基线不报、子代理结束不单独报、失败后结束不重复 |
| 点击跳转 | `flutter test test/ui/notification_tap_handler_test.dart` | 3 项：冷启动取 pending 会话、运行中收 `openSession`、跳转前回到根路由 |
| 全量 | `flutter analyze`、`flutter test` | No issues；227 项通过 |
| 真机（Intent） | debug 包，`am start --es cn.ankikong.dsh_android.SESSION_ID <id>` 冷启动/热启动 | `SharedPreferences` 的 `session.selection` 从会话 A 切到目标会话 B，再切回 A；冷启动和 `onNewIntent` 两条路径均生效 |
| 真机（真实通知） | 用户双机测试旧包 | 旧包只有当前打开会话有通知；新包待双机回归：切到其它会话后，由 Host 产生审批/提问/失败/结束，并点通知跳到对应会话 |

### 2026-12-13，侧栏空白会话只在当前时显示（Redmi Note 5，Android 11）

| 项 | 证据/操作 | 结论 |
|---|---|---|
| 状态层 | `flutter test test/state/sessions_test.dart` | 新增 7 项：当前空白可见并置顶、归档列表隐藏空白、工作区/cwd/无目标复用、多条空白取最近、已开始/归档/子代理不复用 |
| 侧栏 widget | `flutter test test/ui/sessions_pane_test.dart` | 新增 1 项：空白行只在选中时出现并置顶 |
| 全量 | `flutter analyze`、`flutter test` | No issues；235 项通过 |
| 构建/安装 | `tool/build_apk.sh --debug --arm64`；`adb -s b980400 install -r` | 构建成功，覆盖安装保留主机与凭据 |
| 真机（隐藏） | 在 `dsh-android` 工作区新建会话 → 抽屉显示「26 个会话」且「新会话」置顶 → 切到 `dsh-go 使用 SQLite 的用途` → 再开抽屉 | 「新会话」行消失，计数变「25 个会话」；会话仍留在 Host，只是不再列出 |
| 真机（复用） | 同一工作区再次「新建会话」→ 选 `dsh-android` | `shared_prefs` 的 `session.selection.v1` 仍是首次的 `session-ed14cff8-…`，没有新建会话 id |
| 真机（草稿） | 在该空白输入 `draft-test-123` → 切到别的会话 → 再新建并选 `dsh-android` | 输入框恢复 `draft-test-123`；验证后已清空该草稿 |

未跑：无工作区（Host 默认目录）的复用只在 `reusableBlank` 单测覆盖；真机本轮都用 `dsh-android` 工作区。

### 2026-12-12，运行中插话排序（轮内切片）

| 项 | 证据/操作 | 结论 |
|---|---|---|
| 回归测试 | `flutter test test/ui/chat_entries_test.dart` | 11 项通过；新增「轮内插话按 seq 落在过程与最终回答之间」：两条插话都在各自 seq 位置、各片 key 唯一、脚注仍取最终回答 |
| 全量 | `flutter analyze`、`flutter test` | No issues；209 项通过 |
| 真机 | Redmi Note 5，当前会话滚到 00:45 插话 | `你在干什么` 现在位于「已完成 · 6 次工具调用」过程行和后续回答之前；修复前它排在上一轮结果/脚注之后 |

未跑：失败重试导致中间内容消失的独立复现（本次两个 `llm/retry` 都是图片预算/超时重试，没有可显示的部分输出；若仍复现需另抓事件流）。

### 2026-12-12，返回/杀进程后恢复上次会话（Redmi Note 5，Android 11）

| 项 | 证据/操作 | 结论 |
|---|---|---|
| 状态层 | `flutter test test/state/session_selection_test.dart` | 6 项：按主机存取、坏值回落、同主机冷启动恢复、别的主机不套用、`select`/`clear` 跨容器生效、`dropIfMissing` 清掉已删会话、切主机不串会话 |
| 全量 | `flutter analyze`、`flutter test` | No issues；215 项通过（新增 6 项） |
| 构建/安装 | `tool/build_apk.sh --debug --arm64`；`adb -s b980400 install -r` | APK 构建成功，覆盖安装保留主机与凭据 |
| 返回后重开 | 会话里 `input keyevent 4` → 桌面 → `am start` | 连接完成后直接进入该会话页，不再落回首页 |
| 杀进程重开 | `am force-stop cn.ankikong.dsh.debug` → `am start` | 同样直接进入该会话页 |
| 持久化内容 | `run-as cn.ankikong.dsh.debug cat shared_prefs/FlutterSharedPreferences.xml` | `session.selection.v1` 为 `{"hostId":"web-…","sessionId":"session-…"}`；不含 token/cookie |

未跑：双主机真机切换（本机只配置了一台主机），主机切换由状态层单测覆盖；Host 上删除会话后重开的回落，由 `dropIfMissing` 单测覆盖。
