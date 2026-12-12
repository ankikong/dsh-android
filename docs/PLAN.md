# dsh-android 实施计划

> 目标：一个独立的中文单语 Flutter Android 应用，只通过「dsh web 域名 + token」直连远程 DSH，
> 复刻 dsh-Go 的核心 UI 与交互；不做本地引擎、SSH、远程中继、手机操控、联网搜索、宠物、i18n、语音。

## 0. 产品边界

### 保留

- 主机配对：填 `https://…` 地址 + `dsh web` 启动 token（也接受完整的 `dsh web: https://…?token=…` 行）。
- 多主机：保存、命名、切换、编辑、删除、重连。
- 会话：列表、本地搜索、新建、重命名、归档；永久删除仅在 Host 支持 dsh-go bridge 时提供。
- 聊天：历史分页、流式正文、思考、工具调用、代码/Markdown、图片、错误、轮次耗时、停止。
- 交互：审批（approval）、提问（user question）、模型/推理强度选择、排队/插话。
- 工作区：工作区切换、文件浏览/预览、会话工作目录、附件上传（到会话，不是工作区写入）。
- 终端：xterm 终端页、PTY 输入输出。
- 设置：外观（亮/暗/跟随系统、配色、字号/动效可后续）、主机管理、关于。
- 连接可靠性：cookie 持久化、断线自动重连、401 重新配对提示。

### 不做

- 本地 DSH 安装/PRoot/Node 运行时、引擎启停/诊断。
- SSH、DSH Remote 中继/WebRTC/TURN、扫码配对。
- 手机操控（无障碍/Shizuku/ADB/截屏/录屏）。
- 联网搜索、论坛、酒馆、伙伴小屋、桌宠、Star 提示、创意工坊、插件市场、模型生图。
- 语音、TTS/ASR、实时通话。
- 多语言：界面、文案、格式化固定中文；不引入 ARB/gen-l10n/语言切换。
- 自更新 APK、桌面小组件。

## 1. 技术决定

| 项 | 决定 | 理由 |
|---|---|---|
| 语言/框架 | Flutter 3.47.7 / Dart 3.13，Riverpod 3，手写 Notifier | 与 dsh-Go 一致；不引入 codegen |
| 客户端 | vendor `dsh_client`（纯 Dart） | 已封装登录、cookie、RPC、mux、`ChatTranscript`、文件/终端 API |
| 平台 | Android 优先（Flutter 工程可保持 iOS 可编译，但本期只验收 Android） | 目标明确，减少原生面 |
| 文案 | 中文常量/内联，无 l10n 基建 | 明确不做 i18n |
| 主题 | 移植 dsh-Go 的雾蓝玻璃设计令牌与关键组件 | UI 参考要求；字体/配色/圆角/玻璃一致 |
| 存储 | 普通偏好 `shared_preferences`；token/cookie 走 `flutter_secure_storage` | 凭据不落明文 |
| 网络 | 非 loopback 必须 HTTPS；token 只用于 `GET /?token=` 交换 | 与 dsh-Go 直连 Web 主机一致 |
| 状态边界 | `ConnectionManager` 唯一持有 `DshClient`；各 feature 只依赖它 | 防重复连接/泄漏 |

## 2. 阶段与验收

### P0 工程底座（完成）

- [x] 独立 git 仓库 / Flutter 工程。
- [x] vendor `dsh_client`、字体、LICENSE/来源说明。
- [x] 依赖、Android 权限与 SDK 构建链打通（`flutter analyze` / `flutter build apk --debug`）。
- [x] 主题令牌移植 + 应用壳（MaterialApp、亮暗主题、中文 locale）。
- [x] 一个 CLI/集成探针：用 `DshClient.connect` 对真实 `dsh web` 完成登录、列会话。

**验收**：`flutter analyze` 0 error；`flutter test` 通过；debug APK 可安装启动；探针能在测试 Host 上列出会话。

> 2026-12-08 实测：Redmi Note 5 / Android 11 / arm64 + `dsh 0.2.3-alpha.4`；cookie 重连 2s，
> 会话/发送/错误卡/文件列表/图片预览/终端 `pwd` 均通过。

### P1 主机配对与连接（基本完成）

- [x] 欢迎/配对页：地址 + token，粘贴清洗，HTTPS 校验，错误可行动（401/403/404/5xx/网络）。
- [x] 主机列表：新增、命名、切换、删除、最近使用。
- [x] 安全存储 token 与 cookie；cookie 优先、token 兜底；过期提示重新配对。
- [x] 连接状态机：connecting / connected / reconnecting / failed；前台/网络恢复时重连。

**验收**：输入真实域名+token 可进会话列表；杀进程重开仍能用 cookie 进入；token 错误有明确提示；断网恢复后自动重连。

### P2 会话与聊天主链路（主链路完成，长尾 WIP）

