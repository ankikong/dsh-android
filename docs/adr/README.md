# 架构决策记录

只记录**难以回退、会影响后续维护**的决定。一篇 ADR 解决一个问题；决定变化时新增 ADR 并在旧文顶部标记“被取代”，不要改写旧结论。

| 编号 | 标题 | 状态 |
|---|---|---|
| [0001](0001-standalone-app-vendored-client.md) | 独立 App + vendor dsh_client | 接受 |
| [0002](0002-layered-state-ownership.md) | 分层目录与单一状态所有权 | 接受 |
| [0003](0003-chinese-only.md) | 中文单语，不做 i18n | 接受 |
| [0004](0004-port-dsh-go-theme.md) | 移植 dsh-Go 设计令牌而非整页复制 | 接受 |
| [0005](0005-credential-storage.md) | token/cookie 的安全存储与连接顺序 | 接受 |
| [0006](0006-remote-only.md) | 只支持远程 dsh web 直连 | 接受 |
| [0007](0007-build-toolchain-pins.md) | AGP 9 兼容钉版与本地 engine Maven 仓 | 接受 |

