---
name: dsh-android-dev
description: 修改本仓库 dsh-android（远程 DSH 的 Flutter Android 客户端）时使用：新增功能、修 bug、调整连接或 dsh_client 协议调用、改聊天/主题 UI、跑构建与测试、同步文档之前，先用它定位模块、守住分层与中文/主题约束、跑对验证。
---

# dsh-android 开发

这是改本仓库的操作手册。它不复制 `AGENTS.md` 的硬规则，也不复制 `docs/` 的细节：

- **规则**以 `AGENTS.md` 为准；**范围**以 `docs/PLAN.md` §0 和 `docs/FEATURES.md` 为准。
- **代码是事实来源**。文档与代码冲突时先按代码做，再把文档修正放进同一个提交。
- 加载本 skill **不扩大范围**：`docs/PLAN.md` 里 CUT 的功能（本地引擎、SSH、中继、手机操控、i18n、语音、联网搜索等）仍然不做。

## 0. 先跑三条

`flutter`/`dart` 默认不在 PATH，`ANDROID_HOME` 可能为空；下面的写法两者都兜住：

```bash
git status --short && git log --oneline -3
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
export PATH="$HOME/dev/flutter/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
flutter --version    # 当前钉版 Flutter 3.47.7 / Dart 3.13.5；不一致先看 docs/BUILD.md
```

路径不同时先用 `command -v flutter`、`ls "$HOME/Android/Sdk"` 确认；不要为了跑通临时改构建链。

## 1. 按任务读最少的东西

| 任务 | 先读 | 需要时再看 |
|---|---|---|
| 判断该不该做、怎么验收 | `docs/PLAN.md` §0、`docs/FEATURES.md` | `AGENTS.md` 规则 1 |
| 连接/认证/cookie/token | `lib/client/connection.dart`、`lib/client/host_store.dart`、`docs/API_COOKBOOK.md` §1 | `references/protocol.md` |
| 加/改协议调用 | `docs/API_COOKBOOK.md` 对应节、`third_party/dsh_client/lib` | `references/protocol.md` |
| 会话/聊天/审批/提问 | `lib/state/sessions.dart`、`lib/state/chat.dart`、`docs/ARCHITECTURE.md` §3–4 | `references/architecture.md`、`references/ui.md` |
| 改界面/主题/文案 | `docs/UI_REFERENCE.md`（先看 §1、§2、§7）、`lib/ui/theme/` | `references/ui.md` |
| 文件/终端/工作区 | `lib/state/files.dart`、`lib/state/terminal.dart`、`docs/API_COOKBOOK.md` §7–8 | `references/protocol.md` |
| 构建/依赖/发布 | `docs/BUILD.md`、`docs/adr/0007-build-toolchain-pins.md`、`docs/RELEASE.md` | `references/build-and-verify.md` |
| 测试/真机验证 | `docs/TESTING.md` §1–4 | `references/build-and-verify.md` |

不要一次读完 `docs/`：按任务读上表两三个文件，剩下按需查。

## 2. 标准改动流程

1. 在 `docs/FEATURES.md` 找到或新增 ID、验收、状态（`TODO`/`WIP`/`DONE`/`CUT`）；范围变化先改 `docs/PLAN.md`。
2. 先写能失败的测试：纯逻辑进 `test/state/` 或 `test/client/`，UI 进 `test/ui/`，协议先用 `tool/*_probe.dart` 对临时 Host 验证。
3. 状态和协议放对层：跨页状态进 `lib/state/<域>.dart`；协议调用封装在 `lib/client/` 或 vendored client 里，UI 不拼 JSON、不 new `DshClient`。
4. UI 只用主题令牌；改界面前对照 `docs/UI_REFERENCE.md` 的「必须一致」清单。
5. 补失败路径断言；测试不连真网络、不碰真 Keystore。
6. 跑 `flutter analyze && flutter test`。
7. 连接/聊天/文件/终端改动，用探针或真机补证据，写进 `docs/TESTING.md` 执行记录或提交说明。
8. 同提交更新文档和 `docs/CHANGELOG.md`；改到构建/依赖时再跑一次 `tool/build_apk.sh`。

## 3. 代码放哪里

| 要加的东西 | 放哪 | 不要 |
|---|---|---|
| 协议调用/能力探测 | `lib/client/` 或直接由 `lib/state/` 调 vendored client；模型进 state | UI 里拼 JSON、直接 `rpc.call` |
| 跨页状态 | `lib/state/<域>.dart` + Riverpod provider | 在 widget 里 new 长生命周期对象 |
| 新页面 | `lib/ui/<域>/` | 把业务逻辑写进 widget |
| 主题令牌 | `lib/ui/theme/`，先加令牌再改页面 | 魔法色值、圆角、时长 |
| 协议探针 | `tool/*_probe.dart` | 把真 Host 测试塞进 `flutter test` |
| 文档 | `docs/` 按 `docs/README.md` 的所有权表 | 只改 CHANGELOG |

