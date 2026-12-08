# 贡献指南

这是一个**远程-only** 的 DSH Android 客户端。提交前先确认改动在范围内（见 `docs/PLAN.md` §0）。

## 开发

```bash
export PATH="$HOME/dev/flutter/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
flutter pub get
flutter analyze
flutter test
tool/build_apk.sh            # 首次/依赖变更后必须能出包
```

## 改动流程

1. 在 `docs/FEATURES.md` 找到/新增功能 ID 与验收。
2. 纯逻辑先写测试；连接/协议改动附 fake Host 或录制帧。
3. 保持 `ui -> state -> client` 依赖方向与单一状态 owner。
4. 界面改动对照 `docs/UI_REFERENCE.md`，只使用主题令牌。
5. 更新 `docs/CHANGELOG.md`；架构性决定新增 ADR。
6. 提交信息：`<域>: <做了什么>`；不提交构建产物与凭据。
7. 不要提交本机 Gradle 镜像、`/tmp` 下的本地 Maven 仓；构建说明见 `docs/BUILD.md`。

## 安全

- 不接收/不记录真实 token、cookie、个人域名；示例一律用 `dsh.example.com`。
- 非 loopback 必须 HTTPS；不要为调试方便提交放宽校验的代码。
- 删除主机/改地址必须清空 secure storage 中的旧凭据。

## 许可

仓库整体 AGPL-3.0（vendor 的 `dsh_client` 与移植的 dsh-Go 主题文件）。
从 dsh-Go 复制的文件保留 SPDX 头，并在 `THIRD_PARTY_NOTICES.md` 记录来源。
