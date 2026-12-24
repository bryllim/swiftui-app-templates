#!/bin/bash
# Verification gate for one template:  tools/verify.sh <App> <simulator id>
# Checks structure and house rules, builds clean with zero warnings, and runs the tests.
set -uo pipefail
APP="${1:?usage: tools/verify.sh <App> <simulator id>}"; SIM="${2:-}"
if [ -z "$SIM" ]; then
  echo "Name a simulator to test on. The app is installed there."; echo "  tools/verify.sh $APP <simulator id>"; echo
  xcrun simctl list devices available | grep iPhone; exit 2
fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; DIR="$ROOT/$APP"; SRC="$DIR/$APP"
DD="${DERIVED_DATA:-${TMPDIR:-/tmp}/apptemplates-$APP}"; LOG="$DD/verify.log"; FAIL=0
mkdir -p "$DD"; cd "$DIR" || exit 1
ok(){ echo "  ok    $1"; }; bad(){ echo "  FAIL  $1"; FAIL=1; }
check(){ if eval "$2" >/dev/null 2>&1; then ok "$1"; else bad "$1"; fi; }

echo "== $APP: structure"
for d in App Models ViewModels Views/Screens Views/Components DesignSystem Resources; do check "$d/" "[ -n \"\$(ls -A '$SRC/$d')\" ]"; done
check "README.md" "[ -s README.md ]"
check "README credits Bryl Lim" "grep -q 'Developed by Bryl Lim' README.md"
check "README has a state diagram" "grep -q 'stateDiagram' README.md"
check "no package dependencies" "! grep -rqE 'XCRemoteSwiftPackageReference|XCLocalSwiftPackageReference' $APP.xcodeproj && [ ! -e Podfile ] && [ ! -e Package.swift ]"
check "iOS 17.0 target" "grep -q 'IPHONEOS_DEPLOYMENT_TARGET = 17.0' $APP.xcodeproj/project.pbxproj"
check "no SF Symbols, Swift Charts or stock sheets" "! grep -rnE 'systemName:|systemImage:|import Charts|\.sheet\(|Color\.(blue|accentColor)\b' '$SRC' --include=*.swift"
check "no networking" "! grep -rnE 'URLSession|https?://' '$SRC' --include=*.swift | grep -vE 'bryllim|github.com/bryllim'"
check "no TODO, FIXME, try! or fatalError" "! grep -rnE 'TODO|FIXME|try!|fatalError' '$SRC' --include=*.swift"
for f in "$SRC"/Views/Screens/*.swift; do check "preview in $(basename "$f")" "grep -q '#Preview' '$f'"; done

echo "== $APP: clean build"
xcodebuild -project "$APP.xcodeproj" -scheme "$APP" -destination "id=$SIM" -derivedDataPath "$DD/dd" -jobs 6 \
  clean build test CODE_SIGNING_ALLOWED=NO > "$LOG" 2>&1; RC=$?
E=$(grep -cE '(^|: )error: ' "$LOG"); W=$(grep -E '\.swift:[0-9]+:[0-9]+: warning: ' "$LOG" | sort -u | wc -l | tr -d ' ')
[ "$RC" = 0 ] && ok "build and tests succeeded" || { bad "xcodebuild exited $RC"; grep -E 'error: |failed' "$LOG" | sort -u | head -15; }
[ "$E" = 0 ] && ok "0 errors" || bad "$E errors"
[ "$W" = 0 ] && ok "0 Swift warnings" || { bad "$W Swift warnings"; grep -E 'warning: ' "$LOG" | sort -u | head -10; }
grep -E 'Executed [0-9]+ tests|Test run with [0-9]+' "$LOG" | tail -2
[ "$FAIL" = 0 ] && echo "PASS $APP" || echo "FAILED $APP (log: $LOG)"
exit $FAIL
