#!/usr/bin/env bash
# Build and package YuwenDictation for macOS.
#
# Defaults: Release build for x86_64 + arm64, ad-hoc signature, DMG + ZIP.
# Usage: ./scripts/package_macos.sh [options]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

OUTPUT_DIR="$ROOT_DIR/build/package"
BUILD_DIR=""
ARCHS="x86_64;arm64"
SIGN_IDENTITY="-"
MAKE_DMG=1
MAKE_ZIP=1
RUN_TESTS=1
CLEAN=0

usage() {
    cat <<'EOF'
用法: scripts/package_macos.sh [选项]

选项:
  --output DIR        产物目录（默认 build/package）
  --build-dir DIR     CMake 构建目录（默认 build/macos-release-<arch>）
  --archs LIST        CMake 架构，分号分隔（默认 x86_64;arm64）
  --native            只构建当前机器架构（uname -m）
  --sign IDENTITY     codesign 身份（默认 -，即 ad-hoc）
  --no-dmg            不生成 DMG
  --no-zip            不生成 ZIP
  --skip-tests        跳过 ctest
  --clean             构建前删除构建目录
  -h, --help          显示帮助

示例:
  ./scripts/package_macos.sh
  ./scripts/package_macos.sh --native --skip-tests
  ./scripts/package_macos.sh --sign "Developer ID Application: Your Name (TEAMID)"
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --output)
            [[ $# -ge 2 ]] || { echo "缺少 --output 的值" >&2; exit 2; }
            OUTPUT_DIR="$2"; shift 2 ;;
        --build-dir)
            [[ $# -ge 2 ]] || { echo "缺少 --build-dir 的值" >&2; exit 2; }
            BUILD_DIR="$2"; shift 2 ;;
        --archs)
            [[ $# -ge 2 ]] || { echo "缺少 --archs 的值" >&2; exit 2; }
            ARCHS="$2"; shift 2 ;;
        --native)
            ARCHS="$(uname -m)"; shift ;;
        --sign)
            [[ $# -ge 2 ]] || { echo "缺少 --sign 的值" >&2; exit 2; }
            SIGN_IDENTITY="$2"; shift 2 ;;
        --no-dmg) MAKE_DMG=0; shift ;;
        --no-zip) MAKE_ZIP=0; shift ;;
        --skip-tests) RUN_TESTS=0; shift ;;
        --clean) CLEAN=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *)
            echo "未知选项: $1" >&2
            usage >&2
            exit 2 ;;
    esac
done

if [[ "$ARCHS" == *";"* ]]; then
    ARCH_LABEL="universal"
else
    ARCH_LABEL="${ARCHS// /}"
fi

