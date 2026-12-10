# 变更记录

格式：`## 未发布` 累积；发布时改成版本号 + 日期。只写用户可感知或维护者必须知道的变化。

## 1.0.1 — 2026-12-10

- 修复运行中无法发送：以前 DSH 工作时输入条主键一律变成停止，插话和「等本轮结束再发」都没有入口。
  现在输入为空时仍是停止；输入文字或加附件后主键变回发送，由输入条里的「排队 / 插话」胶囊决定
  本轮结束后送达还是中途插话（一轮结束后自动回到排队）。顺带修窄屏：模型名较长或 360dp 手机上，
  运行中的输入条不再把发送/停止键挤出屏幕。
- 用量弹层补上「未缓存输入」「缓存写入」（>0 才显示）与「缓存命中」：命中率和 DSH Web 统计页同式，
  缓存读 ÷（未缓存 + 缓存读 + 缓存写）；Host 没报缓存读写时不显示命中率，避免误报 0%。
- 修复输入框的上下文圆环在会话里不出现/不更新：`watch()` 只给一次投影，圆环原来一直读打开会话时的
  `contextPressure`，新会话（打开时还没有压力）永远等不到值，旧会话的百分比也停在打开那一刻。
  现在打开中的会话自己叠 `session/control` 的 `tokenUsage` / `contextPressure` / `contextBreakdown` /
  `sessionStats` 四帧；比打开快照旧的帧不覆盖，侧栏仍忽略逐 token 投影，不重建列表。
- 新对话页与输入框上方新增「模式」胶囊：可选标准/PTC/极简/创造及自定义 Agent 预设；
  空白会话可切换，发出第一条消息后模式固定，弹层只解释原因。内置模式补了中文名和说明，
  自定义模式用 Host 返回的名称/描述。
- 修复新会话默认模型显示为空：会话还没有 `modelSelection` 投影时回退到模型目录的 Host 默认值；
  首轮之后 `session/control` 推送 `modelSelection`，输入框随投影更新。
- 修复侧栏会话标题在首轮后仍显示「新会话」：订阅 `session/control` 的 `title`、`blank`、
  `agentPreset`、`modelSelection` 投影并合并进会话目录；同时忽略逐 token 投影，避免列表反复重建。
  标题/模型现在不需要杀进程重进。
- 新对话空态在键盘弹出/横屏时改为可滚动，模式行加入后不再触发底部 overflow。
- 侧边栏底部把「新建会话」「已归档」「设置」合并成一行：新建会话仍是主按钮，
  已归档/设置改为 44dp 图标键；归档视图开启时图标变成「取消归档」并高亮。
- 侧边栏目录筛选默认跟随当前页面会话所在的目录；手动选其它目录或「全部目录」后固定，
  在弹层里选「跟随当前会话」或切换主机恢复默认。筛选行计数改为当前列表数量；
  聊天输入框 `/new` 新建会话继续绑定当前生效的目录。
- 修复 APK 下载/安装：声明 `REQUEST_INSTALL_PACKAGES`；预览页先检查「安装未知应用」权限并引导到
  系统设置，有权限后 APK 直接进系统安装器（不再走「用其他应用打开」选择器）。
- 下载缓存按 Host 的 `version` 复用：重复点「用其他应用打开 / 下载并安装」不再重新下载几十 MB，
  版本变化才重新下载；半截下载不会被复用。
- 修复待办条/目标条不跟随事件的问题：改读 `ChatTranscript.todos` / `.goal`（按 `todo/write`、
  `turn/start`、`goal/change` 折叠），不再读只在快照时更新的 `transcript.projections`。待办条会在
  下一条消息开始（`turn/start`）时消失，轮内状态变化实时可见；此前旧列表会一直挂到下一次重连快照。
- 新增「交付文件」卡：DSH 的 `present` 工具声明过的文件按轮显示在最终回答下方，默认折叠成
  「交付文件 · N 个文件」；展开后看文件名/说明，点一行进 App 内预览。只在轮结束后出现，运行中不提前占位。
