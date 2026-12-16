# 功能拆分与状态

状态：`TODO` / `WIP` / `DONE` / `CUT`（明确不做）。验收以真机 + 真实 Host 为准，widget/单元测试为底线。

## F0 工程

| ID | 功能 | 验收 | 状态 |
|---|---|---|---|
| F0.1 | Flutter 工程 / 依赖 / 字体 / 许可 | analyze/test 通过 | DONE |
| F0.2 | Android 构建链（SDK 35/36、minSdk 26、INTERNET） | debug APK 安装启动 | DONE |
| F0.3 | 主题令牌与 MaterialApp 壳 | 亮暗主题、中文 locale | DONE |
| F0.4 | 连接/聊天探针（tool/probe.dart, chat_probe.dart） | 对真实 Host 列会话、watch/prompt | DONE |

## F1 主机与连接

| ID | 功能 | 验收 | 状态 |
|---|---|---|---|
| F1.1 | 地址 + token 解析/规范化 | 支持裸 URL/带 token URL/整行；http 仅 loopback | DONE |
| F1.2 | 欢迎/配对页 | 校验、错误提示、粘贴清洗、loading | DONE |
| F1.3 | secure storage token/cookie | 重启免 token；删除主机清凭据 | DONE（真机验证） |
| F1.4 | 连接状态机/重连/前台恢复 | 断网恢复自动重连；401 提示重配 | WIP（token 更新重试已修；401/断网真机待验） |
| F1.5 | 主机列表/切换/删除/编辑 | 多主机互不串线 | DONE（名称/地址编辑、当前主机置顶+最近使用排序、切换清当前会话；状态层 4 项单测） |
| F1.7 | 会话权限预设 | 只读/工作区修改/完全权限可切换 | DONE（Host catalog + 中文名；真机权限弹层） |
| F1.8 | 自定义 HTTP Headers / HTTP / 空 token | Header 进 secure storage；不再强制 HTTPS；token 可空 | DONE（表单 + 连接层 + 单测） |
| F1.6 | 错误映射 | 401/403/404/5xx/网络中文可行动 | DONE（单元测试） |

## F2 会话

| ID | 功能 | 验收 | 状态 |
|---|---|---|---|
| F2.1 | 会话列表（标题/时间/运行中/空白） | 首屏加载、排序、实时更新；空白会话只在它是当前会话时显示并置顶 | DONE |
| F2.2 | 归档过滤 / 子代理折叠 | 与 Host 归档集合一致 | DONE（子代理由 isSubagent 过滤） |
| F2.3 | 新建会话（工作区/cwd） | 创建后直接进入；同工作区/同 cwd 的空白会话优先复用（草稿、模式随会话保留） | DONE |
| F2.4 | 重命名 / 归档；删除（可选 bridge） | 无 bridge 时只归档；有 `supportsSessionDeletion()` 才显示删除 | DONE（删除待有 bridge 的 Host 验证） |
| F2.5 | 会话搜索 | 本地标题过滤已可用；Host 搜索未接 | WIP |
| F2.6 | 抽屉/侧栏/大屏自适应 | 840dp 断点 | DONE（窄屏抽屉 + ≥840dp 常驻侧栏，真机模拟 900dp 验证） |
| F2.7 | 按目录筛选会话 | 全部目录/各 cwd 分组；默认跟随当前会话 cwd，手动选择后固定、可恢复；筛选后 `/new` 绑定该 cwd | DONE（状态层 + widget：默认跟随/固定/恢复、底部三按钮同一行） |
| F2.8 | Agent 预设（模式）选择 | 新对话可选标准/PTC/极简/创造/自定义；空白会话可切换；第一轮后只读并解释原因 | DONE（状态层 + widget：内置中文名、会话投影、`agent-preset/locked`；模拟器 + 临时 Host 验证） |
| F2.9 | 冷启动恢复上次会话 | 在会话里返回桌面、或杀进程后重开，直接进入上次打开的会话；换主机不串用；Host 上已删除的会话回落到首页 | DONE（状态层单测；真机验证返回/force-stop 两种重开） |

