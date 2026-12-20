#!/bin/bash
# 生成"未签名 IPA" —— 不需要任何证书、描述文件或 Apple Developer Team ID。
# 用途：交给使用者用自己的证书/工具重签（iOS App Signer / Sideloadly / AltStore / codesign）。
# 运行要求：macOS + Xcode（16 推荐，iOS 16.0+ SDK）。
set -euo pipefail

cd "$(dirname "$0")"

PROJ="GwmKeyiOS.xcodeproj"
SCHEME="GwmKeyiOS"
APP="GwmKeyiOS.app"
OUT="GwmKeyiOS-unsigned.ipa"
DD="build"

echo "==> [1/4] 清理并编译（关闭签名）"
xcodebuild \
  -project "$PROJ" \
  -scheme "$SCHEME" \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath "$DD" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  clean build

BUILT_APP="$DD/Build/Products/Release-iphoneos/$APP"
if [ ! -d "$BUILT_APP" ]; then
  echo "错误：没找到 ${BUILT_APP}，编译可能失败" >&2
  exit 1
fi

echo "==> [2/4] 校验 Mach-O 可执行文件"
BIN="$BUILT_APP/GwmKeyiOS"
if [ ! -f "$BIN" ]; then
  echo "错误：app 内缺少可执行文件 GwmKeyiOS" >&2
  exit 1
fi
file "$BIN"
# 确认是 arm64 iOS 二进制
if ! lipo -info "$BIN" 2>/dev/null | grep -q arm64; then
  echo "警告：未检测到 arm64 架构，请检查编译产物" >&2
fi

echo "==> [3/4] 组装 Payload 并打包 IPA"
rm -rf Payload "${OUT}"
mkdir -p Payload
cp -R "$BUILT_APP" Payload/
# 去掉 .DS_Store 等无关文件
find Payload -name '.DS_Store' -delete 2>/dev/null || true
zip -qry "${OUT}" Payload

echo "==> [4/4] 校验 IPA"
unzip -l "${OUT}" | head -20
echo
echo "✅ 已生成未签名 IPA：$(pwd)/${OUT}"
echo "   大小：$(du -h "${OUT}" | cut -f1)"
echo
echo "接下来由你自己签名，例如："
echo "  • Sideloadly / AltStore / iOS App Signer：直接拖入 ${OUT}，填自己的 Apple ID 或证书"
echo "  • 命令行重签：解压后 codesign -f -s \"你的证书\" --entitlements ent.plist Payload/GwmKeyiOS.app，再 zip 回 IPA"
echo "  • 注意：未签名 IPA 不能直接装到真机，必须先签名"
