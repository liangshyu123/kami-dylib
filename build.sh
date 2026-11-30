# KamiHeartbeat.dylib 编译脚本
# 在 macOS 上执行：直接用 xcrun clang 交叉编译 arm64 iOS dylib
# 或本脚本检测你机器上的工具链。
#
# 用法：
#   bash build.sh            # 自动检测 SDK，编译出 KamiHeartbeat.dylib
#   bash build.sh clean

set -e

NAME="KamiHeartbeat"
OUT="${NAME}.dylib"
ARCH="arm64"
MIN_IOS="12.0"

SRC="KamiHeartbeat.m KamiEntry.m KamiLicenseUI.m KamiUIConfig.m"

# 找到 iphoneos SDK
SDK_PATH=""
if command -v xcrun >/dev/null 2>&1; then
  SDK_PATH="$(xcrun --sdk iphoneos --show-sdk-path 2>/dev/null || true)"
fi
if [ -z "$SDK_PATH" ]; then
  # 兜底：常见 Xcode 位置
  for p in \
    "/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk" \
    "/Applications/Xcode-beta.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk"; do
    if [ -d "$p" ]; then SDK_PATH="$p"; break; fi
  done
fi

if [ -z "$SDK_PATH" ] || [ ! -d "$SDK_PATH" ]; then
  echo "错误：找不到 iphoneos SDK，请先安装 Xcode Command Line Tools 与 iOS SDK" >&2
  exit 1
fi

echo "使用 SDK: $SDK_PATH"

CC="${CC:-xcrun --sdk iphoneos clang}"

$CC \
  -dynamiclib \
  -arch "$ARCH" \
  -isysroot "$SDK_PATH" \
  -mios-version-min="$MIN_IOS" \
  -fobjc-arc \
  -fembed-bitcode=off \
  -framework Foundation \
  -framework UIKit \
  -framework Security \
  -o "$OUT" \
  $SRC

echo "编译完成: $OUT"
ls -lh "$OUT"

# 打印依赖与架构信息
echo "--- 架构 ---"
xcrun --sdk iphoneos lipo -info "$OUT" 2>/dev/null || file "$OUT"
echo "--- 动态库信息 ---"
xcrun --sdk iphoneos otool -L "$OUT" 2>/dev/null || true

cat <<'EOF'

==========================================================
成品: KamiHeartbeat.dylib  (arm64)
拿去全能签 / 重签名工具，把 dylib 注入目标 IPA 的
LC_LOAD_DYLIB，再自签即可。

服务器地址已写死: https://km.47.254.47.138.nip.io
如需改动，编辑 KamiHeartbeat.m 里 _serverBase 初值后重编。
==========================================================
EOF