- 不能预览的二进制文件改为「用其他应用打开」：先下载到应用缓存（1 MiB 窗口流式写入），再通过 FileProvider + 系统选择器交给其他应用；不申请存储权限，缓存只保留一天。
- 修复底部弹层溢出：新建会话的工作区列表、主机切换列表在条目多时不再撑破弹层（debug 下黄黑条纹，release 下内容被裁）；统一为标题固定、列表可滚动、最高 70% 屏高。
- 聊天回复里的文件链接现在点开 App 内预览：相对路径按会话 cwd 解析，文本带行号、图片可缩放，页头显示绝对路径与大小；`example.com` 这类裸域名先查工作区同名文件，找不到再确认开浏览器；`javascript:`/`intent:`/`tel:` 等未知 scheme 不再拉起 App。
- 修复文件链接预览：`lib/a.dart:18` / `:18:5` 这类带行号的写法不再把 `:18` 当文件名，直接打开对应文件；文件不存在时立即显示「文件不存在或已被移动。」和「重试」，不再一直转圈（关闭了 Riverpod 对文件读取失败的无限重试，并加 15 秒超时）。
- 聊天正文的图片改成和文件一样的入口：`![alt](path)` 只显示一行文件名，点击后才进入预览页（工作区图片复用文件预览页，网络/`data:` 图单独预览）；避免长截图在列表里内联解码造成卡顿，也不再出现破图。
- 远程直连主链路可用：地址+token 配对、secure cookie、会话列表/新建、聊天 watch/流式转录、发送/停止、附件、审批/提问、模型选择、归档/重命名。
- 文件浏览/文本/图片预览、终端（PTY + xterm + 快捷键/粘贴）、工作区管理与新建会话绑定已实现。
- 实测 dsh 0.2.3-alpha.4：`session/modelCatalog` 404，已加 `models/catalog` 回退。
- 真机验证（Redmi Note 5 / Android 11）：配对、cookie 免 token、会话、发送/错误卡、文件列表/图片预览、
  终端 `pwd`。
- 新增通知开关、状态栏保活前台服务、后台失败/审批/提问提醒；
- 新增 Goal/Todo 双条与详情、待办清单展开；已完成 Goal 不显示；子代理工具行可打开子会话，子代理页可返回主会话。
- 等待提示改为精确的 `waitingForFirstToken`：无首 token 才显示，任务结束/首 token 到达立即消失。
- 远程主机支持自定义 HTTP Headers（secure storage），不再强制 HTTPS，token 可留空匿名连接；
  输入法收起时输入框折叠并隐藏权限；聊天滚动接近底部不再吸附。
- 工具详情：bash 折叠摘要用 description，展开显示命令+超时；read_image 展开显示缩略图并可全屏；等待首 token 显示「等待模型响应…」。
- 折叠：用户提示词永不折进完成轮过程；输入框未聚焦时收成单行（＋/提示/圆环/发送），只在主动点击时展开并聚焦。
- 新增 GitHub Actions 发布工作流：输入 tag 自动打 tag、构建通用/arm64 APK 并上传 Release。
- 启动图标换成 DeepSeek Harness PWA 图标（icon-512），并补充 MIT 声明。
- 构建：`tool/build_apk.sh` + `tool/flutter_engine_repo.py`；钉住 3 个 AGP 9 不兼容的 Android 实现包。
- 文档体系：BUILD / TESTING / MAINTENANCE / ADR / 截图 / API_COOKBOOK / UI_REFERENCE。
- 输入框草稿按「主机 + 会话」持久化；切会话/重启恢复。
- 设置新增「关于」页：版本、远程-only 说明、开源许可页、内置第三方声明；GlassCard 补 Material 祖先修复 ListTile 断言。
- 关于页与设置入口不再显示应用内版本号：版本以安装包 `versionName`（Release tag）为准，避免出现两份互相矛盾的版本。
- 大屏（≥840dp）常驻会话侧栏；窄屏保持抽屉。
- 连接：地址不变仅更新 token 时立即重试；地址变化由主机切换自动重连，避免双重连接。
- 修复发布工作流：`android-actions/setup-android` 升到 v4。v3 默认执行 `sdkmanager tools`，而 `tools` 包已被
  Google 从 SDK 仓库下线，导致「Set up Android SDK」步骤失败；v4 默认只装 `platform-tools`。
