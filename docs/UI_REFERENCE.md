# UI_REFERENCE — dsh-Go 客户端视觉与交互参考

> 用途：`dsh-android` 只保留「远程 dsh web 直连」时，按本文复刻 dsh-Go 的观感与关键交互。
> 依据：只读研究 dsh-Go 克隆目录（Flutter 客户端）源码，不含 Web 官方实现；本文为静态阅读结论，未在设备上逐像素核对，行号随参考仓库版本变化。
> 读法：`app/lib/...:行号` 一律相对参考仓库根（下文记作 `<dsh-Go>`）；以 `lib/` 开头的是本仓库路径。
> 令牌状态：`lib/ui/theme/` 下的 palette / accent / typography / shapes / surfaces / semantic_colors / motion 已按同值移植（`typography.dart`、`surfaces.dart`、`semantic_colors.dart` 与参考逐字节一致），本文数字用于重新实现聊天行、抽屉、表单时对照。
> 文案：文中引用 `app/lib/l10n/parts/*.arb` 只为核对措辞；本 app 直接用中文常量，不引入 ARB / gen-l10n（ADR-0003）。

---

## 0. 一句话风格

雾蓝玻璃：**低饱和页面渐变 + 浮动的真模糊玻璃件 + 发丝细线 + 连续圆角**；没有 AppBar 色带，没有阴影堆叠，层次靠材质（`app/lib/ui/theme/app_theme.dart:112-119`）。配色比例是 70% 中性面、25% 文字与细线、≤5% 强调色（`app/lib/ui/theme/palette.dart:24-27`）。

保留范围（本 app）：主机配对、会话抽屉、聊天页、输入框、文件/终端/工作区、设置。
参考中与保留范围无关的宠物、语音、生图、插件原生卡、分享/朗读键不搬；子代理只保留「打开子代理会话」的行内箭头（`app/lib/ui/chat/widgets/tool_row.dart:136-141,288`），不做会话树与多代理面板。

---

## 1. 设计令牌

> 标为 `DshPalette.* / AppAccent.* / AppShape.* / AppSpace.* / DshSurfaces.* / DshColors.* / AppType.* / AppMotion.*` 的值是代码常量，实现时必须复用；只给行号的是组件内的就地字面量，照抄即可（例如顶栏 56、抽屉 320、行距 24）。

### 1.1 默认「雾蓝」关键色

浅色页面不是纯白，是一条极淡竖向渐变；深色不是纯黑，是明度 0.23–0.25 的深海石板（`app/lib/ui/theme/palette.dart:16-23`）。

| 角色 | 浅色 | 深色 | 出处 |
|---|---|---|---|
| 页面渐变顶 | `#EBF1FE` | `#1D222C` | `palette.dart:37,74` |
| 页面渐变底 | `#F6F7FC` | `#1B1C23` | `palette.dart:40,75` |
| 页面兜底 `surface` | `#F0F4FD` | `#1C1F28` | `palette.dart:43,76` |
| 面阶梯（低→高） | `#FBFCFF` `#F6F9FE` `#EEF1F9` `#E7EBF4` `#DFE4EE` | `#14171E` `#232730` `#272C36` `#2D323C` `#343944` | `palette.dart:46-50,77-81` |
| 主文字 | `#1E232E` | `#E6E9F0` | `palette.dart:53,84` |
| 次级文字 | `#4F5562` | `#B6BBC5` | `palette.dart:56,85` |
| 三级文字（时间/占位符） | `#646974` | `#9A9EA9` | `palette.dart:59,86` |
| 禁用/装饰 | `#A1A5AC` | `#656971` | `palette.dart:62,87` |
| 交互描边 | `#7E838D` | `#737781` | `palette.dart:65,88` |
| 分割线/发丝线 | `#DCE0E8` | `#343841` | `palette.dart:68,89` |
| 阴影基色 | `#0B152D` | `#03060D` | `palette.dart:71,90` |
| 遮罩 | `#0B111F` α0.32 | `#000` α0.48 | `surfaces.dart:170,223` |
| 用户气泡 | `#D9E4FD` | `#293144` | `surfaces.dart:168,221`（值来自 `accent.dart:133,139`） |

深色文字对比刻意保持在 ≥10.5、浅色主文字对浅面 ≥13（`palette.dart:52-62,83-87`）。实现时不要改成纯白/纯黑大面。

### 1.2 accent 角色

浅色主色用白字，深色主色用同色相的深墨字（`app/lib/ui/theme/accent.dart:33`）。默认雾蓝：`seed #4B67B4`、`pressed #3D569D`、`container #DEE8FF`、`onContainer #213262`、`bubble #D9E4FD`、`glow #ABC3FC`、`seedDark #97B1F0`、`pressedDark #859EDC`、`onSeedDark #121C34`、`containerDark #2E3C5F`、`bubbleDark #293144`（`accent.dart:126-145`）。

推导尺子（OKLCH，明度不随配色变）：seed 0.53 / bubble 0.918 / glow 0.819；seedDark 0.764 / containerDark 0.361；彩度上限 0.13（`accent.dart:19-37,337-343`）。锚点对比度约束：强调色对底面 ≥3、其上文字 ≥4.5（`accent.dart:409-437`）。

accent 的使用位置：强调色（seed）只出现在主按钮/发送键、选中态、链接、进度；用户气泡与背景光晕用 accent 的 `bubble` / `glow` 派生色，不直接铺 seed（`palette.dart:26-27`，`surfaces.dart:168-170`）。`tertiary` 暮紫 `#6B578F` 是「计划/子代理」语义色，不随配色转，本 app 可不移植。

### 1.3 字体

- 无衬线族 = 系统默认（Android：Roboto + 系统中文），不打包中文字体；等宽打包 JetBrains Mono（`app/lib/ui/theme/typography.dart:37-50`）。
- 只使用 400 / 600 两档字重，展示大字用 300（`typography.dart:19-24`）。
- 等宽统一出口：`mono()` 13/1.55、`monoSmall()` 12/1.5、`monoLabel()` 12/1.35，关闭连字（`typography.dart:47,107-125`）。
- 聊天正文 `chatBody()` = bodyLarge 16 / 行高 1.65，气泡与助手正文同源，流式与完成不跳字号（`typography.dart:127-134,198`）。
- 输入框字号 15 / 行高 1.45（`app/lib/ui/chat/composer.dart:32,194`）。
- 其余角色：display 28/1.25 w300（`typography.dart:191`）、页面大标题 headlineLarge 26/1.3 w600（`:192`，二级页在用 `page_frame.dart:195`）、弹层标题 headlineSmall 20/1.35（`:194`）、tool/分组标题 titleSmall 14/1.45（`:197`）、labelLarge 14/1.4 w600（`:201-207`）、labelSmall 11/1.35（`:215-221`）、eyebrow 12 w600 字距 0.8（`:157-165`）。
- 数字用 `tabular` 等宽数字防抖（`typography.dart:168`）。

### 1.4 圆角与间距

五档连续曲率（squircle），相邻约 1.4 倍（`app/lib/ui/theme/shapes.dart:9-29`）：

