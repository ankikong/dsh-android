# Third-party notices

本仓库整体以 **AGPL-3.0** 发布（见 [LICENSE](LICENSE)）。以下组件来自第三方；分发时请保留对应许可与
版权声明。完整依赖许可还可在 App 内“关于 → 许可”或构建产物中的 Flutter NOTICES 查看。

## dsh-Go / dsh_client

- 来源：https://github.com/ccch1mneyyy/dsh-Go
- 使用部分：
  - `third_party/dsh_client`（纯 Dart DSH 客户端，vendor 自 `packages/dsh_client`）
  - `lib/ui/theme/` 中保留 SPDX 头的主题文件（MIT, Copyright 2026 CikeSeven）
  - 设计令牌与交互参考（文档）
- 许可：AGPL-3.0（仓库根）；带 SPDX 头的主题文件为 MIT。

## 字体

- JetBrains Mono（`assets/fonts/JetBrainsMono-*.ttf`）：SIL Open Font License 1.1，见
  `assets/fonts/OFL.txt`。
- DshIcons（`assets/fonts/DshIcons.ttf`）：由 dsh-Go 的 Phosphor 图标子集生成，Phosphor Icons 为 MIT；
  dsh-Go 仓库以 AGPL-3.0 分发该字体文件。

## Flutter / Dart 包

主要直接依赖（均为公开 pub.dev 包，许可以各自包内 LICENSE 为准）：

| 包 | 版本 | 许可 |
|---|---|---|
| flutter_riverpod | 3.5.0 | MIT |
| shared_preferences | 2.5.6（Android 实现钉在 2.4.28） | BSD-3-Clause |
| flutter_secure_storage | 11.2.0 | BSD-3-Clause |
| gpt_markdown | 1.4.1 | MIT |
| re_highlight | 0.0.3 | MIT |
| file_picker | 13.6.0 | MIT |
| path_provider | 2.1.6（Android 实现钉在 2.2.17） | BSD-3-Clause |
| url_launcher | 6.3.3（Android 实现 6.3.33） | BSD-3-Clause |
| xterm | 4.0.0 | MIT |
| intl / flutter_localizations | Flutter SDK | BSD-3-Clause |
| cupertino_icons | 1.0.9 | MIT |

传递依赖（sqlite3、crypto、characters、material_ui、val_latex_flutter 等）的许可见
`pubspec.lock` 对应包与 Flutter 生成的 NOTICES。

## 图标与设计

- Phosphor Icons：MIT，https://phosphoricons.com/
- 主题视觉参考 dsh-Go（AGPL-3.0）与其 MIT 主题文件。

## 商标

DeepSeek、DeepSeek Harness 归其权利人所有。本项目是非官方客户端，与 DeepSeek / dsh-Go 上游没有
隶属关系。


## DeepSeek Harness PWA 图标

- 来源：`@deepseek-ai/dsh-web-frontend` 的 `icon-512.png`
- 用途：Android 启动图标（`android/app/src/main/res/mipmap-*`）
- 许可：MIT，完整文本见 `assets/licenses/DEEPSEEK_WEB_FRONTEND_LICENSE`。