- [x] 会话列表：标题、时间、运行中、归档过滤、空白会话；Host 事件实时更新。
- [x] 新建会话、重命名、归档/取消归档；永久删除：仅当 `supportsSessionDeletion()` 为真时显示。
- [x] 聊天页：历史窗口 + 向上分页；`ChatTranscript` 折叠；流式增量；Markdown/工具卡/审批/提问/错误（代码高亮/图片侧栏仍 WIP）。
- [x] 输入框：多行、发送、停止、排队/插话、图片/文件附件（草稿持久化仍 TODO）。
- [x] 模型选择：模型目录、选择、推理强度。

**验收**：从配对到发送首条消息、看到流式回复、停止、审批/提问应答、切换会话均可用；断线重连后转录可重建。

### P3 工作区 / 文件 / 终端（文件/终端完成，工作区管理 WIP）

- [x] 工作区列表与切换；新会话绑定工作区或 cwd（仅新建时选择，尚无独立管理页）。
- [x] 文件树浏览、文本/图片预览、上传附件到会话、下载/分享（按 Host 能力）。
- [x] 聊天回复里的工作区文件链接直接开 App 内预览；裸域名先查同名文件、确认后再开浏览器（真机验证）。
- [x] 终端：PTY 创建、xterm 渲染、键盘/粘贴、尺寸变化、断线提示。

**验收**：真机连真实 Host 打开文件、上传附件、跑一条命令并看到输出。

### P4 设置与打磨（进行中）

- [x] 外观：亮/暗/跟随系统、配色预设、玻璃开关、减少动效。
- [x] 主机管理页、关于页（许可页 WIP）。
- [ ] 空态/加载/错误/离线全链路；大屏自适应；返回键行为。
- [x] 玻璃模糊默认关闭；chat chrome/sheet 走 fallbackFill，抽屉统一实色（P0）。
- [x] 流式性能：reasoning 只渲染尾部、固定 composer、已完成行缓存、流式光标独立 RepaintBoundary（P1，已真机 profile 验证；待提交）。
- [ ] **P2-A 长 Markdown 正文分段绘制**（当前最大热点）：正文流式段 raster p50 20.2ms、`LayerTree::Paint` 10.9ms；目标 paint ≤2ms、raster ≤10ms；方向：已完成段 RepaintBoundary / `SliverGptMarkdown` 视口懒绘制。
- [ ] **P2-B shader 冷启动**：单帧约 205ms，伴随 `SkSL` / `driver_compile_shader`；目标 <50ms；方向：预热/减少 unique shader。
- [ ] **P1c Semantics 降频**：thinking 窗口 395 次/4.36s；目标不随 token 线性增长。
- [ ] 完整生命周期 profile + release A/B 回归；UI `BUILD` 0.12ms / `LAYOUT` 0.17ms，已不是瓶颈，暂不做完整 `ChatPage` 拆订阅。

### P5 构建与交付（进行中）

- [x] `flutter test`（连接映射、存储、会话排序、聊天行/审批/输入框）。
- [x] `flutter build apk`（debug + release 已出包；release 使用固定 keystore 签名）。
- [x] `tool/build_apk.sh` + `tool/flutter_engine_repo.py`（本地 engine Maven 仓）。
- [x] 真机验证：配对、cookie、会话、聊天发送、文件、终端。
- [x] README + docs/BUILD.md（如何起 `dsh web --trusted-host`、配对、权限、排障）。
- [x] 最终 release APK 已构建/安装。
- [x] 生产签名（固定 keystore，CI 从 Secrets 还原；见 `docs/RELEASE.md`）。
- [ ] 商店分发（未做）。

## 3. 里程碑

| 里程碑 | 内容 | 状态 |
|---|---|---|
| M0 | 工程/主题/探针 | 完成 |
| M1 | 配对 + 会话列表 + 只读聊天 | 完成 |
| M2 | 可发送、流式、审批/提问、模型 | 基本完成（mock provider 验证流式/工具/审批/提问/停止） |
| M3 | 文件/终端/工作区 | 文件/终端完成；工作区管理 WIP |
| M4 | 设置、打磨、release APK | 基本完成（正式签名/长尾待办） |

## 4. 风险

1. **协议无版本协商**：钉住 dsh_client 与 DSH 版本；错误按 Host 实际回答展示，不靠本地推断。
2. **认证生命周期**：token 可能每次进程启动变化；cookie 绑定 authority（host:port）。地址/端口变化必须重新配对。
3. **Web 端插件 UI 不可原生复刻**：本期只渲染 `ChatTranscript` 与 `dsh_ui` 的常用卡片；任意 React 插件页不在范围。
4. **终端/文件 API 的 Host 能力差异**：能力缺失时给明确空态，不静默失败。
5. **UI 移植成本**：dsh-Go 聊天页依赖大量功能模块；采用「设计令牌 + 重新实现核心行」而不是整页复制，避免带入排除功能。
