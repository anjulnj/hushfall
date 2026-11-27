#!/bin/bash
# Builds and copies the app to /Applications.
set -e
cd "$(dirname "$0")/.."
NAME="$(cat NAME)"
bash scripts/build.sh
pkill -x "$NAME" 2>/dev/null && sleep 1 || true
rm -rf "/Applications/$NAME.app"
cp -R "build/$NAME.app" /Applications/
echo "Installed /Applications/$NAME.app"
open "/Applications/$NAME.app"