## F3 聊天

| ID | 功能 | 验收 | 状态 |
|---|---|---|---|
| F3.1 | watch + ChatTranscript 折叠 | 快照/增量/重连重建 | DONE（真机+探针） |
| F3.2 | 历史窗口 + 上翻分页 | 50 条窗口、无重复/跳变 | WIP（上翻已实现，未压测） |
| F3.3 | 用户/助手/思考/工具/错误行 | 与 dsh-Go 视觉一致 | WIP（密集行/完成轮折叠/工具组已对齐；尾注/复制未做） |
| F3.4 | Markdown/代码高亮/表格/图片 | 流式下不闪烁 | WIP（Markdown/表格/图片入口可用，图片点击进预览页；文件链接路由见 F4.7；代码高亮/图片卡未做） |
| F3.5 | 输入框/发送/停止/排队/插话 | 运行中可停止；queue/steer；默认发送方式跟随 Host `ui-conversation.busyEnter`（读不到回退排队） | WIP（protocol cancel 已验证；运行中空输入=停止、有输入=发送（排队/插话）与 Host 默认方式由 widget/状态单测及临时 Host 探针覆盖；真机端到端待补） |
| F3.6 | 草稿按会话保存 | 切走再回恢复 | DONE（prefs 按主机+会话，350ms 去抖） |
| F3.7 | 附件（图片/文件） | 上传 receipt + 发送 | WIP（代码完成，真机未传） |
| F3.8 | 审批卡片 / 提问卡片 | 与 owner generation 一致 | DONE（真机点按审批/提问均通过） |
| F3.9 | 模型/推理强度选择 | 会话级生效 | WIP（自定义 mock provider 已验证选择生效；推理强度未验） |
| F3.10 | 长会话性能 | 流式不重建全页、行缓存 | WIP（已折叠完成轮/工具组，长会话压测未做） |
| F3.11 | 完成轮折叠 / 孤儿工具过滤 | 正常结束轮收成一行；历史窗口外 `tool` 占位不显示 | DONE（对照 dsh-Go `TurnProcessRow`；真实 Host 验证） |
| F3.12 | 实时思考自动展开 | 思考中自动显示滚动窗口，结束后收为预览 | DONE（widget 测试 + 真机） |
| F3.13 | 斜杠命令面板 | `/` 唤起；`/new` `/model`、Host compact/permission/plan/goal | DONE（真机面板与过滤；Host 缺 commands/list 时回退内置） |
| F3.14 | 上下文圆环 / 用量 | 显示百分比，点开 token 明细（含未缓存输入/缓存命中率） | DONE（快照 + `session/control` 实时帧叠 contextPressure/contextBreakdown/tokenUsage；单测；真机待补） |
| F3.15 | 最终回答工具栏 | 步数/耗时 + 复制/选择文本复制 | DONE（每轮回答下；真机菜单） |
| F3.16 | 折叠保留用户输入 / 输入框折叠态 | 用户输入永远外露；未聚焦时输入框收成单行 | DONE（widget 测试 + 真机） |
| F3.17 | 工具详情 / 图片预览 / 等待提示 | bash 命令+超时；read_image 缩略图/全屏；首 token 等待提示 | DONE（widget 测试；真实 Host 图片 part 验证） |
| F3.18 | 输入法收起折叠 / 滚动不吸附 | IME 收起时输入框折叠并隐藏权限；接近底部不自动吸底 | DONE（真机 + 滚动阈值改 2px） |
| F3.19 | Goal / Todo / Subagent 展示 | 目标条+详情（完成态隐藏）、待办进度+清单、子代理入口+返回主会话 | DONE（widget 测试；待办/目标读 `transcript.todos/goal` 事件折叠；待办在下一轮开始清空） |
| F3.20 | 交付文件卡（`present`） | `deliverables/presented` 按轮成卡；默认折叠；展开可见文件名/说明，点开 App 内预览；运行中不提前占位 | DONE（widget + 协议探针 + redroid 模拟器；物理机待补） |
| F3.21 | 默认模型与标题实时更新 | 新会话显示 Host 默认模型；首轮后侧栏标题/模型无需重启 | DONE（`session/control` 订阅 + catalog `defaultSelection`；状态层单测 + 模拟器） |

