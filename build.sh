#!/bin/sh
set -e
cd "$(dirname "$0")"
APP=build/BlushBeats.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/"
swiftc -O -swift-version 5 Sources/*.swift -o "$APP/Contents/MacOS/BlushBeats"
codesign --force --sign - "$APP"
echo "Built $APP"
[ -n "$NO_OPEN" ] || open "$APP"
