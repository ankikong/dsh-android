# UI 与主题工作流

**用途**：改任何界面/文案前读。视觉规范在 `docs/UI_REFERENCE.md`（移植自 dsh-Go 的说明），本文件给本仓库的令牌入口、聊天渲染链和测试约定。

## 1. 令牌入口

| 需要 | 用 |
|---|---|
| 语义色（文字层级、success/warning/danger、代码井、ANSI、diff） | `DshColors.of(context)`（`lib/ui/theme/semantic_colors.dart`） |
| 页面背景/光晕/用户气泡/四种玻璃层级 | `DshSurfaces.of(context)`（`lib/ui/theme/surfaces.dart`） |
| 字体/字号/行高/等宽 | `AppType`（`typography.dart`）；代码用 `AppType.mono*` |
| 圆角/方圆形 | `AppShape`（`shapes.dart`）：`radiusXs/sm/md/lg/xl`、`card/bubble/dialog` |
| 间距 | `AppSpace`（`shapes.dart`）：`gutter`、`inTurn`、`betweenTurns`、`readingWidth` 等 |
| 动效时长/曲线/按压缩放 | `AppMotion`（`motion.dart`）；取时长用 `AppMotion.of(context, AppMotion.standard)` |
| 玻璃容器 | `GlassSurface`、`SlidingGlass`（`glass.dart`） |
| 主题构建 | `buildLightTheme` / `buildDarkTheme`（`app_theme.dart`），只在组装根/预览里调用 |

规则：

- 页面不写 `Color(0x...)`、`Radius.circular(12)`、`Duration(milliseconds: 240)` 这类魔法值；先在主题里找/加令牌。
- 语义色不单独表意（状态点旁必须有文字）；代码/diff 必须铺在 `DshColors.codeWellBg` 上。
- 正文对比度 ≥4.5，触控目标 ≥44dp；系统「移除动画」时用 `AppMotion.of` 得到 0，循环动画看 `AppMotion.reduced`。
- 关闭玻璃/低端机时走 `DshSurfaces` 的不透明 fallback，不要在页面里另写判断。

## 2. 聊天渲染链

```text
ChatController(sessionId)
  → ChatSnapshot
  → buildChatEntries(items, turns, presented)   lib/ui/chat/chat_entries.dart
  → 行组件                                      lib/ui/chat/message_rows.dart
     ├─ ToolGroupEntry        → tool_group.dart
     ├─ TurnProcessEntry      → turn_process.dart
     ├─ TurnFooterEntry       → turn_footer.dart
     └─ TurnDeliverablesEntry → deliverables_card.dart
  → 页面组装                                    lib/ui/chat/chat_page.dart
     ├─ 输入框 composer.dart
     ├─ 审批/提问 approval_card.dart / question_card.dart
     ├─ 模式 agent_preset_chip.dart / agent_preset_sheet.dart
     ├─ 斜杠 slash_palette.dart
     ├─ Markdown markdown_view.dart / markdown_image.dart / markdown_links.dart
     └─ 会话范围 chat_session_scope.dart（相对路径解析）
```

新增一种聊天块时：

1. 在 `chat_entries.dart` 里加 entry（或扩展现有 entry 的数据）；
2. 在 `message_rows.dart` 或独立行组件里渲染；
3. 让 `chat_page.dart` 只负责组装，不写特殊判断；
4. 补 `test/ui/chat_entries_test.dart`（折叠语义）和对应 widget 测试。

`ChatPage` 不直接读协议、不拼 JSON；数据缺字段时给降级显示，不猜。

## 3. `docs/UI_REFERENCE.md` 怎么用

- 它是 dsh-Go 的视觉/交互参考，里面的 `app/lib/...` 是 **dsh-Go 源码路径**，不是本仓库路径；对应本仓库文件见上节与 `references/architecture.md`。
- 改界面前先看 §1 设计令牌、§2 聊天页结构、§7.1「必须一致」15 条；§7.2「可以简化」是本 app 明确允许的裁剪。
- 规范与主题代码冲突时以 `lib/ui/theme/` 的当前实现为准，并顺手更新 UI_REFERENCE。

## 4. 中文与错误文案

- 中文单语：不引入 ARB/l10n/语言切换；`MaterialApp.locale` 固定 `zh_CN`，`flutter_localizations` 只负责 Material 组件文案（见 ADR-0003）。
- 应用文案就近内联；跨页复用的格式化在 `lib/ui/common/format.dart`（相对时间、字节、`maskSecrets`）。**不存在** `lib/ui/common/strings.dart`，不要为一个不存在的文件新增抽象。
- 错误必须给下一步动作：说清「发生了什么 + 点哪里/填什么」；不要只显示异常 `toString()`。
- 凭据在展示层遮挡（`maskSecrets`），复制/编辑仍用原文的场景要确认不会进日志。

## 5. widget 测试约定

- 包 `ProviderScope` + `MaterialApp(theme: buildLightTheme())`；需要偏好时 `SharedPreferences.setMockInitialValues({})`，覆盖 `sharedPreferencesProvider`。
- 需要凭据时覆盖 `hostStoreProvider`，用内存 `SecretStore`（参考 `test/state/hosts_test.dart`）；需要假连接/假状态时覆盖 `dshConnectProvider` 或直接子类化 controller（参考 `test/ui/sessions_pane_test.dart`）。
- 测试默认 surface 是 800×600；布局依赖宽度时显式设置并复位：

```dart
tester.view.physicalSize = const Size(1200, 2400); // 逻辑 400×800
tester.view.devicePixelRatio = 3;
addTearDown(tester.view.reset);
```

- `docs/TESTING.md` 里的手机 390×844、平板 1024×768 是目标基准，不是现有统一夹具；宽度断点见 `lib/ui/shell/home_shell.dart`（840dp）。
- 不连真网络、不碰真 Keystore；没有 golden 基建，视觉回归靠真机/模拟器记录。

## 6. 常见错误

1. 直接写 `Color(0xFF...)` 或 `BorderRadius.circular(...)`，绕过主题。
2. 整页复制 dsh-Go（及其 `app/lib/...` 路径），把 CUT 掉的功能一起带进来。
3. 引入 ARB/英文文案/语言切换。
4. 在 widget 里读 `ChatTranscript`/拼协议 JSON，而不是消费 `ChatSnapshot`。
5. 状态点只用颜色表意；读屏/色弱不可用。
6. 只验证亮色或只验证手机宽度；暗色、平板、玻璃关闭都要看。
7. 测试里读真 `SharedPreferences`/真 Keystore/真网络。
8. 改完 UI 不更新 `docs/UI_REFERENCE.md` 或 CHANGELOG（用户可感知）。