| 档 | 值 | 用途 |
|---|---|---|
| xs | 6 | 行内代码、角标、进度条端头 |
| sm | 10 | Chip、工具图标块、菜单项、命令井 |
| md | 14 | 卡片、代码井、输入框、菜单、主按钮 |
| lg | 20 | 用户气泡、审批/提问卡、设置分组卡 |
| xl | 28 | 输入条、底部弹层、抽屉右侧、对话框 |

间距 `AppSpace`（`shapes.dart:59-90`）：2/4/8/12/16/20/24/32；页面 gutter 16、同轮 8、换轮 24；阅读列宽 **720**；浮层（输入条/待办条/面板）离阅读列两边 **12**，最大宽 696。这些是代码常量，直接引用，不要在页面里写新数字。

方角只出现在 Markdown 表格（`Radius.zero`，原因见 `app/lib/ui/chat/render/markdown_body.dart:241-249`）和分隔线；卡片、气泡、输入条一律圆角或胶囊。

### 1.5 玻璃与模糊

四个层级；默认关闭玻璃模糊，开启后只有前两个真模糊（`app/lib/ui/theme/surfaces.dart:8-20`）：

| 层级 | 用在哪 | 浅色填充 | 深色填充 | 模糊 σ / 饱和 |
|---|---|---|---|---|
| chrome | 顶栏圆钮/标题胶囊、输入条、底栏 | 白 α0.70 | `#292E39` α0.72 | 18 / 1.3（深 1.2） |
| sheet | 底部弹层、菜单 | `#F6F9FE` α0.82 | `#232832` α0.86 | 24 / 1.4（深 1.2） |
| card | 审批卡、提问卡、设置卡 | 白 α0.62 | 白 α0.05 | 0 |
| pill | 搜索条、主机胶囊、模式键、状态 chip | 白 α0.55 | 白 α0.06 | 0 |

发丝线：浅色冷墨 α0.06–0.08，深色白 α0.07–0.09；顶边高光从 `rim` 向下 45% 渐隐；阴影只画在形状外部（`surfaces.dart:43-57`）。关闭模糊时用 `fallbackFill`（近似不透明），不创建 `BackdropFilter`（`surfaces.dart:38-41,144-146`）。

会话抽屉/常驻侧栏**不创建模糊层**：直接用 `sheet.fallbackFill` 实色；窄屏抽屉 1.0，大屏常驻侧栏 0.72 融入页面。这样只有内置 hook 的 chrome/sheet 会真模糊，抽屉不会再多一套 `BackdropFilter`。

默认 `glassBlur=false`，用户可在设置里重新开启；显式开过的人保持开启。低端机/省电场景建议保持默认。

页面背景本体：`DshSurfaces.backdropTop/Bottom` 竖向渐变 + 两团光晕（`glowPrimary` 主色 α0.42/0.28，`glowSecondary` 邻近色 α0.38/0.24，`surfaces.dart:163-170,216-224`）。实现建议直接线性渐变即可，光晕作为可选。

### 1.6 动效

原则：反馈 ≤160ms、结构 240–340ms、环境 2.4s（`app/lib/ui/theme/motion.dart:10-17`）。

| 名称 | 值 | 用途 |
|---|---|---|
| press | 90ms | 按压缩放、列表内延迟显现 |
| quick | 160ms | 淡入、图标切换、复制对勾 |
| standard | 240ms | 小块展开、行进出 |
| collapse | 280ms | 思考/工具/整轮折叠 |
| emphasized | 340ms | 抽屉、胶囊变形 |
| sheetIn / sheetOut | 380 / 260ms | 底部弹层 |
| glassIn | 120ms | 弹层停稳后模糊透出 |
| slow | 480ms | 页面级过场 |
| breath | 2400ms | 状态点呼吸 |

曲线：`std = Easing.standard`、进场 emphasizedDecelerate、退场 emphasizedAccelerate、折叠 `easeInOutCubic`、滑行 `Cubic(0.32,0.72,0,1)`（`motion.dart:47-60`）。按压到 0.97，松手回 1 不越过（`:162`）。列表首现错开 30ms、上移 8（`:155-159`）。经 `AppMotion.of` 取的时长在系统「移除动画」时归零（`:183-186`）。

### 1.7 语义色（固定，不随 accent）

浅/深两套：success `#337250` / `#8BCCA6`，warning `#936123` / `#E6BD7C`，danger `#A54743` / `#E69089`，info `#2971A7` / `#8CBDE8`（`app/lib/ui/theme/semantic_colors.dart:182-200,273-291`）。所有低饱和——鲜绿鲜红会立刻把界面变成运维面板（`:185`）。

代码井（唯一能承载 mono/ANSI 的底色）：浅 `#EDF0F6`，深 `#14171E`；标题条 `#E7EBF3` / `#1A1E26`；描边 `#DBDEE5` / `#2F333A`；行号 `#7D8088` / `#71747D`（`semantic_colors.dart:206-210,297-301`）。diff 增/删底 `#DCF4E3`/`#FFE4E2`，深色 `#1C3424`/`#422423`（`:201-204,291-294`）。

工具类别 8 色（容器 / 前景）按 `ToolTone` 顺序：terminal、read、edit、search、web、agent、plan、neutral（`semantic_colors.dart:11-35,167,250-270`）。本 app 至少保留 terminal/read/edit/search/web/plan/neutral 七类。

---

## 2. 聊天页结构

### 2.1 整页分层

自下而上是：页面渐变 → 消息列表（`CustomScrollView`，两段 sliver 支持向上分页）→ 输入条上沿以下的实底遮罩 → 顶栏浮件 → 输入条。输入条先布局，列表底边、遮罩、斜杠面板在同一次布局里跟随，避免「胶囊升起时列表晚一帧」（`app/lib/ui/chat/chat_screen.dart:2794-2838`）。列表视口可以伸到输入条上沿以下 6px，那里已经是实心（`chat_screen.dart:2804-2805,2826`）。

顶栏没有 AppBar：页面里是 `Stack` + 浮动件；滚动内容进入栏下时，才出现一层页面色渐隐（`app/lib/ui/chat/chat_header.dart:39-50,158-171`）。二级页面同理，只有左上 44 玻璃返回键 + 内容里的大标题（`app/lib/ui/shell/page_frame.dart:35-49`）。

### 2.2 header

```text
(≡) ( 修复登录重复提交 )   ( ✦ V4 Pro · 高 ⌄ ) (+)
    ( ● 生成中          )
```

- 栏高 56；实际高 `max(56, 胶囊高 + 12)`，整体占位再 + 状态栏 + 8（`chat_header.dart:97,101-108`）。
- 左右外边距 12；左圆键、标题胶囊、模型胶囊、右圆键之间 8（`chat_header.dart:174,506-508`，`app/lib/ui/agents/header_agents.dart:83`）。
- 圆键 44×44、图标 22、圆形 chrome 玻璃；投影只落在玻璃形状外侧且极淡（chrome：24/8 α0.08 + 3/1 α0.05）（`chat_header.dart:188-202`，`surfaces.dart:180-183`，`glass.dart:268+`）。
- 标题胶囊：chrome 玻璃 + 胶囊形；最小高 44；左右 padding 16；标题 `titleSmall` 15/1.3；状态行 `labelSmall` 11/1.25，前面状态点 6、间距 5（`chat_header.dart:145-148,207-218,230-281,361-363`）。
- 标题下一行是「状态 + 详情」：状态点 + 文案，后面以 ` · ` 拼主机名、运行中任务数、目录（拼装处 `chat_screen.dart:1955-1966,2152-2154`）。状态色只用文字（warn 用 warning，其余三级色），点从不单独表意（`chat_header.dart:242-274`）。
- 模型胶囊：手机竖屏的会话里顶栏不放，改由输入条第二行（footer）承担；窗口够宽或太矮时不出现（`chat_screen.dart:2169-2180,2496-2501`，`_composerOpens` `:587-592`）。
- 新建对话键只在有会话且不是子会话、不是从别页压入时出现（`chat_screen.dart:2157-2162`）。

