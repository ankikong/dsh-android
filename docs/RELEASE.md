# 发布 APK（GitHub Actions）

工作流：`.github/workflows/release.yml`

## 版本真源

`pubspec.yaml` 的 `version: X.Y.Z+N` 是唯一真源，CI 不再用 `--build-name/--build-number` 覆盖：

| 产物字段 | 取值 |
|---|---|
| APK `versionName` | `X.Y.Z` |
| APK `versionCode` | `N` |
| Git tag | `vX.Y.Z`，工作流自动推导并创建，不需要手填 |

这样同一个提交上，本地 `tool/build_apk.sh --release` 和 CI 编出来的 `versionCode` 完全相同，互相覆盖安装不会降级
（Android 只拒绝更小的 versionCode，同号允许覆盖）。

发版步骤：把 `version` 的 `N` 加一（需要时同时改 `X.Y.Z`）→ 提交 → 运行工作流。tag 由 pubspec 推导，不再手填。
`N` 的上限：Google Play 2100000000，Android 平台 2147483647；侧载只需要保证单调递增。

## 首次配置：签名

release 必须用固定 keystore 签名。debug 签名（或每台机器各自生成的 keystore）证书不同，覆盖安装会报
`INSTALL_FAILED_UPDATE_INCOMPATIBLE`（设备提示“签名不一致”），跟 versionCode 大小无关。

1. 生成一次，**务必备份**（丢失后所有已装用户必须卸载重装才能继续升级）：

   ```bash
   keytool -genkeypair -keystore android/release.keystore -alias dsh \
     -keyalg RSA -keysize 4096 -validity 10000
   ```

2. 建 environment：Settings → Environments → **New environment** → 名字填 `release`
   - 在它的 **Environment secrets** 里加下表 4 个值（不是 Settings → Secrets and variables → Actions）
   - **Deployment branches and tags** 选 *Selected branches and tags*，加 `main`，这样非 main 的
     workflow 拿不到这把 key；可选 **Required reviewers** 加自己，发版时多一次批准
   - workflow 的 `build` job 已声明 `environment: release`，不声明就读不到这些 secret

   | Secret | 值 |
   |---|---|
   | `ANDROID_KEYSTORE_BASE64` | `base64 -w0 android/release.keystore` 的单行输出 |
   | `ANDROID_KEYSTORE_PASSWORD` | `android/key.properties` 里的 `storePassword` |
   | `ANDROID_KEY_ALIAS` | `dsh` |
   | `ANDROID_KEY_PASSWORD` | 与 `ANDROID_KEYSTORE_PASSWORD` 相同（PKCS12 的 key 密码即 store 密码） |

   四个值都不要带前缀、引号或多余空白；base64 必须单行（`-w0`）。

3. 本地构建用 `android/key.properties`（已 gitignore）：

   ```properties
   storeFile=release.keystore
   storePassword=<keystore 密码>
   keyAlias=dsh
   keyPassword=<同上>
   ```

缺少签名配置时，release 构建会回退 debug 签名并打印告警——只适合本机调试，产物不能覆盖正式包。

debug 构建的 applicationId 带 `.debug` 后缀（`cn.ankikong.dsh.debug`），本地调试包和发布包可以共存，互不覆盖。

## 触发

GitHub → Actions → **Release APK** → **Run workflow**：

- 分支选 `main`（`workflow_dispatch` 用的是所选 ref 上的工作流文件，版本号必须已经提交；
  `release` environment 只允许 `main` 部署，选别的分支会在环境门禁处失败）
- 不需要填 tag：工作流读取 `pubspec.yaml` 的 `version: X.Y.Z+N`，自动推导出 `vX.Y.Z`
- 推导出的 tag 已存在时工作流会直接失败，说明版本号还没改

工作流以**所选提交**为发布点。

如果 `release` environment 配了 **Required reviewers**，run 会在构建前停在“Waiting for approval”，
批准后才开始跑。

## 流程

1. 读取 `pubspec.yaml` 版本，推导 `vX.Y.Z`，检查 tag 是否已存在
2. 安装 JDK 21、Android SDK 35/36、NDK 28.2.13676358、Flutter 3.47.7
3. 从 Secrets 还原 release keystore
4. `tool/build_apk.sh --release --both`（版本号取自 pubspec，不覆盖）
   - 通用包（arm64-v8a + armeabi-v7a + x86_64）
   - arm64-v8a 单包
5. 校验两个 APK 的签名指纹并打印 SHA-256
6. 生成 `SHA256SUMS`
7. 先上传 GitHub Actions artifact（保留构建记录）
8. 构建成功后才创建并推送 annotated tag
9. 创建 GitHub Release，上传：
   - `dsh-android-<tag>-universal.apk`
   - `dsh-android-<tag>-arm64.apk`
   - `SHA256SUMS`

## 注意

- 换 keystore 等于换证书：已装用户必须卸载重装，发布后不要更换。
- 如果构建失败，tag 不会创建，可以直接修复后重跑（版本号不用动）。
- 如果 tag 已推送但 Release 上传失败，需要删除远端 tag/Release 后重跑，或改版本号发新 tag。
- 工作流使用 `GITHUB_TOKEN`，仓库 Settings → Actions → General 需允许 workflow 写 contents。
- 版本只能往前走：从旧提交编出的包装到已升级的设备上会因 versionCode 更小而失败，这是预期行为。

## 本地等价构建

```bash
tool/build_apk.sh --release --both
```
