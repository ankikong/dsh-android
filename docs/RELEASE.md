# 发布 APK（GitHub Actions）

工作流：`.github/workflows/release.yml`

## 触发

GitHub → Actions → **Release APK** → **Run workflow**：

- 分支选 `main`
- `tag` 填目标 tag，例如 `v1.1.0`
- 只能使用字母/数字/`.`/`_`/`-`，不能带 `/`
- 同名 tag 已存在时工作流会直接失败

工作流以**所选提交**为发布点。

## 流程

1. 校验 tag 格式和是否已存在
2. 安装 JDK 21、Android SDK 35/36、NDK 28.2.13676358、Flutter 3.47.7
3. `tool/build_apk.sh --release --both`
   - 通用包（arm64-v8a + armeabi-v7a + x86_64）
   - arm64-v8a 单包
4. 生成 `SHA256SUMS`
5. 先上传 GitHub Actions artifact（保留构建记录）
6. 构建成功后才创建并推送 annotated tag
7. 创建 GitHub Release，上传：
   - `dsh-android-<tag>-universal.apk`
   - `dsh-android-<tag>-arm64.apk`
   - `SHA256SUMS`

tag 形如 `v1.2.3` 时，APK 的 `versionName` 使用 `1.2.3`，`versionCode` 使用 Actions run number；
其他 tag 保持 `pubspec.yaml` 的版本号。

## 注意

- 当前 release 仍使用**模板 debug 签名**，未配置正式 keystore；正式分发前需要改
  `android/app/build.gradle.kts` 并配置签名 secrets。
- 如果构建失败，tag 不会创建，可以直接修复后重跑同 tag。
- 如果 tag 已推送但 Release 上传失败，需要删除远端 tag/Release 后重跑，或换新 tag。
- 工作流使用 `GITHUB_TOKEN`，仓库 Settings → Actions → General 需允许 workflow 写 contents。

## 本地等价构建

```bash
tool/build_apk.sh --release --both
```