### 2.3 列表与间距

- 列表顶部留白 = 顶栏总高，再加 8（`app/lib/ui/chat/chat_list.dart:1182-1183`）。
- 底部留白 = 输入条重叠 6 + 8（有宠物时另加，本 app 为 0）（`chat_list.dart:1141`，`chat_screen.dart:2111-2112`）。
- 每行左右 16；行内不再加水平缩进（`chat_list.dart:1268-1271`）。
- 行间距规则（`chat_list.dart:1320-1331`）：
  - 用户消息前：换轮 **24**；连续用户消息 **8**；
  - 相邻过程行（工具、工具组、纯思考、非错误提示）：**0**；
  - 审批/提问/改动卡/产物卡前：**12**；
  - 轮次脚注前：**4**；
  - 其他（正文接过程）：**8**。
- 最大阅读宽 720，短行也撑满列宽（`chat_list.dart:1279-1282`）。
- 参考实现**没有日期分隔行**；聊天气泡之间只有可选的「轮次分隔」（主题包默认 `none`，见 `app/lib/themes/theme_pack.dart:1181`，绘制在 `chat_list.dart:2208-2270`）。日期分组只出现在会话抽屉（见 §4）。本 app 不需要在聊天页新增日期分隔。
- 回到底部：距底 >160 才显示，显示后到 24 才隐藏；离开期间有新内容时角标出现（`chat_list.dart:656-661`）。

### 2.4 用户气泡

- **右对齐软气泡**，无边框，底色是比页面深一档的主色调（`app/lib/ui/chat/widgets/user_bubble.dart:20-23,140-141`）。
- 最大宽 = 阅读列 **82%**；内边距水平 16 / 垂直 8；圆角 20；文字 16/1.65，颜色 `onUserBubble`（浅色墨、深色雾白）（`user_bubble.dart:112,176-179,193-195`）。
- 气泡里只用主文字/次级文字；三级文字与主色在该底上不过 AA（`user_bubble.dart:22-23`）。
- 附件（图片/文件）在气泡上方、右对齐，和气泡间隔 8；未回显时整体 α0.72（`user_bubble.dart:48-49,204-218`）。
- 未回显（乐观消息）在气泡下方一行：12 图标 + 4 + labelSmall 三级字，右端缩进 8；操作文字按钮最小高 32、左右 8（`user_bubble.dart:282-329`）。标签如「排队中」「插话中」「发送中」（`chat_screen.dart:1341-1351`）。
- 气泡以引用块开头时，引文画在顶部，和正文间隔 6（`user_bubble.dart:118-135`）。

### 2.5 助手行

无框、无头像、无署名，全宽正文，左缘与过程行的文字列对齐（`app/lib/ui/chat/widgets/assistant_message.dart:37-45`）。

- 思考行（若有）在上，正文与思考之间 8（`assistant_message.dart:213-216`）。
- 正文 16/1.65；Markdown 的标题、行内代码、代码块、表格、提示块、公式、图片都走同一主题（`app/lib/ui/chat/render/markdown_body.dart:66-75,149-258`）。
- 一轮最后一条正文下方才出现操作行：36×36 圆钮、20 图标，第一个图标贴正文左缘（靠 8 的 bleed 补偿）；尾部可挂轮次脚注（`app/lib/ui/chat/widgets/message_actions.dart:33-37,109-118`，`assistant_message.dart:233-255`）。
- 内容顶部留白：操作行按 240ms 展开，与输入条上方胶囊同节奏（`assistant_message.dart:231-237`）。
- 中断：正文末尾一行 danger 小字，16 图标 + 4 + bodySmall，上间距 8，正文不变色（`assistant_message.dart:477-500`）。

### 2.6 思考块

思考、工具、整轮折叠共用同一种「过程行」解剖（`app/lib/ui/chat/widgets/stream_row.dart:11-18`）：

```text
|▣ 标签 · 细节                       ◌|   ← 图形贴正文左缘，行尾贴右侧
|│ 展开内容从 32 起                     |   ← 左细线在图形中线 x=12
```

- 几何常量：图形列 24、图形与文字 8、展开缩进 32、最小行高 32、上下各 4、点按高亮向两侧溢出 8（`stream_row.dart:19-44,47-69`）。
- 本 app 的实现：思考、工具、工具组、整轮折叠共用 `ProcessRowHeader`（`lib/ui/chat/process_row.dart`），坐标全从
  `AppProcessRow`（`lib/ui/theme/shapes.dart`）取——图形列 24 + 图标 18、文字列 32（行内再向两侧留 4 的点按溢出，
  标签实际从 36 起）、展开内容的细线在图形列中线 16、展开内容与文字列对齐、行尾箭头 12。标签统一 `labelMedium` 12；
  工具行细节保持 mono `labelSmall`，有细节时标签后带 3px 圆点。四类行只差图标、颜色、状态字和展开内容。
- 思考头：24 squircle 图标底（圆角 7.7），品牌蓝 α0.10（深 0.18）；标签 bodyMedium 14/1.3 次级色；「思考中」前面可带呼吸光球；收起时右侧单行预览（三级色 13/1.3）并带 40px 渐隐遮罩；尾部 16 展开箭头（`app/lib/ui/chat/widgets/thinking_pill.dart:131-186`）。
- 展开正文：左细线 + 从 32 起的次级排版；上下各 4（`thinking_pill.dart:199-239`，`stream_row.dart:103-142`）。
- 流式进行中只渲染 reasoning 尾部（约 600 字符），窗口贴底、不提供内部滚动或自动 jump；展开或结束后才显示全文并允许手动滚动。
- 流式中标签有一道亮度扫过：开始 600ms 后第一次，每次 1s，每 4s 一次；系统关动画时静止（`thinking_pill.dart:243-261`）。这一层可以简化，但保留「思考中」与展开全文的层级差。

### 2.7 工具行与工具组

单次调用：**32dp 单行**，点开在下方长出代码井详情（`app/lib/ui/chat/widgets/tool_row.dart:34-41`）。

