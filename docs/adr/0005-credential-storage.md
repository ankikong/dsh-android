# ADR-0005: token/cookie 的安全存储与连接顺序

- 状态：接受
- 日期：2026-12-07
- 关联：F1.3、F1.4

## 背景

`dsh web` 的 launch token 是 bearer 凭据；登录后换取的 cookie 绑定 authority（host:port），
默认 30 天。token 可能每次进程启动变化；cookie 可跨 `dsh web` 重启复用（同一 DSH_HOME）。

## 决定

- token 与 cookie 都只放 `flutter_secure_storage`，键按 host id 隔离。
- 连接顺序：cookie 优先（10s 超时）→ 失败且非网络错误则用 token 重登 → 成功即回写 cookie。
- cookie 的 `authority` 与当前地址不一致、或已过期 → 直接删除并走 token。
- 地址变更或删除主机 → 清空两份凭据。
- 401/403 不静默循环；映射成可行动的重新配对/围栏提示。

## 后果

- 正面：常态免 token；凭据不落明文；换端口/域名会明确要求重配。
- 负面：两个凭据需同时维护；cookie 过期后需要用户重新拿 token。

