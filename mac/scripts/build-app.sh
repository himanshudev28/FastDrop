#!/bin/bash
# Builds FastDrop.app into ./build/ .
#   scripts/build-app.sh            release build
#   scripts/build-app.sh --install  also copy to /Applications and relaunch
#   FASTDROP_CONFIG=debug scripts/build-app.sh   debug bundle (screenshot switches, see UI/DebugHooks.swift)
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/FastDrop.app
IDENTITY="${FASTDROP_SIGN_IDENTITY:-FastDrop Dev}"

# Universal binary (Apple silicon + Intel): one release build per architecture, joined with lipo. This works
# with just the Command Line Tools too (a single "--arch arm64 --arch x86_64" build needs Xcode's xcbuild).
# FASTDROP_ARCHS="arm64" makes a single-architecture build.
ARCHS="${FASTDROP_ARCHS:-arm64 x86_64}"
CONFIG="${FASTDROP_CONFIG:-release}"
[[ "$CONFIG" == release || "$CONFIG" == debug ]] || { echo "FASTDROP_CONFIG must be release or debug" >&2; exit 1; }
[[ "$CONFIG" == release || "${1:-}" != "--install" ]] || { echo "Only release builds are installed" >&2; exit 1; }
SLICES=()
for arch in $ARCHS; do
    echo "▸ Compiling ($CONFIG, $arch)…"
    swift build -c "$CONFIG" --product FastDrop --triple "$arch-apple-macosx"
    SLICES+=("$(swift build -c "$CONFIG" --triple "$arch-apple-macosx" --show-bin-path)/FastDrop")
done
mkdir -p build
if [[ ${#SLICES[@]} -gt 1 ]]; then
    lipo -create "${SLICES[@]}" -output build/FastDrop.bin
else
    cp "${SLICES[0]}" build/FastDrop.bin
fi
echo "  architectures: $(lipo -archs build/FastDrop.bin)"

echo "▸ Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp build/FastDrop.bin "$APP/Contents/MacOS/FastDrop"
cp Resources/Info.plist "$APP/Contents/Info.plist"

if [[ ! -f build/AppIcon.icns || scripts/make-icon.swift -nt build/AppIcon.icns ]]; then
    rm -rf build/AppIcon.iconset
    echo "▸ Rendering icon"
    swift scripts/make-icon.swift build/AppIcon.iconset >/dev/null
    iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# A stable identity keeps macOS's Local Network / Camera permissions across rebuilds; ad-hoc
# signatures change every build, so macOS forgets them. Create one with scripts/create-signing-identity.sh.
if security find-identity -p codesigning 2>/dev/null | grep -q "\"$IDENTITY\""; then
    echo "▸ Signing with \"$IDENTITY\""
    codesign --force --sign "$IDENTITY" --identifier com.fastdrop.mac "$APP"
else
    echo "▸ Signing ad-hoc (no \"$IDENTITY\" identity found)"
    echo "  Tip: run scripts/create-signing-identity.sh once so macOS remembers FastDrop's permissions."
    codesign --force --sign - --identifier com.fastdrop.mac "$APP"
fi

echo "✓ Built $PWD/$APP"

if [[ "${1:-}" == "--install" ]]; then
    # Quit politely so FastDrop says "bye" to nearby devices; force only if it doesn't exit.
    osascript -e 'tell application id "com.fastdrop.mac" to quit' 2>/dev/null || true
    for _ in 1 2 3 4 5; do pgrep -x FastDrop >/dev/null || break; sleep 1; done
    pkill -x FastDrop 2>/dev/null || true
    rm -rf /Applications/FastDrop.app
    cp -R "$APP" /Applications/
    open /Applications/FastDrop.app
    echo "✓ Installed to /Applications and launched"
fi