- 行内：24 工具图标块（按类别取色）→ 8 → 动词（14 次级色）→ 3px 圆点（两侧各 6）→ 摘要单行省略（13 三级色；命令/路径类用 mono 12.5）→ 8 → 行尾状态 → 可选 4 + 16 箭头（`tool_row.dart:236-293`，`stream_row.dart:145-157`）。
- 行尾状态：运行中 18 光球；待审批 warning 小字；失败 16 danger 图标；已拒绝 warning 小字；已取消三级小字；成功时不显示，除非有 diff 统计 `+N −M`（`tool_row.dart:396-431`）。
- 展开详情：上 4 下 8；代码井填充 `codeWellBg`、圆角 14、0.5 描边；井内限高 280 滚动；分段标题 11 eyebrow 三级色，段与段之间 0.5 细线；内容左右 12、上 8（`tool_row.dart:433-475,634-650`）。
- 连续 ≥3 次调用收成一行摘要；运行中/待审批的行始终露在摘要外，展开后挂到左细线下（`app/lib/ui/chat/chat_rows.dart:72-79,177`，`tool_row.dart:654-815`）。

### 2.8 审批卡与提问卡

两者共用一种卡壳：**20 圆角玻璃卡（card 层，不模糊）+ 发丝线**（中性 0.5；审批/提问换成 1px 语气色 α0.45）；语气只改标题图标与外圈线——审批 warning、提问 info、普通中性；标题行内边距 16、图标 20 + 8 + titleSmall，标题下 8（`app/lib/ui/chat/widgets/chat_card.dart:22-31,54,57-110`）。

审批卡（`app/lib/ui/chat/widgets/approval_card.dart:25-41`）：

```text
┌──────────────────────────────────┐
│ ⛉ 允许运行这条命令？             │
│   运行登录相关测试               │  说明 bodyMedium 次级
│ ┌──────────────────────────────┐ │
│ │ $ flutter test test/auth     │ │  命令井，圆角 10，限高 148
│ └──────────────────────────────┘ │
│   沙箱外运行：需要联网            │  理由 bodySmall 三级，最多 3 行
│ [    拒绝    ]  [   允许本次   ] │  两键各 44 高、间隔 12
│           本对话都允许            │  40 高文字键（更宽的授权降级）
└──────────────────────────────────┘
```

- 标题按工具名分派（bash/pwsh、write、edit、web_fetch、web_search、其他）（`approval_card.dart:91-101`）。
- 主按钮/次按钮都 44 高；主色只给「允许本次」；按钮忙时文字换成 16 圈（`approval_card.dart:116,147-192,247-274`）。
- 「本对话都允许」先弹风险确认，确认后才提交（`approval_card.dart:78-89`）。

提问卡（`app/lib/ui/chat/widgets/question_card.dart:139-227`）：

- 标题「有个问题想问你」/「有 N 个问题想问你」；每题之间 24（`question_card.dart:164`）。
- 题面 bodyLarge 16/1.5；小标题（题号 · header · 多选）用 eyebrow 三级色（`question_card.dart:263-281`）。
- 选项行：上间距 8，圆角 12，内边距 12，20 图标 + 12 间距；选中 = 主色容器 + 主色 50% 描边 + 实心勾，标题加粗；未选 = onSurface 3% 底 + outlineVariant 80% 描边（`question_card.dart:345-445`）。
- 「自定义答案」是 36 高文字按钮，＋ 旋转 45° 变成 ×；展开后是 1–4 行输入框（`question_card.dart:299-339`）。
- 底部「提交」44 高，未答完禁用；可拒绝时左「不回答」右「提交」，间隔 12（`question_card.dart:145-160,195-221`）。

### 2.9 轮次折叠与尾注

- 正常结束的一轮把过程收成一行：`✓ 已完成 · 7 次工具调用 · 1 条消息`，18 图标、14 次级色、尾部 16 箭头；展开后按原行挂在左细线下（`app/lib/ui/chat/widgets/turn_process.dart:16-30,55-64,175-265`）。被停下/出错的轮不折叠（`chat_rows.dart:125-130`）。
- 整轮展开/收起 280ms（「刚在眼前结束」的自动收拢用 240ms），内容先让出空间再淡入（`turn_process.dart:80-93,106-125`）。
- 回合脚注：12 号 tabular 三级色，最小高 36，内容离左边 8、右边 4（光学补偿）；`47 秒 · 12 步 · 约 ¥0.03 · 36 万 tokens · 117 tokens/秒 ›`，放不下时依次省略 tokens、速度、步数、花费，时长总在（`app/lib/ui/chat/widgets/turn_footnote.dart:15-17,28-44,51-90`）。
- 没有可挂的回复时，脚注单独一行（`chat_rows.dart:156-165`）。
- 本 app 增补「交付文件」卡（dsh-Go 无此卡，数据来自 DSH 的 `present` 工具）：card 玻璃、20 圆角，
  标题行 48 高（`lib/ui/chat/deliverables_card.dart`）；**默认折叠**，标题为 `交付文件 · N 个文件`；
  展开后每个文件一行（18 图标 + 文件名 bodyMedium + 说明/扩展名 labelSmall 三级色 + disclosure），
  点行进文件预览。卡仍遵守「卡前 12、脚注前 4」的间距，插在最终回答与轮次脚注之间。

### 2.10 流式态

- **首个 token 前**：20px 思考光球占一行，行高先占 32，内容接上时在 160ms 内交接（`assistant_message.dart:194-204,397-446`）。
- **流式光标**：2.5 宽，竖向约正文行高的 66%（16/1.65 时 ≈17.4，默认 18），主色，左边 2px；透明度 1↔0.25、周期 1s 呼吸；只在正文出现后贴在最后一段末尾，跟着换行；think 阶段不显示占位光标（`app/lib/ui/common/streaming_cursor.dart:9-15,28-66`，`markdown_body.dart:261-277`）。
- **长时间无新字**：光标停，正文下方 6 处一颗 5px 三级色点，900ms 后出现并呼吸；新字到达即撤（`assistant_message.dart:170-183,502-592`）。
- **流式收尾**：不跳字号、不在结束时闪动；Markdown 最后一段未闭合语法在渲染前修补（`markdown_body.dart:74-75`，`app/lib/ui/chat/render/stream_repair.dart:23`）。
- 新行首次出现：淡入 + 上移 8、高度从 0 长到全高，最多错开 8 项 ×30ms；只播一次（`app/lib/ui/chat/widgets/stream_motion.dart:49-58,130-155`）。

### 2.11 Markdown 与代码井

