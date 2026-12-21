#!/bin/sh
# Clean Release build of Session Timer, installed to /Applications.
# Usage: scripts/build.sh [--no-install]
set -eu
cd "$(dirname "$0")/.."

xcodegen generate --quiet
rm -rf build
xcodebuild -project SessionTimer.xcodeproj -scheme SessionTimer -configuration Release \
  -derivedDataPath build -allowProvisioningUpdates -quiet build

APP="build/Build/Products/Release/Session Timer.app"
codesign --verify --strict "$APP"
echo "Built: $APP"

[ "${1:-}" = "--no-install" ] && exit 0

if pgrep -x "Session Timer" >/dev/null; then
  osascript -e 'tell application id "com.olawils.SessionTimer" to quit'
  sleep 1
fi
rm -rf "/Applications/Session Timer.app"
ditto "$APP" "/Applications/Session Timer.app"
echo "Installed: /Applications/Session Timer.app"