absolute_path() {
    case "$1" in
        /*) printf '%s' "$1" ;;
        *) printf '%s/%s' "$ROOT_DIR" "$1" ;;
    esac
}

OUTPUT_DIR="$(absolute_path "$OUTPUT_DIR")"
if [[ -z "$BUILD_DIR" ]]; then
    BUILD_DIR="$ROOT_DIR/build/macos-release-$ARCH_LABEL"
fi
BUILD_DIR="$(absolute_path "$BUILD_DIR")"

echo "== 汉字探险 macOS 打包 =="
echo "源码:   $ROOT_DIR"
echo "构建:   $BUILD_DIR"
echo "架构:   $ARCHS"
echo "产物:   $OUTPUT_DIR"
echo "签名:   $SIGN_IDENTITY"
echo

if [[ "$CLEAN" == 1 ]]; then
    echo "== 清理构建目录 =="
    rm -rf "$BUILD_DIR"
fi

echo "== 配置 CMake =="
cmake -S "$ROOT_DIR" -B "$BUILD_DIR" -G "Unix Makefiles" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_ARCHITECTURES="$ARCHS"

echo
echo "== 构建 =="
JOBS="$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"
cmake --build "$BUILD_DIR" -j "$JOBS"

if [[ "$RUN_TESTS" == 1 ]]; then
    echo
    echo "== 测试 =="
    ctest --test-dir "$BUILD_DIR" --output-on-failure
fi

APP_SRC="$BUILD_DIR/yuwen_dictation.app"
if [[ ! -d "$APP_SRC" ]]; then
    echo "错误: 找不到 $APP_SRC" >&2
    exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" \
    "$APP_SRC/Contents/Info.plist" 2>/dev/null || true)"
[[ -n "$VERSION" ]] || VERSION="0.0.0"

mkdir -p "$OUTPUT_DIR"
APP_STAGE="$OUTPUT_DIR/yuwen_dictation.app"
DMG_STAGE="$OUTPUT_DIR/dmg-stage"
rm -rf "$APP_STAGE" "$DMG_STAGE"
ditto "$APP_SRC" "$APP_STAGE"

echo
echo "== 签名 =="
SIGN_ARGS=(--force --sign "$SIGN_IDENTITY" --timestamp=none)
if [[ "$SIGN_IDENTITY" != "-" ]]; then
    SIGN_ARGS+=(--options runtime)
fi
codesign "${SIGN_ARGS[@]}" "$APP_STAGE"
codesign --verify --deep --strict --verbose=1 "$APP_STAGE"

ARTIFACTS=()

if [[ "$MAKE_DMG" == 1 ]]; then
    echo
    echo "== 生成 DMG =="
    mkdir -p "$DMG_STAGE"
    ditto "$APP_STAGE" "$DMG_STAGE/yuwen_dictation.app"
    ln -s /Applications "$DMG_STAGE/Applications"
    cat > "$DMG_STAGE/安装说明.txt" <<EOF
汉字探险 ${VERSION}（macOS 13+，${ARCH_LABEL}）

1. 把 yuwen_dictation.app 拖到 Applications 文件夹。
2. 首次打开：在 Finder 中右键 App →“打开”（本包未做 Apple 公证）。
   如果仍被拦截，可在终端执行：
   xattr -dr com.apple.quarantine /Applications/yuwen_dictation.app
3. 语音包：设置 → 语音 → 预热语音包（需要本机 Python + edge-tts + ffmpeg）。
   已经预热过的童声缓存在 ~/Library/Application Support/YuwenDictation/tts/，
   不会随安装包分发；未预热的词会回退本机 Tingting。
4. 摄像头/拍照权限：首次使用拍照时按系统提示允许。

数据只保存在本机，不上传、不联网（仅“预热语音包”按钮会联网）。
EOF
    DMG="$OUTPUT_DIR/YuwenDictation-$VERSION-macos-$ARCH_LABEL.dmg"
    rm -f "$DMG"
    hdiutil create -volname "汉字探险 $VERSION" -srcfolder "$DMG_STAGE" \
        -ov -format UDZO "$DMG" >/dev/null
    rm -rf "$DMG_STAGE"
    ARTIFACTS+=("$(basename "$DMG")")
fi

if [[ "$MAKE_ZIP" == 1 ]]; then
    echo
    echo "== 生成 ZIP =="
    ZIP="$OUTPUT_DIR/YuwenDictation-$VERSION-macos-$ARCH_LABEL.zip"
    rm -f "$ZIP"
    ditto -c -k --sequesterRsrc --keepParent "$APP_STAGE" "$ZIP"
    ARTIFACTS+=("$(basename "$ZIP")")
fi

if [[ ${#ARTIFACTS[@]} -gt 0 ]]; then
    ( cd "$OUTPUT_DIR" && shasum -a 256 "${ARTIFACTS[@]}" > SHA256SUMS.txt )
fi

echo
echo "== 打包完成 =="
for artifact in "${ARTIFACTS[@]}"; do
    ls -lh "$OUTPUT_DIR/$artifact"
done
if [[ -f "$OUTPUT_DIR/SHA256SUMS.txt" ]]; then
    echo "校验和: $OUTPUT_DIR/SHA256SUMS.txt"
fi
echo "App:    $APP_STAGE"

if [[ "$SIGN_IDENTITY" == "-" ]]; then
    echo
    echo "签名: ad-hoc（未公证）。首次打开请右键 → 打开，或执行："
    echo "  xattr -dr com.apple.quarantine /Applications/yuwen_dictation.app"
fi
if ! spctl --assess --type execute "$APP_STAGE" >/dev/null 2>&1; then
    echo "Gatekeeper: 未通过（未公证，属预期）。"
fi