- 围栏代码：圆角 14、0.5 描边、底色 `codeWellBg`；标题条高 `max(36, 复制键高 + 8)`，左边 16、语言名 `monoLabel` 12 次级色、右侧 28 高复制键、条右端 8（`app/lib/ui/chat/render/code_block.dart:645-689,693-694`）。
- 代码正文：`mono` 13/1.55（嵌在工具详情里用 12/1.5），内边距 16/12，dense 时左右 12、上 4、下 12；默认不换行、横向滚动，回复里标题条可切换「自动换行」；长代码限高滚动；可选行号列右对齐、不可选中（`code_block.dart:415-428,545-585,596-689`）。
- 行内代码：等宽 0.875 倍字号、`codeWellBg` 底、0.5 边、圆角 6、左右 4 / 上下 1（`app/lib/ui/chat/render/markdown_body.dart:195-205`）。
- 标题 20/18/16.5/16/15/15 w600，行高 1.4–1.45；链接主色 + 0.6 下划线；引用左侧 3 条 outlineVariant；列表圆点 5（`markdown_body.dart:169-217,234-240`）。
- 表格：0.5 细线、表头 `codeWellHeader`、隔行 5–6% onSurface、单元格 12/8、单列最大 260、整表放不下横向滚动（`markdown_body.dart:241-256`）。
- 链接点击（`markdown_body.dart:285-359`）：`http`/`https`/`mailto` 直接交给系统；工作区文件（相对路径按会话 cwd 展开，`path:12` / `path:12:5` 的行号后缀先剥掉）在 App 内打开预览页；`example.com` 这类裸域名先在工作区 stat 同名文件，没有才弹「在浏览器打开 host？」；锚点、`javascript:`、`intent:`、`tel:` 不动作。本 app 的纯解析在 `lib/ui/chat/markdown_links.dart`，路由在 `lib/ui/chat/markdown_link_actions.dart`，预览页仍是 `lib/ui/files/files_page.dart`（Markdown 文件默认渲染、页头可切带行号的源码，渲染里的相对链接按 Markdown 文件目录解析；其他文本行号列不可选中，内容横向滚动；读取失败显示可行动的提示 + 重试，不做无限后台重试）。
- 图片（`markdown_image.dart:131-200,518-522`）：`![alt](url)` 在正文里**不内联解码**，只显示一行「图标 + 文件名 + 工作区图片/host」入口；点击后工作区图复用 `FilePreviewPage`（路径/大小/缩放），网络与 `data:image` 用独立 `ImagePreviewPage`（`InteractiveViewer` 0.8–5×）。入口是卡片玻璃、圆角 10；列表滚动不再解码长截图。本 app 在 `lib/ui/chat/markdown_image.dart`。

---

## 3. 输入框

### 3.1 布局与尺寸

- 外层：`SafeArea(bottom, minimum 8)` + 左右 12、下 8 的 padding；内容居中、最大宽 696（`app/lib/ui/chat/chat_screen.dart:2234-2251`）。
- 形态：chrome 玻璃胶囊，单行高 **48**（6 + 36 + 6），圆角 **28**；有 footer（模型胶囊）时，聚焦打字会展开成两行、圆角收到 **20**，键盘落下后只有草稿折行才保持展开（`app/lib/ui/chat/composer.dart:34-38,190-194,286-306,663-708,748-751,793-853`）。
- 左「＋」36 圆键（onSurface 6% 底、22 图标）；右发送键 36 圆；两键与文字同一行，多行时贴底（`app/lib/ui/chat/widgets/attachments.dart:28-75`，`composer.dart:663-708`）。
- 文字：15/1.45；单行垂直内边距 `max(4, (36 − 行高)/2)`；最多可见 2–6 行，按「键盘上方可用高度的 40%」折算（`composer.dart:173-178,494-495,591-613`）。
- 输入条内部左右 6、上下 6；无附件键时左边 18（`composer.dart:748-750`）。
- 大输入区外还有一层：错误/提示横幅、余额/安全模式、待办与目标条、活动条、插件胶囊，逐条间隔 8，各自 0 高时不占位（`chat_screen.dart:2246-2528`）。本 app 只保留错误/提示横幅与状态胶囊。
- 模式胶囊：新对话空态（「开始新的对话」下方）和展开的输入框上方各一枚；stadium 描边、左右 8/上下 5，
  13 图标 + 4 + labelSmall 中文模式名（最长 140，超出省略）+ 11 的 chevron；已开始会话改用锁图标。
  点开 70% 屏高的「选择模式」列表（`lib/ui/chat/agent_preset_chip.dart`、`agent_preset_sheet.dart`）。
  这是本 app 的补充：dsh-Go 的模式在抽屉品牌行，DSH 0.2.x 的 Agent 预设是会话级，放在新对话里更准确。

### 3.2 按钮状态

- 发送：实心主色圆、白/深墨 20 图标；禁用 = onSurface 12% 底 + 38% 前景（`composer.dart:1079-1102,1108-1163`）。
- 生成中、无文字且无附件 → 停止：18 图标、实心主色；`stopping` 时变忙（`composer.dart:514-515,551-555,1108-1113`）。
- 本 app 的主键按输入切换（`lib/ui/chat/composer.dart` `_showStop`）：运行中且输入为空 → 停止；
  输入文字或带附件 → 发送，发送方式由常驻的「排队 / 插话」胶囊切换（dsh-Go 是长按发送键出菜单，
  触屏上胶囊更好点）。`PromptMode` 只有 `queue`/`steer`，不做「中断并发送」；默认方式跟随
  Host 的 `ui-conversation.busyEnter`（读不到回退排队），用户切换只对当前轮有效，一轮结束后回到 Host 默认。
- 模型胶囊占剩余宽度并左对齐（`Flexible` 文字省略）：窄屏或模型名很长时，模式胶囊与发送/停止键
  不会再被挤出屏幕（360dp 有 widget 回归）。
- 有审批/提问等待时，停止键退为「安静」样式（淡底），因为卡上的按钮才是主操作（`composer.dart:126-129,620`）。
- 按下缩到 0.9、90ms；图标切换 160ms 缩放交叉（`composer.dart:1130-1151`）。
- 长按发送键（仅在可发送时）打开发送方式面板：插话 / 中断并发送 / 排队，各带一句说明（`chat_screen.dart:1038-1097`，`chat_zh.arb:64-70`）。
- 未连接时提示「连接引擎后即可发送」（本 app 改成「连接主机后即可发送」），同步中提示「正在同步对话」；运行中空输入提示「生成中 · 可直接插话」（本 app 改成「生成中 · 输入后可插话或排队」，`composer.dart:521-533`）。
- 「＋」附件只在连接后可用；无连接时仍可打字（`composer.dart:517-518`，`chat_screen.dart:2494`）。
- 附件/引用条在文字上方，展开/收起同一条 280ms 曲线，玻璃跟着长（`composer.dart:710-745`）。

### 3.3 键盘与安全区

- 聊天页 `resizeToAvoidBottomInset: true`，键盘从 Scaffold 让位；输入条自己贴底（`chat_screen.dart:2029,2236-2238`）。
- 手机横屏 + 键盘弹出（高度 < 480 且 inset > 0）时：顶栏与状态条淡出上移，把空间让给最近消息（`chat_screen.dart:1999-2003,2748-2792`，`_DockAside` `:2690-2746`）。
- 列表滚动手势**不**自动收键盘（`keyboardDismissBehavior: manual`），只有用户拖列表且焦点在输入框时才收（`chat_list.dart:1181,620-629`）。
- 硬件键盘：默认 Enter 换行，可在设置开启「Enter 发送」；Ctrl/⌘+Enter 发送；Shift+Enter 换行；IME 组字中不发送；Esc 双击 500ms 内停止生成（`composer.dart:355-359`，`chat_screen.dart:2451`）。

---

## 4. 会话抽屉

### 4.1 外观

- 宽 = `min(320 + 左侧安全区, 屏幕宽 − 56)`；抽屉只有右侧两角是圆的（28）；浮在聊天上，不是整页替换（`app/lib/ui/shell/home_shell.dart:135-140`，`app/lib/ui/shell/sessions_drawer.dart:236`）。
- 面板用 sheet fallback 实色，不创建 `BackdropFilter`：窄屏抽屉 1.0，大屏常驻侧栏 0.72 融入页面（`lib/ui/shell/sessions_drawer.dart:250-262`）。
- 内容统一贴 10 线：搜索条、行高亮、底栏按键；文字贴 20 线（`sessions_drawer.dart:113-115`）。

