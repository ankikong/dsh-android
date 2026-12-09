# AGENTS.md

给后续接手这个仓库的 AI/人：先读 [docs/README.md](docs/README.md)，再按任务读对应文档。复杂改动或不确定从哪下手时，先加载项目 skill [.dsh/skills/dsh-android-dev/SKILL.md](.dsh/skills/dsh-android-dev/SKILL.md)（DSH 按项目根自动发现）。

## 硬规则

1. **范围**：只做远程 `dsh web` 直连（URL + token）。不要加本地引擎、SSH、中继、手机操控、宠物、语音、i18n、联网搜索。
2. **依赖方向**：`ui -> state -> client -> dsh_client`；`client/` 不 import Material/Widget，`state/` 不 import `ui/`。
3. **凭据**：token/cookie 只进 secure storage；日志/错误/文档不得出现真实凭据、完整 query、个人域名。
4. **状态**：一个状态一个 owner；`DshClient` 只由 `ConnectionController` 持有；页面不 new client。
5. **文案**：中文单语；不引入 ARB/l10n 生成链。错误必须给下一步动作。
6. **视觉**：颜色/圆角/间距从 `lib/ui/theme` 取；改界面前读 `docs/UI_REFERENCE.md`。
7. **验证**：提交前 `flutter analyze && flutter test`；涉及连接/聊天/文件/终端要写真机验证记录。
8. **文档同步**：行为、范围、架构、协议调用变化时，同提交更新对应文档 + `CHANGELOG.md`。
9. **不提交**：构建产物、`.dart_tool/`、真实凭据、个人环境路径。
10. **不过度防御**：只处理能说出触发条件的失败；不可恢复就明确失败，不静默吞、不无限重试。
11. **构建钉版**：`dependency_overrides` 三项是 AGP 9 兼容所需，解除前必须读 `docs/BUILD.md` 并跑完整真机构建；不要提交本机 Gradle/阿里云镜像或 `/tmp` 的 Maven 仓。

## 命令

```bash
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
export PATH="$HOME/dev/flutter/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
flutter pub get
flutter analyze
flutter test
tool/build_apk.sh                 # debug；不要直接用 flutter build 拉 400MB engine
tool/build_apk.sh --release       # release（固定 keystore 签名，见 docs/RELEASE.md）
```

## 关键入口

| 要改什么 | 先看 |
|---|---|
| 范围/阶段 | `docs/PLAN.md`、`docs/FEATURES.md` |
| 连接/认证 | `lib/client/connection.dart`、`docs/API_COOKBOOK.md` |
| 主机配对 UI | `lib/ui/hosts/`、`docs/UI_REFERENCE.md` |
| 聊天 | `lib/state/chat.dart`、`lib/ui/chat/` |
| 主题 | `lib/ui/theme/`、`docs/adr/0004-port-dsh-go-theme.md` |
| 构建/依赖钉版 | `docs/BUILD.md`、`docs/adr/0007-build-toolchain-pins.md` |
| 测试 | `docs/TESTING.md` |
