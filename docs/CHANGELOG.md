# 变更记录

格式：`## 未发布` 累积；发布时改成版本号 + 日期。只写用户可感知或维护者必须知道的变化。

## 未发布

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
