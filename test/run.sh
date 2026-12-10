#!/usr/bin/env bash
# Runs every check: manifest, node unit tests, qmllint, headless QML smoke test.
# QML steps need PySide6 (pip install PySide6-Essentials); they are skipped if it is missing.
set -u
cd "$(dirname "$0")/.."
status=0

echo "== manifest"
node test/manifest.check.js || status=1

echo "== unit tests"
node --test "test/*.test.js" 2>&1 | grep -E "^(not ok|# (tests|pass|fail))" || true
node --test "test/*.test.js" >/dev/null 2>&1 || status=1

PYSIDE=$(python3 -c "import PySide6,os;print(os.path.dirname(PySide6.__file__))" 2>/dev/null || true)
if [ -z "$PYSIDE" ]; then
    echo "== qml and e2e checks skipped (PySide6 not installed)"
    exit $status
fi

echo "== qmllint"
# "unqualified access" is style noise shared by all DMS plugins; everything else must be clean.
findings=$("$PYSIDE/qmllint" -I test/stubs Wallwidgy.qml WallwidgySettings.qml StartupCheck.qml 2>&1 \
    | grep -E "^(Warning|Error)" | grep -v "\[unqualified\]" | grep -v -E "locale|UTF-8" || true)
if [ -n "$findings" ]; then
    echo "$findings"
    status=1
else
    echo "clean"
fi

echo "== qml smoke"
python3 test/qml_smoke.py 2>&1 | grep -v -E "locale|UTF-8|for more information|GET /" || true
python3 test/qml_smoke.py >/dev/null 2>&1 || status=1

echo "== e2e (real curl against a mock API, stub dms)"
python3 test/e2e.py 2>&1 | grep -v -E "locale|UTF-8|for more information" || true
python3 test/e2e.py >/dev/null 2>&1 || status=1

exit $status
