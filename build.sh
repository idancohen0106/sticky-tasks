#!/bin/bash
# Builds "Sticky Tasks.app" and installs it into ~/Applications.
# Needs only the Xcode Command Line Tools (xcode-select --install); full Xcode also works.
# Compiles with swiftc directly: SwiftPM is unreliable with the Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"

ARCH=$(uname -m)
APP="build/Sticky Tasks.app"
mkdir -p .build build

# Try the default SDK first, then every other installed macOS SDK, newest first.
# (Some Command Line Tools installs ship a newer SDK whose SwiftUI macros are missing.)
CANDIDATES=("$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || true)")
for dir in /Library/Developer/CommandLineTools/SDKs /Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs; do
    [ -d "$dir" ] || continue
    while IFS= read -r sdk; do CANDIDATES+=("$sdk"); done < <(ls -d "$dir"/MacOSX[0-9]*.sdk 2>/dev/null | sort -rV)
done

SDK=""
FIRST_LOG=""
for candidate in "${CANDIDATES[@]}"; do
    [ -n "$candidate" ] && [ -d "$candidate" ] || continue
    # The app targets macOS 14, so older SDKs cannot build it.
    version=$(basename "$candidate" | sed -nE 's/^MacOSX([0-9]+).*/\1/p')
    [ -n "$version" ] && [ "$version" -lt 14 ] && continue
    echo "Compiling with $(basename "$candidate")…"
    if swiftc -O -parse-as-library -target "$ARCH-apple-macosx14.0" -sdk "$candidate" \
        Sources/StickyTasks/*.swift -o .build/StickyTasks 2>.build/compile.log; then
        SDK=$candidate
        break
    fi
    [ -z "$FIRST_LOG" ] && FIRST_LOG=$(grep -E "error:" .build/compile.log | head -10)
    echo "  that SDK did not work, trying the next one"
done
if [ -z "$SDK" ]; then
    echo "Build failed with every installed SDK. First error:" >&2
    echo "${FIRST_LOG:-$(tail -20 .build/compile.log)}" >&2
    echo "Install the Command Line Tools with: xcode-select --install" >&2
    exit 1
fi

if [ ! -f .build/AppIcon.icns ]; then
    swiftc -sdk "$SDK" scripts/make_icon.swift -o .build/make_icon
    rm -rf .build/AppIcon.iconset
    .build/make_icon .build/AppIcon.iconset
    iconutil -c icns .build/AppIcon.iconset -o .build/AppIcon.icns
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/StickyTasks "$APP/Contents/MacOS/StickyTasks"
cp Info.plist "$APP/Contents/Info.plist"
cp .build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --deep -s - "$APP" >/dev/null

mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/Sticky Tasks.app"
cp -R "$APP" "$HOME/Applications/"
echo "Installed: $HOME/Applications/Sticky Tasks.app"