### 4.2 自上而下

1. **品牌行**：`20,14,10,10` padding；DSH 字标高 19，右侧「模式」「网页模式」各 36（本 app 不需要），再接「新对话」36 胶囊主色（20 图标 + 4 + labelLarge，左右 12/15）（`sessions_drawer.dart:160-191,361-424`）。
2. **搜索**：高 ≥40 的胶囊（pill 层，不模糊），左右 12，20 搜索图标 + 8 + bodyMedium 三级字；外边距 `10,2,10,6`；点开全屏搜索页（`app/lib/ui/shell/session_search_page.dart:27-98`）。搜索页顶栏：返回键 44 + 8 + 搜索框（≥44 高，chrome 玻璃，stadium），键盘自动聚焦（`session_search_page.dart:185-221,267-274`）。
3. **工作区切换 + 列表选项**：切换器占满剩余宽度，36 高、左对齐（18 图标 + 8 + 名称，点击开弹层）；右侧 36 圆键（`sessions_drawer.dart:213-224`，`app/lib/ui/workspace/workspace_switcher.dart:26-33,52-80`）。
4. **状态筛选**：胶囊行，间距 8，无会话时整行不占位（`app/lib/ui/shell/drawer/drawer_filter_bar.dart:18-31`）。
5. **会话列表**：padding `10,4,10,16`（`app/lib/ui/shell/drawer/drawer_list.dart:51-52`）。
6. **底部身份栏**（见 4.4）。

本 app 的偏离（`lib/ui/shell/sessions_drawer.dart`）：品牌行右侧保留主机切换，下一行是
「按目录筛选」；底部不再放主机身份栏，而是一行 `新建会话` 主按钮 + `已归档` 图标键 +
`设置` 图标键，主按钮高 44，图标键 44。目录筛选默认跟随当前打开会话的 cwd，手动选其它
目录或「全部目录」后固定，弹层里的「跟随当前会话」或主机切换可恢复默认。

空白会话（还没有第一轮的「新会话」）只在它是当前会话时出现在列表，并置顶；切到别的
会话后不显示。点「新建会话」会优先复用同工作区/同 cwd 的空白会话，草稿和已选模式
随会话恢复（`lib/state/sessions.dart` 的 `reusableBlank` / `visibleFor`）。

### 4.3 会话行

- 高 **44**，圆角 14，左右 10（文件夹内再缩进 30）；标题 15/1.4 单行省略；当前会话标题 w600（`app/lib/ui/shell/drawer/session_tile.dart:13-17,52-62,70-139`）。
- 当前/多选选中底色 = 主色 α0.09（浅）/ α0.18（深），160ms 淡入（`sessions_drawer.dart:75-79`，`session_tile.dart:108-123`）。
- 行尾最多一个标记：待确认/待回答 warning 文字；运行中 7px 主色呼吸点；未读 7px 中性点；置顶时 14 图钉（`session_tile.dart:61-81,140-151`）。
- 行内**不显示时间**：时间只决定它落在哪个日期组；参考的会话行只有标题与行尾标记（`session_tile.dart:124-153`）。
- 多选时标题前滑入 20 勾选圈 + 10 间距；本 app 可省多选（`session_tile.dart:58-59,178-231`）。
- 分组小标题：eyebrow 12 w600 三级色，padding `10,16,10,6`（`session_tile.dart:233-247`）。
- 分组顺序：DS Bot 行（不做）→ 置顶 → 文件夹 → 按日期（今天/昨天/本周/更早）（`drawer_list.dart:114-166`，`app/lib/state/drawer_view_state.dart:483-488`）。
- 长按行打开操作弹层：置顶、重命名、移动、分享、多选、归档、删除（`sessions_drawer.dart:527-610`）。

### 4.4 底部身份栏

- padding `10,9,10,13`；左侧 44 圆键 = 36 身份色圆 + 19 主机图标；中间主机名 titleSmall + 6 状态点 + 6 + 12 三级状态字；右侧下拉 18（`sessions_drawer.dart:949-1093`）。
- 右侧「全部功能」「设置」各 44 圆玻璃键（pill 层，不再模糊），间隔 8；长按设置进设置搜索（`sessions_drawer.dart:1082-1090,1097-1141`）。
- 点主机打开主机切换弹层（§5.2）。

---

## 5. 配对与主机表单

### 5.1 二级页框架

所有二级页（主机、设置、配对）共用：无 AppBar 色带；左上 44 圆玻璃返回键；内容里大标题 headlineLarge 26/1.3（padding `24,6,24,20`），副标题 bodyMedium 次级色；顶栏 56；内容列最大宽 720 居中（`app/lib/ui/shell/page_frame.dart:35-49,92-114,179-205,337-347`）。滚动到栏下时大标题淡出、栏内小标题淡入（`page_frame.dart:162-169`）。

### 5.2 主机表单（`dsh web` 地址 + token）

页面结构（`app/lib/ui/remote/web_host_form.dart:239-347`）：

1. `AppPage.list` 标题「添加 Web 地址」，非编辑态带一行说明「适用于已经发布在域名上、手机可以直接访问的 dsh web」（`web_host_form.dart:247-250`，文案 `app/lib/l10n/parts/remote_zh.arb:601-602`）。
2. 分组「基本信息」，footer 是启动要求（`--public-url`/`--trusted-host`、只允许 HTTPS、重启后令牌需更新）（`:254-257`，`remote_zh.arb:606`）。组内三个字段按块排列（`:258-325`）：
   - 名称：普通输入，提示「比如：电脑、家里的 Mac」；
   - 地址：label + helper + 行尾「粘贴」文字键（28 高、shrinkWrap、6 横 padding）；输入用 mono 15/1.4；hint `https://dsh.example.com`（`:269-298,245,274-284,291`）；「粘贴」读剪贴板并把完整启动链接里的 token 一并填进 token 栏，解析失败则整页提示（`web_host_form.dart:161-176`）。
   - 令牌：遮挡输入，`•` 掩码，关闭自动纠错/建议/个性化学习，键盘 visiblePassword；行尾 20 眼睛图标切换（`:299-323`）。
