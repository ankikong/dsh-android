# dsh-android

只做一件事的 Android 客户端：**填你自己的 `dsh web` 地址和 token，直连远程 DeepSeek Harness**。
UI 与交互参考 [dsh-Go](https://github.com/ccch1mneyyy/dsh-Go)，但去掉了本地引擎、SSH、中继、
手机操控、宠物、语音、i18n、联网搜索和自更新。

> 状态：可运行的开发版。核心聊天闭环、工作区文件、终端已在 Android 11 真机 + 真实 `dsh web`
> 上跑通；发布签名、部分长尾 UI 与完整回归清单仍在进行。见 [docs/PLAN.md](docs/PLAN.md)。

## 界面

| 配对 | 聊天 | 文件 |
|---|---|---|
| ![配对](docs/assets/screenshots/welcome.png) | ![聊天](docs/assets/screenshots/chat.png) | ![文件](docs/assets/screenshots/files.png) |

| 审批 | 提问 | 大屏 |
|---|---|---|
| ![审批](docs/assets/screenshots/approval.png) | ![提问](docs/assets/screenshots/question.png) | ![大屏](docs/assets/screenshots/wide.png) |

## 范围

**保留**：地址 + token（可空）+ 自定义 HTTP Headers 配对、多主机、cookie 免 token、会话列表/按目录筛选/新建/重命名/归档、聊天流式转录
（Markdown/实时思考/扁平工具行/完成轮折叠/错误）、发送/停止/排队/插话、附件、审批/提问、权限切换、上下文用量、Goal/Todo/子代理、通知/状态栏保活、斜杠命令、模型选择、工作区文件浏览/预览、
终端、外观设置。

**不做**：本地 DSH 安装/PRoot/Node、SSH、DSH Remote/WebRTC/TURN、扫码配对、手机操控、联网搜索、
论坛、酒馆、伙伴小屋/桌宠、语音、i18n/语言切换、自更新、桌面小组件。

## 使用

1. 在主机上启动 `dsh web`，并让它接受你的手机访问地址：

   ```bash
   dsh --profile web --host 0.0.0.0 --port 3080 --trusted-host dsh.example.com --no-open
   ```

   强烈建议放在 HTTPS 反向代理后（Caddy/Nginx），手机端只填 `https://dsh.example.com`。
   非 loopback 地址在 app 内会被强制要求 HTTPS。

2. 启动 app，粘贴 dsh web 打印的整行：

   ```text
   dsh web: https://dsh.example.com/?token=...
   ```

   也可以分开填写地址和 token。token 只在当前 `dsh web` 进程有效；cookie 会存进 Android
   Keystore，主机重启后通常仍可直接进入。换域名/端口需要重新配对。

3. 权限：网络、通知、前台服务（保活，可选开关）。没有存储、无障碍、悬浮窗等权限。

## 构建

```bash
# 依赖：Flutter 3.47.7+、JDK 21、Android SDK platform 35/36 + build-tools 35/36
export ANDROID_HOME="$HOME/Android/Sdk"
tool/build_apk.sh                        # Debug APK（全部 ABI）
tool/build_apk.sh --release              # Release APK（全部 ABI，固定 keystore 签名）
tool/build_apk.sh --release --arm64      # Release APK（仅 arm64-v8a，约 28 MB）
tool/build_apk.sh --release --both       # 同时产出通用包和 arm64 包
```

发布：GitHub Actions → **Release APK** → **Run workflow**（分支选 `main`）；版本号取自 `pubspec.yaml`，
工作流自动推导并创建 tag、构建两个 APK 并上传 Release（见 [docs/RELEASE.md](docs/RELEASE.md)）。

产物：`build/app/outputs/flutter-apk/` 下的 `app-debug.apk`（或 `app-release.apk` 通用包）、
`app-release-universal.apk`、`app-release-arm64.apk`。

`tool/build_apk.sh` 会用已安装 Flutter SDK 缓存里的 Android engine jar 生成本地 Maven 仓，
避免首次构建从 `storage.flutter-io.cn` 拉数百 MB。细节、镜像与排障见 [docs/BUILD.md](docs/BUILD.md)。

## 验证

```bash
flutter analyze
flutter test
dart run tool/probe.dart "dsh web: http://127.0.0.1:PORT/?token=..."   # 连接/会话/模型
dart run tool/chat_probe.dart "dsh web: ..."                           # watch/prompt/转录
# 无真实 key 的流式/工具/提问/停止回归：
dart run tool/mock_openai_server.dart --port 18080 &
dart run tool/interaction_probe.dart "dsh web: ..."
```

真实设备验证记录见 [docs/TESTING.md](docs/TESTING.md)。当前真机：Redmi Note 5（Android 11，
arm64）+ `dsh 0.2.3-alpha.4`，已验证配对、cookie 免 token、会话、发送/错误卡、文件列表/图片预览、终端 `pwd`，
以及 mock provider 下的流式文本、工具行、审批卡点按、提问卡作答。

## 文档

从 [docs/README.md](docs/README.md) 开始。最重要的三份：

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)：分层、状态所有权、连接/聊天数据流。
- [docs/FEATURES.md](docs/FEATURES.md)：功能 ID、验收、当前状态。
- [docs/MAINTENANCE.md](docs/MAINTENANCE.md)：升级、扩展、安全边界。

## 已知限制

- 协议无版本协商；Host 升级可能改变字段。当前对 `0.2.3-alpha.4` 的 `models/catalog` 差异做了兼容，
  升级后用 `tool/probe.dart` 复测。
- 任意 React 插件页面与 `dsh-ui` 声明式卡片尚未原生复刻；聊天中的工具/审批/提问是固定的原生渲染。
- 永久删除会话只在 Host 安装了 dsh-go bridge 时出现；stock Host 只提供归档。
- 直连 HTTP 支持附件上传（receipt），不支持“上传到工作区”的隧道专用 API。
- 长会话性能优化、部分 dsh-Go 长尾 UI（代码高亮、轮次尾注等）仍需继续。

## 许可

整体 AGPL-3.0（见 [LICENSE](LICENSE)）。`third_party/dsh_client` 来自 dsh-Go；`lib/ui/theme/`
部分文件保留 dsh-Go 的 MIT SPDX 头。来源与许可见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)
与 [third_party/dsh_client/README.md](third_party/dsh_client/README.md)。

本项目与 DeepSeek、dsh-Go 上游没有隶属关系；`dsh web` 地址、token 与数据都在你自己的主机上。
