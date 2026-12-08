# 构建与环境

## 1. 版本

| 组件 | 版本 | 说明 |
|---|---|---|
| Flutter | 3.47.7 stable / Dart 3.13.5 | 与 dsh-Go 同线 |
| JDK | 21 | Gradle 9.3.1 / AGP 9.1.0 / Kotlin 2.4.0 |
| Android SDK | platform 35 + 36，build-tools 35.0.0 + 36.0.0 | platform 35 是部分插件 / AGP 的默认 |
| minSdk / targetSdk | 26 / Flutter 默认（36） | 只支持远程直连，无本地引擎 |
| App id | `cn.ankikong.dsh`（debug 包为 `cn.ankikong.dsh.debug`） | |

## 2. 一次性环境

```bash
export ANDROID_HOME="$HOME/Android/Sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$HOME/dev/flutter/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"

sdkmanager "platform-tools" "platforms;android-35" "platforms;android-36" \
  "build-tools;35.0.0" "build-tools;36.0.0"
flutter pub get
```

国内网络可选（本机加速，不提交）：

```bash
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
```

Gradle 发行包 / Maven 镜像属于**本机环境**，不要提交到仓库。若确实需要，在
`~/.gradle/init.d/mirror.gradle` 或本机 `android/*.gradle.kts` 里加，并在提交前还原。

## 3. 构建

```bash
tool/build_apk.sh                  # debug，全部 ABI
tool/build_apk.sh --release        # release，全部 ABI
tool/build_apk.sh --release --arm64 # release，仅 arm64-v8a
tool/build_apk.sh --release --both  # release，同时产出全部 ABI + arm64
```

产物在 `build/app/outputs/flutter-apk/`：

| 文件 | ABI | 用途 |
|---|---|---|
| `app-release.apk` | arm64-v8a + armeabi-v7a + x86_64 | 默认通用包（同时复制为 `app-release-universal.apk`） |
| `app-release-arm64.apk` | arm64-v8a | 现代手机，体积约 28 MB |
| `app-release-universal.apk` | 三个 ABI | 通用包的稳定命名 |

`--both` 会先构建通用包，再构建 arm64 包，最后把 `app-release.apk` 恢复成通用包；发布时按渠道选择对应文件。
两个包都用 release keystore 签名（配置见 [RELEASE.md](RELEASE.md)）。

`tool/build_apk.sh` 做两件事：

1. `tool/flutter_engine_repo.py` 从 **已安装 Flutter SDK 的缓存**重建四个 Android engine Maven
   工件（`flutter_embedding_debug`、`arm64_v8a_debug`、`armeabi_v7a_debug`、`x86_64_debug`）。
   Flutter SDK 已经带了同版本的 `bin/cache/artifacts/engine/android-*/flutter.jar`，这里只是把它们
   拆成 Gradle 期望的布局，并补上真实 embedding POM 的依赖（androidx annotation/lifecycle/tracing、
   relinker）。
2. 在 `127.0.0.1:8099` 临时起一个静态 Maven 仓，设置
   `FLUTTER_STORAGE_BASE_URL=http://127.0.0.1:8099`，再执行 `flutter build apk`。

这样首次构建不再从 `storage.flutter-io.cn` 拉 ~400 MB engine jar；本机实测从 40+ 分钟降到约 1 分钟
（不含 Gradle/AGP 首次依赖解析）。脚本只使用本机已安装的 Flutter 版本，不改变 engine 版本。

如果本机网络正常，也可以直接：

```bash
export ANDROID_HOME="$HOME/Android/Sdk"
flutter build apk --debug
```

### 3.1 为什么 POM 里要补依赖

真实的 `flutter_embedding_debug` POM 带 androidx / relinker 依赖；从 SDK 缓存重建的 jar 本身不含 POM。
少了这些依赖，app 会在启动时 `NoClassDefFoundError: com.getkeepsafe.relinker.ReLinker`，或编译期
`Cannot access androidx.lifecycle.LifecycleOwner`。`tool/flutter_engine_repo.py` 已包含：

- `androidx.annotation:annotation:1.9.1`
- `androidx.lifecycle:lifecycle-runtime:2.10.0`
- `androidx.tracing:tracing:1.2.0`
- `com.getkeepsafe.relinker:relinker:1.4.5`

升级 Flutter 后如果 embedding 的依赖变了，先跑一次真实构建；缺类时把对应依赖补进脚本的
`EMBEDDING_DEPS`，并更新本节。

## 4. 依赖钉版（AGP 9 兼容）

`pubspec.yaml` 的 `dependency_overrides` 不是随手加的：

| 包 | 钉在 | 原因 |
|---|---|---|
| `shared_preferences_android` | 2.4.28 | 2.5.x 用 `package:jni`；jni 1.2.1 在 AGP 9 下缺 `kotlinx.coroutines` / `androidx.annotation` 编译失败 |
| `path_provider_android` | 2.2.17 | 2.3.x 同样引入 jni；本 app 不需要 JNI 路径 |
| `url_launcher_android` | 6.3.33 | 6.3.35 源码用 `androidx.core.net.toUri` 却只声明 `androidx.core:core`（缺 core-ktx），编译失败 |

等这些插件发布 AGP 9 兼容版本后再评估解除。解除前必须跑完整 `flutter build apk --debug` 与真机启动。

## 5. 构建故障排查

| 现象 | 原因 | 处理 |
|---|---|---|
| 卡在 `Downloading https://services.gradle.org/...` | Gradle 发行包下载慢 | 换腾讯/阿里镜像（本机配置，不提交）或预置 `~/.gradle/wrapper/dists` |
| 卡在 `Preparing "Install Android SDK Platform 35"` | 只装了 36 | `sdkmanager "platforms;android-35"` |
| 卡在 `download.flutter.io` / 极慢 | engine jar 下载慢 | 用 `tool/build_apk.sh` |
| `jni` 编译报 `kotlinx.coroutines`/`NonNull` | 2.5.x shared_preferences / 2.3.x path_provider | 确认 overrides 生效 |
| `url_launcher` 报 `Unresolved reference 'toUri'` | 6.3.35 的 core-ktx 缺失 | 钉 `url_launcher_android: 6.3.33` |
| 启动白屏/黑屏 | 设备熄屏/doze；或旧 GPU 的 Impeller 问题 | `adb shell svc power stayon usb`；manifest 已关闭 Impeller |
| 启动崩溃 `ReLinker$Logger` | 本地 embedding POM 缺 relinker | 用 `tool/flutter_engine_repo.py` 重建并清 `~/.gradle/caches/modules-2/{files-2.1,metadata-*}/io.flutter` |

清 Gradle 对本地 engine 工件的缓存：

```bash
rm -rf ~/.gradle/caches/modules-2/files-2.1/io.flutter
rm -rf ~/.gradle/caches/modules-2/metadata-*/descriptors/io.flutter
```

## 6. 产物

- `build/app/outputs/flutter-apk/app-debug.apk`
- `build/app/outputs/flutter-apk/app-release.apk`
- 真机安装：`adb install -r <apk>`

release 签名来自 `android/key.properties`（本地）或 `ANDROID_KEYSTORE_*` 环境变量（CI），签名材料一律不入库；
生成与 GitHub Secrets 配置见 [RELEASE.md](RELEASE.md)。未配置时回退 debug 签名，产物无法覆盖正式包。
