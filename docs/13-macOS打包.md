# 13 · macOS 打包（DMG / ZIP / 签名）

- 任务：`T-M1-036 macOS 打包脚本`（#64）
- 脚本：`scripts/package_macos.sh`
- 产物目录：`build/package/`

## 1. 用法

```bash
./scripts/package_macos.sh
```

默认流程：

1. Release 构建，架构 `x86_64;arm64`（Intel + Apple Silicon 通用）。
2. 运行 `ctest`。
3. 复制 App 到产物目录并做 **ad-hoc 签名**。
4. 生成 DMG（App + Applications 快捷方式 + 安装说明）。
5. 生成 ZIP。
6. 生成 `SHA256SUMS.txt`。

产物示例：

```text
build/package/
├── yuwen_dictation.app
├── YuwenDictation-0.2.0-macos-universal.dmg
├── YuwenDictation-0.2.0-macos-universal.zip
└── SHA256SUMS.txt
```

## 2. 常用选项

| 选项 | 说明 |
|---|---|
| `--output DIR` | 产物目录，默认 `build/package` |
| `--build-dir DIR` | CMake 构建目录，默认 `build/macos-release-<arch>` |
| `--archs LIST` | CMake 架构，分号分隔，默认 `x86_64;arm64` |
| `--native` | 只构建当前机器架构（`uname -m`） |
| `--sign IDENTITY` | codesign 身份，默认 `-`（ad-hoc） |
| `--no-dmg` / `--no-zip` | 只生成其中一种 |
| `--skip-tests` | 跳过 ctest（快速出包） |
| `--clean` | 构建前删除构建目录 |
| `-h, --help` | 帮助 |

示例：

```bash
# 本机架构快速出包
./scripts/package_macos.sh --native --skip-tests

# 只出 DMG
./scripts/package_macos.sh --no-zip

# 使用 Developer ID 签名（仍建议后续公证）
./scripts/package_macos.sh \
  --sign "Developer ID Application: Your Name (TEAMID)"
```

## 3. 产物说明

- **DMG**：双击挂载，把 `yuwen_dictation.app` 拖到 Applications。
- **ZIP**：适合上传/传输；解压后得到 App。
- **App**：`build/package/yuwen_dictation.app`，已签名，可直接运行。
- App 内已包含 `data/`、`assets/`、`images/`、`scripts/` 资源。
- 版本号取自 App 的 `Info.plist`（`CFBundleShortVersionString`）。

## 4. 签名与公证

### 4.1 默认 ad-hoc

没有 Apple Developer ID 证书时，脚本使用：

```bash
codesign --force --sign - --timestamp=none <app>
```

ad-hoc 签名能保证 App 内部完整性，但 **不能通过 Gatekeeper 公证检查**。首次打开需要：

1. Finder 右键 App → **打开**；或
2. ```bash
   xattr -dr com.apple.quarantine /Applications/yuwen_dictation.app
   ```

### 4.2 Developer ID

安装 **Developer ID Application** 证书后：

```bash
./scripts/package_macos.sh --sign "Developer ID Application: Your Name (TEAMID)"
```

脚本会自动加 `--options runtime`（Hardened Runtime）。正式对外分发还需要：

```bash
xcrun notarytool submit <dmg> --keychain-profile <profile> --wait
xcrun stapler staple <dmg>
```

脚本暂不自动提交公证，避免依赖账号凭据；需要时可在 CI/本地补这一步。

## 5. 语音包与数据

- 童声缓存位于 `~/Library/Application Support/YuwenDictation/tts/`，**不随安装包分发**。
- 安装后可在设置页点击“预热语音包”重新下载；需要本机 Python + edge-tts + ffmpeg。
- 也可以手动把旧机器的 `tts/` 目录复制到新机器相同路径。
- 进度、错词、照片等用户数据同样只留在本机。

## 6. 验证

脚本内置：

- CMake Release 构建
- `ctest --test-dir <build-dir> --output-on-failure`
- `codesign --verify --deep --strict`
- `spctl --assess` 提示（未公证时属预期）
- DMG/ZIP 校验和

手动检查：

```bash
hdiutil attach -nobrowse -readonly build/package/YuwenDictation-0.2.0-macos-universal.dmg
codesign --verify --deep --strict "/Volumes/汉字探险 0.2.0/yuwen_dictation.app"
lipo -archs "/Volumes/汉字探险 0.2.0/yuwen_dictation.app/Contents/MacOS/yuwen_dictation"
hdiutil detach "/Volumes/汉字探险 0.2.0"
```

## 7. 已知限制

- 未配置 Developer ID / 公证时，Gatekeeper 会提示“无法验证开发者”。
- Universal 构建要求 Xcode Command Line Tools 完整安装；Intel 机器交叉编译 arm64 可能较慢。
- 预热仍依赖本机 Python 环境；安装包不包含 `.venv-edge`。
- 当前只打 macOS；Windows 打包后续 MVP。
