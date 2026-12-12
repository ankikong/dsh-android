# 构建、测试与验证

**用途**：跑命令、出包、判断该验证到哪一层。环境/版本细节以 `docs/BUILD.md` 为准，发布以 `docs/RELEASE.md` 为准。

## 1. 环境

`flutter`/`dart` 默认不在 PATH，`ANDROID_HOME` 可能为空：

```bash
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
export PATH="$HOME/dev/flutter/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
flutter --version
```

当前钉版：Flutter 3.47.7 / Dart 3.13.5 / JDK 21 / AGP 9.1.0 / Gradle 9.3.1。升级 Flutter 会牵动 AGP 9 钉版和 engine Maven 仓，先读 `docs/BUILD.md` 与 ADR-0007。

## 2. 日常命令

```bash
flutter pub get
flutter analyze
flutter test
flutter test test/state/hosts_test.dart      # 单文件
flutter test test/client test/state           # 一层
```

只改文档/skill 时不必跑 Dart；做 `git diff --check` 与路径核对即可。

## 3. 出包

```bash
tool/build_apk.sh                    # debug，全 ABI
tool/build_apk.sh --release          # release，全 ABI
tool/build_apk.sh --release --arm64  # release，仅 arm64-v8a
tool/build_apk.sh --release --both   # 通用 + arm64 都保留
```

产物在 `build/app/outputs/flutter-apk/`：

| 文件 | 用途 |
|---|---|
| `app-debug.apk` | 日常安装/调试 |
| `app-release.apk` | 通用 release（默认复制为 `app-release-universal.apk`） |
| `app-release-arm64.apk` | 现代手机，体积更小 |

安装：`adb install -r <apk>`；模拟器/远程 Host 常配 `adb reverse tcp:<PORT> tcp:<PORT>`。

脚本做的事：用本机 Flutter SDK 缓存重建 Android engine Maven 工件，在 `127.0.0.1:8099` 起临时静态仓，再调 `flutter build apk`。依赖 `python3` 和 `curl`；可用 `DSH_FLUTTER_MAVEN_PORT`、`DSH_FLUTTER_MAVEN_DIR` 改端口/目录。首次 Gradle/AGP 依赖解析仍可能慢。

**不要默认直接 `flutter build apk`**：会从远端拉约 400MB engine。确实网络好时 `docs/BUILD.md` 也给了直接命令，但不要把它当默认路径。

## 4. 依赖钉版与签名

`pubspec.yaml` 的 `dependency_overrides` 三项是 AGP 9 兼容所需：

| 包 | 钉在 | 原因 |
|---|---|---|
| `shared_preferences_android` | 2.4.28 | 2.5.x 改用 `package:jni`，在 AGP 9 下缺依赖编译失败 |
| `path_provider_android` | 2.2.17 | 2.3.x 同样引入 jni；本 app 不需要 JNI 路径 |
| `url_launcher_android` | 6.3.33 | 6.3.35 用了 core-ktx 的 `toUri` 却没声明 core-ktx |

解除/升级前：读 `docs/BUILD.md` §4 与 ADR-0007，跑完整 `tool/build_apk.sh` + 真机启动。不要为了消一个 warning 顺手改。

签名：

- 本地 release 用 `android/key.properties`（已 gitignore）或环境变量 `ANDROID_KEYSTORE_FILE`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`。
- CI 用 Secrets：`ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`，工作流还原到临时文件。
- 没配置时回退 debug 签名：能装，但不能覆盖正式包（签名不一致）。
- 版本真源是 `pubspec.yaml` 的 `version: X.Y.Z+N`；CI 由它推导 tag `vX.Y.Z`。发版步骤见 `docs/RELEASE.md`。

## 5. CI

只有一个发布工作流 `.github/workflows/release.yml`（`workflow_dispatch`），没有测试 CI。`flutter analyze && flutter test` 和真机验证是本地门禁，不能指望 CI 兜底。

## 6. 测试分层

| 层 | 位置 | 覆盖 |
|---|---|---|
| 单元 | `test/client/`、`test/state/` | 地址/token、存储、错误映射、排序、折叠、草稿、用量 |
| Widget | `test/ui/` | 行/卡片/输入框/Markdown/下载/设置页 |
| 协议 | `tool/*_probe.dart` | 登录、watch、prompt、审批/提问、交付；**没有** `test/integration/` |
| 真机 | 手动清单 | TLS、断网、长会话、文件、终端、安装 |

测试约定（细节见 `references/ui.md`）：

- `SharedPreferences.setMockInitialValues({})` + 覆盖 `sharedPreferencesProvider`；不碰真偏好/Keystore。
- 连接注入用 `lib/state/connection.dart` 的 `dshConnectProvider`（旧文档里写的 `dshClientFactoryProvider` 已不适用）。
- 时间断言用固定 `DateTime`，不 `sleep`；每个功能至少一条失败路径。
- 测试数量持续增长，不把总数写进断言或文档。

## 7. mock 模型与探针

需要真实协议行为但不想用真实 provider key 时：

```bash
# 终端 1：本地 OpenAI 兼容 mock
dart run tool/mock_openai_server.dart --port 18080

# 终端 2：把临时 dsh web 的启动行放进环境变量
export DSH_PROBE_URL='dsh web: http://127.0.0.1:PORT/?token=…'
dart run tool/interaction_probe.dart     # 审批/提问/停止
dart run tool/deliverables_probe.dart    # present → 交付卡
dart run tool/probe.dart                 # 连接/会话/模型目录
dart run tool/chat_probe.dart            # watch/prompt/转录
```

mock 按最后一条用户消息选场景（`run`/`ask`/`deliver`/`slow`，其他回短文本）。真实 Host 的版本差异写进 `docs/API_COOKBOOK.md`，不要把 mock 行为当 Host 契约。

## 8. 真机清单（按改动取用）

来自 `docs/TESTING.md` §4：

1. 冷启动 → 真实 HTTPS/HTTP 地址 + token → 会话列表。
2. 杀进程重开 → cookie 免 token 能进。
3. 错误 token / 错误 Host → 文案能指出下一步（重新配对 / `--trusted-host`）。
4. 发消息 → 流式 → 停止 → 重进历史完整。
5. 审批/提问各应答一次；换客户端后旧卡片失效。
6. 断网 10 秒恢复 → 自动重连、转录不重复。
7. 文件列表/预览/上传；终端 `pwd`/`ls`。
8. 切换主机不串会话、不串凭据。
9. 亮/暗/跟随系统；旋转/平板布局。
10. 长会话（>200 条）滚动与流式更新无明显卡顿。
11. 会话里返回桌面、`force-stop` 后重开 → 回到上次会话；换主机不串会话。

涉及连接/聊天/文件/终端的改动，至少跑 1–7 中相关项；跑不了的写“未跑 + 原因”。

## 9. 记录与排障

在 `docs/TESTING.md` §6「执行记录」或提交说明里写：日期、设备/模拟器与 Android 版本、DSH 版本、执行命令、结果、未跑项及原因。截图/日志只留脱敏内容。

构建失败先看 `docs/BUILD.md` §5 的现象表。常见的本地 engine 缓存问题：

```bash
rm -rf ~/.gradle/caches/modules-2/files-2.1/io.flutter
rm -rf ~/.gradle/caches/modules-2/metadata-*/descriptors/io.flutter
```

不要提交 `build/`、`.dart_tool/`、`android/key.properties`、keystore、真实 token/cookie，也不要提交本机 Gradle 镜像或 `/tmp` 下的 Maven 仓。
