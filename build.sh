#!/bin/bash
# 编译 universal 二进制（arm64 + x86_64），输出到 build/：
#   xyzlcu       C 写的轻量客户端（转发给守护进程，没有守护进程时 exec 主程序）
#   xyzlcu-core  主程序（Swift）
# 用法: ./build.sh [--install|--rollback]；--rollback 恢复上一次安装的整套版本。
# 默认 ad-hoc 签名。可选：XYZLCU_CODESIGN_IDENTITY 指定已有的 codesign 身份。
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-}" in
  --rollback) exec python3 scripts/install_pair.py --rollback ;;
  ""|--install) ;;
  *) echo "usage: ./build.sh [--install|--rollback]" >&2; exit 2 ;;
esac
mkdir -p build
STAGE=$(mktemp -d "$PWD/build/.compile-XXXXXXXX")
trap 'rm -rf "$STAGE"' EXIT
SRC=(Sources/xyzlcu/*.swift Sources/IdentityProof/*.swift)
FW=(-module-cache-path "$PWD/build/module-cache" -wmo -framework AppKit -framework ApplicationServices -framework ScreenCaptureKit -framework CoreMedia -framework VideoToolbox -framework Vision -lz)
swiftc -O -target arm64-apple-macos13 "${SRC[@]}" "${FW[@]}" -o "$STAGE/xyzlcu-core-arm64"
if swiftc -O -target x86_64-apple-macos13 "${SRC[@]}" "${FW[@]}" -o "$STAGE/xyzlcu-core-x86_64"; then
  lipo -create "$STAGE/xyzlcu-core-arm64" "$STAGE/xyzlcu-core-x86_64" -output "$STAGE/xyzlcu-core"
else
  echo "warning: x86_64 编译失败，只生成 arm64" >&2
  cp "$STAGE/xyzlcu-core-arm64" "$STAGE/xyzlcu-core"
fi
clang -O2 -Wall -arch arm64 -arch x86_64 -mmacosx-version-min=13 Sources/client/xyzlcu.c -o "$STAGE/xyzlcu"
SIGNING_IDENTITY="${XYZLCU_CODESIGN_IDENTITY:--}"
if [[ "$SIGNING_IDENTITY" == "-" ]]; then
  echo "Signing with local ad-hoc identity (set XYZLCU_CODESIGN_IDENTITY to use an existing signing identity)."
else
  echo "Signing with the selected existing codesign identity."
fi
codesign -s "$SIGNING_IDENTITY" -f -i com.xyztech.xyzlcu "$STAGE/xyzlcu-core"
codesign -s "$SIGNING_IDENTITY" -f -i com.xyztech.xyzlcu.client "$STAGE/xyzlcu"
lipo -info "$STAGE/xyzlcu-core" "$STAGE/xyzlcu"
python3 scripts/install_pair.py --from-build "$STAGE" --bin-dir "$PWD/build"
if [[ "${1:-}" == "--install" ]]; then
  python3 scripts/install_pair.py --from-build "$STAGE"
fi