3. 校验在提交/测试时统一跑：地址解析失败 → 「请填写 http(s):// 开头的地址」；非 loopback 的 `http` → 「远程地址必须使用 HTTPS」；token 为空 → 「请填写登录令牌」；错误挂到对应字段下（`web_host_form.dart:103-127`，`remote_zh.arb:607-609`）。编辑已有主机时，token 读失败会留空并要求重填，避免覆盖（`:85-96`）。
4. 「测试连接」：真实走一遍登录握手；卡片显示转圈 + 当前步骤或失败原因，失败给「重试」（`web_host_form.dart:129-159,328,389-430`）。
5. 保存失败：页内 danger bodySmall（左右 24、下 16）；凭据异常再弹恢复对话框（`:329-333,187-200`）。
6. 底部操作条固定悬浮：上方 24 渐变到页面底色，下面实底，左右 16、下 `12 + 安全区`；两个等宽按钮「测试连接」（tonal，19 图标）与「保存」（filled），间隔 12；页面尾部预留 88（`app/lib/ui/remote/remote_form_bar.dart:7-43`，`web_host_form.dart:343-382`）。主按钮沿用主题：最小高 50、圆角 14（`app/lib/ui/theme/app_theme.dart:252-264`）；卡内的操作键才另设 44。
7. 编辑态底部居中一个 danger 文字「删除这台主机」，24 外距（`web_host_form.dart:334-342`，`remote_zh.arb:740`）。
8. 有未保存修改时，返回/下拉关页前统一拦截（`web_host_form.dart:349-352`）。
9. 主机列表页：账号卡 → 当前主机卡 → 账号主机 → Web 主机分组（每行 状态点 + 名称 + 地址，行尾编辑）→「添加 Web 地址」；root 是 `AppPage.list` + 刷新 44 键（`app/lib/ui/remote/remote_screen.dart:158-263`）。

### 5.3 主机切换弹层

- 底部弹层，最高 80% 屏高，可滚动；标题栏 + 分组（`app/lib/ui/remote/host_switcher.dart:73-76,113-124`）。
- 每行：主机类别图标、名称、副标题（`Web · https://…`），行尾当前主机为主色 20 勾；活动主机带 7 状态点 + 6 + 状态字；点非当前主机即切换，成功后关弹层（`host_switcher.dart:206-257,92-100`）。
- 底部另一组「管理远程主机」入口（`host_switcher.dart:171-196`，`remote_zh.arb:582`）。
- 抽屉底部的主机胶囊：pill 玻璃、`10,6,8,6` padding、7 状态点 + 7 + `名称 · 状态` labelMedium 次级色 + 2 + 16 下拉（`host_switcher.dart:22-68`）。

### 5.4 扫码配对（本 app 只保留「填地址 + token」时可跳过）

参考流程的视觉可供借用：页面标题「扫码配对电脑」+ 副标题；主体 padding `16,8,16,24`，步骤切换 220ms 淡入（`app/lib/ui/remote/pairing_page.dart:107-141`，文案 `app/lib/l10n/parts/remote_pairing_zh.arb:5`）。步骤卡是 20 圆角 card 玻璃、内边距 18（`:152-164`）。扫码框 1:1、圆角 20，下 14 一行 bodyMedium 次级说明，再 6 一行「粘贴配对链接」文字键（`:227-277`）。确认步：22 主色图标 + 10 + titleMedium，事实行标签列宽 64，指纹放代码井（圆角 14、0.5 描边、padding `14,10`、mono 13/1.6、每行 4 组），主按钮「是这台电脑，开始配对」+ 文字「不是这台，重新扫」上下排（`:281-358`，`remote_pairing_zh.arb:25-26`）。本 app 不做扫码时，这套卡片结构仍适用于「主机确认/连接详情」。

---

## 6. 关键交互

### 6.1 抽屉手势与返回键

- 抽屉用自定义 `DrawerDragRecognizer` 包住整个聊天列（`home_shell.dart:396-404`，`app/lib/ui/shell/drawer_drag.dart:12-39`）。
- 关着时：横向位移超过 **8px** 才判方向；向右接管，向左立即让给横向滚动；竖向为主的位移 >18px 让给列表（`drawer_drag.dart:63-75,108-120`）。
- 开着时：两个方向都由抽屉持有，同一根手指可推回（`drawer_drag.dart:49-52`）。
- 松手：速度 ≥ `kMinFlingVelocity` 走弹簧落位（500ms、bounce 0.15），否则按进度 ≥0.5 开、<0.5 关；开 340ms、关 240ms，曲线 `Cubic(0.32,0.72,0,1)`（`home_shell.dart:199-233,149-157`，`motion.dart:60,73-76`）。
- 面板位移用 `Transform`（paint-only），行程是 `(progress−1)×(宽度+24)`；遮罩透明度随进度线性（`home_shell.dart:557-613`）。
- 返回键优先级（`home_shell.dart:324-336`）：有快捷面板 → 关面板；多选中 → 结束多选；否则 → 关抽屉。抽屉全关时 `canPop: true` 交给系统退出。
- 斜杠面板打开时，返回键先关面板（`chat_screen.dart:2197-2201`）。

### 6.2 滚动与「回到底部」

- 贴底跟随时，内容高度变化在同一次布局里补位，不让最后一行抖；用户往下拖（方向 forward）立刻停止跟随（`chat_list.dart:637-655`，`_FollowPhysics` 在 `:2085+`）。
- 离开底部 >160 显示 44 圆玻璃「回到底部」，显示后到 24 才隐藏；有新内容时右上角 9px 主色点（带 1.5 页面色描边）（`chat_list.dart:1958-2076`）。
- 有待确认的审批/提问时，圆钮换成同高胶囊：18 warning 图标 + 8 + 「N 项待确认」labelLarge tabular + 4 + 18 箭头（`chat_list.dart:1980-2003`）。
- 往上翻到距顶 800 内自动加载更早历史（`chat_list.dart:665-671`）。

### 6.3 长按、复制与选择

- 用户气泡、助手正文长按都打开同一个消息菜单：顶部一段预览（最多几行），下面两组操作——本消息（复制/选择文字/引用/分享…）、会开新对话的（重新回答/分叉/编辑重发）（`app/lib/ui/chat/widgets/message_menu.dart:1-6,15-31`，`user_bubble.dart:69-98`，`assistant_message.dart:351-390`）。
- 「复制」写剪贴板后给一条轻提示「已复制」，触感反馈（`message_actions.dart:22-31`）；操作行里的复制键不弹提示，图标原地变对勾 1.4s（`message_actions.dart:93-101`）。
- 气泡长按同时支持「就地选字」，选中后浮条按上下文给出复制、引用、分享、更多等；可编辑的用户消息把「编辑」放最前（`user_bubble.dart:20-26`，`app/lib/ui/chat/widgets/message_selection.dart:20-23,87-119`）。
- 可识别的凭据在显示上遮挡，复制/编辑拿原文（`user_bubble.dart:30-33`）。本 app 可省。

### 6.4 折叠与展开

- 统一用 `ExpandReveal`：高度自上而下长、内容后 70% 淡入；收起时内容先淡、高度再收；完全收起才从树上移除（`app/lib/ui/common/expand_reveal.dart:5-11,46-50,79-91`）。
- 展开箭头 `AnimatedRotation` 0→0.5 圈，280ms（`stream_row.dart:86-98`）。
- 工具行进详情、工具组、思考全文、整轮过程都走这套；展开内容左边有 1px 竖线（x=12），内容从 32 起（`stream_row.dart:100-142`）。
- 整轮折叠在「这一轮刚在眼前结束」时先展开、再收成摘要，和操作行同一节奏（`turn_process.dart:79-125`，`chat_list.dart:683-696`）。

### 6.5 审批与提问的确认