## 4. 验证矩阵

| 改动 | 必跑 | 额外证据 |
|---|---|---|
| 纯逻辑（地址解析、排序、折叠） | `flutter test test/client test/state` | 至少一条失败路径 |
| 连接/认证 | 上述 + `dart run tool/probe.dart`（设 `DSH_PROBE_URL`） | 探针输出：mux ready、会话数 |
| 聊天/审批/提问/流式 | `flutter test test/state test/ui` + mock 探针 | `interaction_probe` / `chat_probe` 输出 |
| UI/主题 | 相关 widget 测试 | 手机/平板尺寸各看一次；对照 UI_REFERENCE |
| 文件/终端/附件 | 相关 `test/ui` + 真机 | `docs/TESTING.md` §4 对应项 |
| 构建/依赖钉版 | `tool/build_apk.sh`（debug） | APK 路径、安装启动 |
| dsh_client 升级 | `dart analyze third_party/dsh_client` + 全量测试 | `probe`/`chat_probe` + TESTING §4 的 1–7 项 |

代码改动的底线是 `flutter analyze && flutter test`。纯文档/skill 改动不跑 Dart，但要做 `git diff --check` 和路径核对。

## 5. 文档同步

| 改了什么 | 同提交更新 |
|---|---|
| 用户可感知行为 | `docs/CHANGELOG.md`（`未发布` 段） |
| 范围/阶段/验收 | `docs/PLAN.md`、`docs/FEATURES.md` |
| 模块边界/状态所有权/连接流程 | `docs/ARCHITECTURE.md`；难回退的决定新增 `docs/adr/` |
| 设计令牌/聊天布局/输入框/抽屉 | `docs/UI_REFERENCE.md` |
| `dsh_client` 调用方式/版本差异 | `docs/API_COOKBOOK.md` |
| 测试层/测试基建 | `docs/TESTING.md` |
| 构建链/凭据边界/升级流程 | `docs/BUILD.md`、`docs/MAINTENANCE.md` |
| 发布流程/签名 | `docs/RELEASE.md` |

`docs/README.md` 有完整所有权表；ADR 只增不改。

## 6. 常见坑

1. **PATH 没配**：`flutter`/`dart` 不在默认 PATH；`ANDROID_HOME` 可能为空。先按 §0 导出。
2. **直接 `flutter build apk`**：会从远端拉约 400MB engine。用 `tool/build_apk.sh`（本地 engine Maven 仓）。
3. **动 `dependency_overrides`**：三项是 AGP 9 兼容所需；解除前读 `docs/BUILD.md` 与 ADR-0007，并跑完整构建 + 真机。
4. **两个 `DshClient`**：只从 `connectionProvider` 拿；`ConnectionController` 是唯一持有者，页面不 new、不 close。
5. **分层破坏**：`lib/client/` 不 import Material/Widgets；`lib/state/` 不 import `lib/ui/`。analyze 不一定报，但架构坏了。
6. **魔法视觉值**：颜色/圆角/间距/动效从 `lib/ui/theme` 取；`docs/UI_REFERENCE.md` 里的 `app/lib/...` 是 dsh-Go 源码，不是本仓库路径。
7. **引入 i18n**：不做 ARB/l10n/语言切换；中文常量，`MaterialApp.locale` 固定 `zh_CN`。
8. **凭据外泄**：token/cookie 只进 secure storage；日志/错误/文档不出现完整 query；展示旧内容用 `maskSecrets`（`lib/ui/common/format.dart`）。
9. **误读协议语义**：`ApprovalDecision.pass` 不是永久允许；`readFile` 是流式回调；`uploadFile` 只是下一条 prompt 的附件 staging。详见 `references/protocol.md`。
10. **照抄文档旧信息**：`test/integration/`、`dshClientFactoryProvider`、`strings.dart` 等在文档里出现过但当前不存在；先核对代码目录。

## 7. 提交前

```bash
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
export PATH="$HOME/dev/flutter/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
flutter analyze
flutter test
git diff --check
git status --short
```

再确认：FEATURES/CHANGELOG/docs 已更新；没有 `build/`、`.dart_tool/`、真实凭据、本机镜像；提交信息用 `<域>: <做了什么>`。

## 8. 细节参考

| 文件 | 解决什么 |
|---|---|
| `references/architecture.md` | 当前模块地图、状态所有权、三条主数据流、已知文档漂移 |
| `references/protocol.md` | `dsh_client` 调用位置、能力探测、协议坑、探针、升级流程 |
| `references/ui.md` | 主题令牌入口、聊天渲染链、UI_REFERENCE 用法、widget 测试 |
| `references/build-and-verify.md` | 环境、构建、钉版/签名、测试注入、mock 探针、真机清单 |

## 9. 维护本 skill

最后核对：2026-12-09（代码状态 `de41b9a`）。代码地图、路径、命令、钉版变化时，在同一个提交里更新本 skill；不要复制 `docs/` 原文，只维护「路由 + 当前事实 + 差异」。
