#!/bin/bash
# Gives the app a new name everywhere:   scripts/rename.sh Hushfall
set -e
cd "$(dirname "$0")/.."
OLD="$(cat NAME)"
NEW="$1"
[[ "$NEW" =~ ^[A-Z][A-Za-z]{2,24}$ ]] || { echo "Use one word, letters only, starting with a capital. Example: scripts/rename.sh Hushfall"; exit 1; }
old_lc="$(echo "$OLD" | tr '[:upper:]' '[:lower:]')"
new_lc="$(echo "$NEW" | tr '[:upper:]' '[:lower:]')"
find . -type f \( -name '*.swift' -o -name '*.sh' -o -name '*.md' -o -name '*.command' \) -not -path './build/*' -print0 |
    xargs -0 sed -i '' -e "s/$OLD/$NEW/g" -e "s/$old_lc/$new_lc/g"
printf '%s\n' "$NEW" > NAME
rm -rf build dist
echo "Renamed $OLD to $NEW. Now run: scripts/test.sh --quick"
