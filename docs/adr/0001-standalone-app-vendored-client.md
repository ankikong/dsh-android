# ADR-0001: 独立 App + vendor dsh_client

- 状态：接受
- 日期：2026-12-07
- 关联：F0.1

## 背景

目标是一个只做远程直连的 Android 客户端，需要长期迭代。dsh-Go 的 `app/` 有 1200+ Dart 文件、
大量与远程无关的运行时/原生/宠物/语音模块；直接 fork 会把这些边界和构建复杂度一起带进来。
`packages/dsh_client` 是纯 Dart、可单测、已覆盖登录/RPC/mux/转录的稳定底座。

## 选项

| 选项 | 优点 | 代价 |
|---|---|---|
| fork dsh-Go app 并裁剪 | UI 完全一致 | 依赖网深、删除面大、构建重、边界不清 |
| 独立 App + path 依赖 dsh-Go | 复用客户端 | 跨仓库路径依赖，不可独立构建 |
| **独立 App + vendor dsh_client** | 独立构建、边界清晰、可审计 | 需手动同步上游 |

## 决定

在 `/data/src/dsh-android` 建独立 Flutter 工程；把 `dsh_client` 的 `lib/` vendor 到
`third_party/dsh_client`，用 path 依赖。UI 只**按需移植**设计令牌与组件，不复制整页业务代码。

## 后果

- 正面：构建快、依赖少、每个模块可独立测试；不会误带本地引擎/SSH/宠物。
- 负面：dsh_client 升级要手动同步；聊天 UI 需要重写而非直接复用。
- 重新评估：如果 dsh_client 周级频繁变动，考虑 submodule 或发布私有 package。

## 落地

- 代码：`third_party/dsh_client/`、`pubspec.yaml`
- 文档：`MAINTENANCE.md` §4
- 测试：`flutter analyze` + `flutter test`

