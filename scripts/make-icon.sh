#!/bin/bash
# Regenerates Resources/AppIcon.icns from the first frame of the cat Lottie.
# Requires a prior `swift build -c release` (it links the built Lottie.framework).
set -euo pipefail

cd "$(dirname "$0")/.."

FW=".build/release"
[ -d "$FW/Lottie.framework" ] || { echo "run 'swift build -c release' first"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# cat.lottie is a dotLottie (zip) holding the animation JSON.
unzip -o Sources/pet/Resources/cat.lottie -d "$TMP" >/dev/null
JSON="$(echo "$TMP"/animations/*.json)"

# Build the one-shot frame renderer against the already-built Lottie framework.
swiftc scripts/RenderFrame.swift -o "$TMP/renderframe" \
  -F "$FW" -framework Lottie -Xlinker -rpath -Xlinker "$FW"

ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  "$TMP/renderframe" "$JSON" "$ICONSET/icon_${s}x${s}.png"    "$s"
  "$TMP/renderframe" "$JSON" "$ICONSET/icon_${s}x${s}@2x.png" "$((s * 2))"
done

iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns
echo "Done: Resources/AppIcon.icns"
