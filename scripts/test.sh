#!/bin/bash
# Every automatic check in one go. Ends in PASS or FAIL. See docs/TESTING.md.
#   scripts/test.sh            build + logic checks + on-screen checks + load measurement
#   scripts/test.sh --quick    build + logic checks only (no windows appear)
cd "$(dirname "$0")/.." || exit 1
NAME="$(cat NAME)"
APP="build/$NAME.app/Contents/MacOS/$NAME"
RESULT=PASS
echo "1/3  Build, logic and artwork checks"
bash scripts/build.sh || RESULT=FAIL
if [ $RESULT = PASS ] && [ "$1" != "--quick" ]; then
    pkill -x "$NAME" 2>/dev/null && sleep 2
    echo; echo "2/3  On-screen checks (about 2 minutes; please do not touch the mouse)"
    "$APP" --uitest "${TMPDIR:-/tmp}/$NAME-uitest" || RESULT=FAIL
    echo; echo "3/3  Processor and memory, 15 seconds"
    "$APP" --bench 15 --theme snow | head -1 || RESULT=FAIL
fi
echo; echo "=============================="; echo "  RESULT: $RESULT"; echo "=============================="
[ $RESULT = PASS ]