- 版本号改为以 `pubspec.yaml` 为唯一真源：tag 必须与 pubspec 一致，CI 不再用 run number 覆盖 `versionCode`，
  同一提交的本地包与 CI 包同号，可以互相覆盖安装。
- release 改用固定 keystore 签名（CI 从 Secrets 还原，本地走 `android/key.properties`）；debug 包加 `.debug`
  后缀，和发布包共存、互不覆盖；签名 Secrets 放在 `release` environment 下，只有 main 的 workflow 能读到。
- 发布工作流不再手填 tag：由 `pubspec.yaml` 的版本推导 `vX.Y.Z` 并自动创建，Run workflow 即可发版。
- 新增通知开关、状态栏保活前台服务、后台失败/审批/提问提醒；
- 新增 Goal/Todo 双条与详情、待办清单展开；已完成 Goal 不显示；子代理工具行可打开子会话，子代理页可返回主会话。
- 等待提示改为精确的 `waitingForFirstToken`：无首 token 才显示，任务结束/首 token 到达立即消失。
- 远程主机支持自定义 HTTP Headers（secure storage），不再强制 HTTPS，token 可留空匿名连接；
  输入法收起时输入框折叠并隐藏权限；聊天滚动接近底部不再吸附。
- 工具详情：bash 折叠摘要用 description，展开显示命令+超时；read_image 展开显示缩略图并可全屏；等待首 token 显示「等待模型响应…」。
- 折叠：用户提示词永不折进完成轮过程；输入框未聚焦时收成单行（＋/提示/圆环/发送），只在主动点击时展开并聚焦。
- 新增 GitHub Actions 发布工作流：输入 tag 自动打 tag、构建通用/arm64 APK 并上传 Release。
- 启动图标换成 DeepSeek Harness PWA 图标（icon-512），并补充 MIT 声明。
- 构建：`tool/build_apk.sh` 新增 `--arm64` / `--both`，可同时产出通用 APK 和仅 arm64-v8a APK。
- 权限：会话权限 chip + 只读/工作区修改/完全权限弹层；上下文圆环与 token 明细弹层；每轮最终回答下加「步数 · 耗时」工具栏（复制/选择文本复制）；修复返回页面后输入框自动聚焦。
- 输入框密集化：扁平工具/思考行、紧凑 composer、斜杠命令面板（`/new` `/model` `/compact` `/permission` `/plan` `/goal`）。
- 聊天对齐 dsh-Go：完成轮折叠为「已完成 · N 次工具调用」；连续工具调用折叠；过滤历史窗口外的孤儿 `tool` 结果；实时思考自动展开并跟随滚动。
- 侧边栏新增「按目录筛选」：全部目录 / 各 cwd，带计数；筛选后新建会话绑定该目录；主机切换自动清空筛选；新增状态层与 widget 测试。
- 多主机：切换清除当前会话、编辑非活动主机不再抢 active、删除活动主机自动切到剩余主机、主机列表当前项置顶并按最近使用排序、设置内切换后回到主界面、切换弹层可直接添加主机；新增 4 项状态层单测。
- 真机验证 mock provider 下的流式文本、bash 工具、审批卡点按、提问卡作答、取消；工作区管理页可用。
- Release APK（80 MB，模板 debug 签名）构建并安装验证；正式签名待做。

- 初始化独立 Flutter 工程 `dsh-android`。
- vendor `dsh_client`（dsh-Go `da5877f1`）与 JetBrains Mono / DshIcons 字体。
- 移植 dsh-Go 雾蓝玻璃主题令牌（配色、字体、圆角、玻璃、动效）。
- 建立文档体系：计划、架构、功能清单、测试、维护契约、ADR 模板。
