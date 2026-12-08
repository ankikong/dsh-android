# ADR-0007: AGP 9 兼容钉版与本地 engine Maven 仓

- 状态：接受
- 日期：2026-12-08
- 关联：F0.2、docs/BUILD.md
- 关联：ADR-0001

## 背景

Flutter 3.47 / AGP 9.1 / Kotlin 2.4 是当前工具链。首次 `flutter build apk` 实测遇到三类与本 app
逻辑无关的构建问题：

1. `path_provider_android 2.3.1` / `shared_preferences_android 2.5.5` 引入 `package:jni`，
   jni 1.2.1 的 Android 源码在 AGP 9 下缺 `kotlinx.coroutines` 与 `androidx.annotation`，编译失败。
2. `url_launcher_android 6.3.35` 用 `androidx.core.net.toUri` 但只声明 `androidx.core:core`，
   缺 `core-ktx`，Kotlin 编译失败。
3. `download.flutter.io` 的 engine jar（约 400 MB）在部分网络下只有几 KB/s；构建在 40 分钟后仍未完成。

## 决定

- 在 `pubspec.yaml` 的 `dependency_overrides` 钉住上面三个 Android 实现包，注释写清原因。
- 新增 `tool/flutter_engine_repo.py`：从已安装 Flutter SDK 缓存重建 engine Maven 工件，并补
  embedding POM 依赖；`tool/build_apk.sh` 启动本地静态仓并构建。
- 不改变 Flutter/AGP/Kotlin 版本，不修改 vendor 的插件源码。

## 后果

- 正面：构建可重复、快；升级 Flutter 时只重建本地仓；问题不污染业务代码。
- 负面：三个包暂时落后于最新版；Flutter 升级后 embedding POM 依赖可能需要同步。
- 触发重评：三个插件发布 AGP 9 兼容版本，或 Flutter 工具自带本地 engine 仓能力。

## 落地

- `tool/flutter_engine_repo.py`、`tool/build_apk.sh`
- `pubspec.yaml` `dependency_overrides`
- 验证：`tool/build_apk.sh` 成功；Redmi Note 5 Android 11 真机启动、连接、聊天、终端。