## F4 工作区 / 文件 / 终端

| ID | 功能 | 验收 | 状态 |
|---|---|---|---|
| F4.1 | 工作区列表/切换 | 影响新会话绑定 | DONE（设置内管理 + 新建时选择） |
| F4.2 | 文件树 / 路径导航 | 懒加载、隐藏文件、截断提示 | DONE（真机验证） |
| F4.3 | 文本预览（Markdown/代码/纯文本） | Markdown 默认渲染、可切源码；大文件保护 | DONE（Markdown 渲染 + 源码切换 widget；Redmi Note 5 真机验证渲染/源码/相对链接；文本/图片真机） |
| F4.4 | 图片/二进制预览与下载 | 分享/保存 | WIP（图片预览完成；二进制文件按 Host version 缓存后可交给其他应用打开，或经系统「另存为」保存到用户选的目录/文件名；APK 先引导「安装未知应用」再进系统安装器；分享未做） |
| F4.5 | 上传附件到会话 | `uploadFile` receipt + prompt；直连不支持 workspace upload 时明确说明 | DONE（代码完成，真机待传） |
| F4.6 | 终端 PTY + xterm | 输入/输出/resize/复制 | DONE（真机 pwd；resize 待验） |
| F4.7 | 聊天里的文件链接 | 点开 App 内预览（文本带行号/图片可缩放）；支持 `path:line[:col]` 后缀；裸域名先查同名文件再确认开浏览器；`http/https/mailto` 之外不拉起 App | DONE（单测 46 项 + widget；Redmi Note 5 + 临时 `dsh web` 真机验证文件链接/行号后缀/缺失文件/裸域名/返回栈） |

## F5 设置与交付

| ID | 功能 | 验收 | 状态 |
|---|---|---|---|
| F5.1 | 外观：主题模式/配色/玻璃/动效 | 即时生效并持久化 | WIP（已实现，真机仅基础验证） |
| F5.2 | 主机管理页 | 增删改切换 | WIP（名称编辑待加） |
| F5.3 | 关于/许可 | 入口与页面可用 | DONE（关于页、开源许可页、第三方声明页；应用内不显示版本号，版本以安装包 versionName / Release tag 为准） |
| F5.4 | 空态/错误/离线/骨架 | 全链路无死路 | WIP |
| F5.5 | 通知 / 状态栏保活 | 二级页：总开关、按确认/回答/失败/结束分类、测试提醒、保活；全局后台通知（任意会话，结束为轻量语义）；点击通知打开对应会话；单通道默认响铃+震动，系统设置可调 | WIP（全局通知已实现并通过 widget 测试；通知点击跳转已用 adb Intent 验证冷/热启动，真实通知点按与双机回归待补） |
| F5.6 | 单元/widget/协议测试 | analyze/test 全绿 | DONE（全量 `flutter test` 通过；数量以实际输出为准） |
| F5.7 | Release APK + README | 可安装、文档可复现 | DONE（release 使用固定 keystore 签名） |

## 明确不做（CUT）

本地 DSH 安装/引擎控制、SSH、DSH Remote/WebRTC/TURN、扫码配对、手机操控、联网搜索、论坛、酒馆、
伙伴小屋/桌宠、Star 提示、创意工坊/插件市场、生图、语音/ASR/TTS、i18n/语言切换、自更新、
桌面小组件、iOS 验收。
