# dsh_client (vendored)

Vendored from `dsh-Go/packages/dsh_client`（commit `da5877f1`，2026-12-06）。
只保留 `lib/`：DSH `dsh web` 的纯 Dart 客户端（登录、HTTP RPC、`remote.mux`、会话/聊天/文件/终端/工作区 API）。

- 上游：https://github.com/ccch1mneyyy/dsh-Go
- 许可：AGPL-3.0（见仓库根 LICENSE）
- 本地修改：仅从 `pubspec.yaml` 移除了未随附的 `bin/probe.dart` executable 与 dev 依赖。

升级方式：从 dsh-Go 重新复制 `packages/dsh_client/lib`，跑 `dart analyze` 与集成测试。
