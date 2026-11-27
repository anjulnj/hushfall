#!/bin/bash
# Makes the files people download: dist/<Name>.dmg and dist/<Name>.zip, for Apple silicon and Intel.
set -e
cd "$(dirname "$0")/.."
NAME="$(cat NAME)"
VERSION="$(cat VERSION)"
bash scripts/build.sh universal
APP="build/$NAME.app"
codesign --verify --deep --strict "$APP"

rm -rf dist && mkdir -p dist
STAGE="$(mktemp -d)"
mkdir -p "$STAGE/dmg" "$STAGE/zip/$NAME"
cp -R "$APP" "$STAGE/dmg/"
ln -s /Applications "$STAGE/dmg/Applications"
cp docs/HOW_TO_OPEN.txt "$STAGE/dmg/How to open $NAME.txt"
cp -R "$APP" "$STAGE/zip/$NAME/"
cp docs/HOW_TO_OPEN.txt "$STAGE/zip/$NAME/How to open $NAME.txt"

echo "Packing…"
hdiutil create -quiet -volname "$NAME $VERSION" -srcfolder "$STAGE/dmg" -ov -format UDZO "dist/$NAME.dmg"
ditto -c -k --norsrc --keepParent "$STAGE/zip/$NAME" "dist/$NAME.zip"
(cd dist && shasum -a 256 "$NAME.dmg" "$NAME.zip" > SHA256SUMS.txt)
rm -rf "$STAGE"
echo "Made dist/ for version $VERSION:"
ls -lh dist
