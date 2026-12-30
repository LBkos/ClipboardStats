#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Pasteboard.app"
BIN="$APP/Contents/MacOS/ClipboardStats"

swift package resolve
sparkle=(.build/artifacts/*/Sparkle)
frameworks="${sparkle[0]}/Sparkle.xcframework/macos-arm64_x86_64"
test -d "$frameworks/Sparkle.framework"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks" build/tmp build/modulecache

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
    -F "$frameworks" -framework Sparkle \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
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
ditto "$frameworks/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
cp "${sparkle[0]}/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE.txt"
if [ -f Resources/AppIcon.icns ]; then
    cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi

codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "Built $APP"
