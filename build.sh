#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Pasteboard.app"
BIN="$APP/Contents/MacOS/ClipboardStats"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/tmp build/modulecache

# Keep compiler caches inside the project; the plugin sandbox cannot be nested
# inside restricted environments, so macro expansion runs unsandboxed.
export TMPDIR="$PWD/build/tmp"

# Compile the same source tree that SwiftPM uses, including nested features.
sources=()
while IFS= read -r -d '' file; do
    sources+=("$file")
done < <(find Sources -type f -name '*.swift' -print0)

echo "Compiling…"
swiftc -O -swift-version 6 -disable-sandbox \
    -target arm64-apple-macos26.0 \
    -module-cache-path "$PWD/build/modulecache" \
    -framework Carbon \
    -framework ServiceManagement \
    -framework AppKit \
    -framework SwiftUI \
    -framework Combine \
    -framework IOKit \
    -framework ImageIO \
    "${sources[@]}" \
    -o "$BIN"

cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
    cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi

codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
echo "Built $APP"