- 审批按钮点击后立刻进入忙态（16 圈），成功时卡片随 Host 事件消失，失败恢复可点（`approval_card.dart:69-89`）。
- 「本对话都允许」属于更宽授权：先风险确认，再提交（`approval_card.dart:78-89`，`app/lib/ui/common/risk_notice.dart:187`）。
- 提问卡必须每题都有选项或自填才可提交；提交中按钮变圈；拒绝与提交成对，拒绝也走真实 Host 请求而不是隐藏卡片（`question_card.dart:79-137,145-221`）。
- 选择与自填草稿存在 `PageStorage`，滚出屏幕/切会话再回来还在（`question_card.dart:36-69`）。

### 6.6 无障碍与降级

- 状态色从不单独表意，旁边总有文字（`app/lib/ui/common/status_dot.dart:28-31`）。
- 过程行、卡片、抽屉行都有 `Semantics(button/expanded/selected/checked/label)`，读屏文案替代子节点（`stream_row.dart` 各用处、`chat_card.dart:144-153`、`session_tile.dart:89-96`）。
- 系统「移除动画」时：时长为 0、呼吸点停住、光标静止（`motion.dart:183-186`，`status_dot.dart:75-83`，`streaming_cursor.dart:39-48`）。
- 默认关闭玻璃模糊；玻璃走不透明 fallback，不创建模糊层（`surfaces.dart:38-41,144-146`）。

---

## 7. 给实现者的清单

### 7.1 必须一致（15 条）

1. **配色关系**：浅色 `#EBF1FE→#F6F7FC`、深色 `#1D222C→#1B1C23`；文字/线/面色按 §1.1；强调色只占 ≤5%（`palette.dart:16-33,37-40`）。
2. **玻璃层级**：默认关闭模糊；开启后只有顶栏/输入条（chrome）与底部弹层（sheet）真模糊；抽屉/常驻侧栏走 sheet 实色 fallback；卡与胶囊不模糊；关闭时全用不透明 fallback（`surfaces.dart:8-20,36-41`）。
3. **顶栏**：无 AppBar；56 高；44 圆玻璃键、8 间隔、12 外边距；标题 15/1.3 + 状态 11/1.25 + 6 状态点（`chat_header.dart:97,142-152,230-281,361-363`）。
4. **阅读列**：正文 720 最大宽、左右 16；浮层最大 696、离阅读列 12（`shapes.dart:82-90`，`chat_list.dart:1279-1282`，`chat_screen.dart:2244-2245`）。
5. **间距**：换轮 24、同轮 8、过程行之间 0、卡片前 12、脚注前 4（`chat_list.dart:1320-1331`）。
6. **用户气泡**：右对齐、≤82% 宽、16/8 内边距、20 圆角、accent 气泡色、正文 16/1.65（`user_bubble.dart:176-179,193-195`）。
7. **助手行**：无气泡全宽；过程行 24 图形 + 8 + 文字，展开内容 32 起、细线 x=12；正文 16/1.65（`stream_row.dart:19-44`，`chat_list.dart:1268-1303`）。
8. **输入条**：单行 48、键 36、圆角 28（有二级行时 20）、左右 12、chrome 玻璃；文字 15/1.45；最多 6 行（`composer.dart:173-178,190-194,748-751,793-853`）。
9. **发送/停止切换**：空输入 + 运行中 = 停止；有文字/附件 + 运行中 = 发送，发送方式由「排队 / 插话」胶囊切换（本 app 的触屏替代；dsh-Go 是长按发送键出菜单；默认取 Host `ui-conversation.busyEnter`，读不到为排队）；禁用底 onSurface 12%（`composer.dart:515,1079-1102`，`chat_screen.dart:1038-1097`）。
10. **思考与工具同一行解剖**：四类过程行（思考、工具、工具组、整轮折叠）共用一个头部，图形列 24 + 图标 18、
    文字列 32（再留 4 的点按溢出）、行尾箭头 12、整行 32；换图标或改细节不能移动文字列
    （`lib/ui/chat/process_row.dart`、`AppProcessRow`）。
11. **审批/提问卡**：20 圆角 card 玻璃、1px 语气色发丝线、16 标题内边距、20 标题图标；操作按钮 44 高；主色只给「允许本次 / 提交」（`chat_card.dart:57-110`，`approval_card.dart:116,147-192`，`question_card.dart:145-160`）。
12. **轮次尾注**：12 号 tabular 三级色、最小 36 高、渐次省略；整轮折叠摘要 + 280ms 展开（`turn_footnote.dart:15-17,51-90`，`turn_process.dart:55-64`）。
13. **流式光标**：2.5 宽、主色、1s 透明度 1↔0.25、只在正文出现后贴在最后一段末尾（`streaming_cursor.dart:9-15,28-66`，`markdown_body.dart:261-277`）。
14. **抽屉**：320 宽（安全区另加）、右侧 28 圆角、44 行高、10/20 对齐线、选中主色 9%/18%、行尾单一状态标记（`home_shell.dart:135-140`，`session_tile.dart:13-17,52-62,70-152`）。
15. **返回与手势**：抽屉开时返回先关抽屉；斜杠面板开时返回先关面板；抽屉手势 8px 判向、竖向 18px 让位（`home_shell.dart:324-336`，`chat_screen.dart:2197-2201`，`drawer_drag.dart:63-75`）。

### 7.2 可以简化

- **主题系统**：只保留雾蓝 light/dark 与「跟随系统」；不做主题包、自定义 accent、壁纸、颜色推导（`accent.dart:123-262` 的预设可只留 `mist`）。
- **Squircle**：没有连续曲率实现时，用 `RoundedRectangleBorder` 对应 6/10/14/20/28 近似；不要把 20 圆角卡写成 12。
- **聊天列表工程**：两段 sliver、行缓存、glide 贴底可以简化为单一 `ListView` + 「距底超过 160 显示回到底部、发送后 animateTo 底」；视觉与阈值照 §6.2 保留。
- **抽屉组织**：不做文件夹、置顶、多选、DS Bot、批量归档；保留按日期分组、搜索、当前高亮、运行/未读标记。
- **过程折叠**：不做「刚结束的一轮先展开再收起」的 settle 动画，直接显示摘要行；但摘要行样式与 280ms 展开保留。
- **消息菜单**：本 app 只需复制、选择文字、引用、编辑重发；分享/朗读/分叉可省。
- **代码与 Markdown**：先支持标题、段落、列表、引用、行内代码、围栏代码（等宽 + 横向滚动 + 复制）、链接、表格；数学、Mermaid、`dsh-ui` 视图、裸 JSON 修复可后置。
- **代码高亮**：时间不够时先纯等宽（`codeWellFg` on `codeWellBg`），不加语法色；不要为了高亮改底色。
- **顶栏右件**：模型胶囊可只在会话内保留一个入口（顶栏或输入条二选一）；日程钟、子代理、通话键不做。
- **动画**：不做「灵动档」弹簧、按压光晕、列表错开入场；保留 90/160/240/280/340ms 与 0.97 按压即可。
- **状态色**：保留 success/warning/danger/info 四组 + 代码井/diff 常量；ANSI、身份色、工具 8 色可裁到实际用到的类别。
- **配对**：不做扫码与账号中继，只保留「地址 + token」表单；若做「配对码/链接粘贴」，复用 §5.4 的卡片结构而不引入相机。
