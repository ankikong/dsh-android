# dsh-android 文档索引

文档只服务一个目标：**让下一次修改（人或 AI）能安全、快速地落地**。代码是事实来源；文档与代码冲突时，先改代码，再在同一个提交里修正文档。

## 必读顺序

| 顺序 | 文档 | 什么时候读 |
|---|---|---|
| 1 | [PLAN.md](PLAN.md) | 接手任务、确认范围与当前阶段 |
| 2 | [ARCHITECTURE.md](ARCHITECTURE.md) | 改连接、状态、目录或依赖方向 |
| 3 | [FEATURES.md](FEATURES.md) | 查某个功能是否在范围内、验收标准 |
| 4 | [UI_REFERENCE.md](UI_REFERENCE.md) | 改任何界面/交互前 |
| 5 | [API_COOKBOOK.md](API_COOKBOOK.md) | 调 `dsh_client`、改协议调用前 |
| 6 | [BUILD.md](BUILD.md) | 首次配环境、构建失败、升级 Flutter 后 |
| 7 | [TESTING.md](TESTING.md) | 提交前；新增功能时 |
| 8 | [MAINTENANCE.md](MAINTENANCE.md) | 升级 dsh_client/DSH、加功能、排查回归 |
| 9 | [CHANGELOG.md](CHANGELOG.md) | 每次可感知改动同步记录 |
| 10 | [RELEASE.md](RELEASE.md) | 打 tag、发 GitHub Release、查发布产物 |

## 文档所有权

| 文档 | 谁必须更新 |
|---|---|
| PLAN / FEATURES | 改范围、阶段、验收标准的人 |
| ARCHITECTURE | 改模块边界、状态所有权、依赖方向、连接流程的人 |
| UI_REFERENCE | 改设计令牌、聊天布局、输入框、抽屉、配对页的人 |
| API_COOKBOOK | 改 `dsh_client` 调用方式或 vendor 版本的人 |
| TESTING | 新增测试层、改造测试基建的人 |
| MAINTENANCE | 改升级流程、构建链、凭据/安全边界的人 |
| ADR | 做出**难以回退**的技术决定时；一个决定一篇 |
| CHANGELOG | 每个用户可感知的改动 |

## 目录

```text
docs/
  README.md            本索引
  PLAN.md              范围、阶段、里程碑、风险
  ARCHITECTURE.md      分层、目录、连接/会话/聊天数据流、UI 系统
  FEATURES.md          功能 ID、验收、状态
  UI_REFERENCE.md      dsh-Go 视觉/交互规范（移植来源）
  API_COOKBOOK.md      dsh_client 用法与坑
  BUILD.md             环境、构建、依赖钉版、故障排查
  TESTING.md           测试金字塔、命令、夹具
  MAINTENANCE.md       维护契约、升级步骤、扩展配方
  CHANGELOG.md         用户可感知变更
  RELEASE.md           GitHub Actions 打 tag / 发布 APK
  adr/                 架构决策记录
  templates/           新 ADR / 新功能规格模板
```

## 写文档的硬规则

1. **可执行**：写“在哪个文件、哪个方法、什么条件下、怎么验证”，不要写口号。
2. **带路径**：引用代码用 `lib/...` 相对路径，必要时加行号；行号会漂，路径与符号名优先。
3. **状态诚实**：未实现就写 `TODO`，降级就写降级原因；不把计划写成已完成。
4. **中文单语**：产品文案、文档、提交说明统一中文（代码标识符/协议字段保持英文）。
5. **同一提交**：行为变更与对应文档/测试在同一个提交里；不接受“以后补文档”。
6. **ADR 只增不改**：决定变了就新增一篇并标记取代关系，不重写历史结论。

