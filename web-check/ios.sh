#!/usr/bin/env bash
# Runs on a macOS runner: boots the newest iPhone Pro Max simulator, opens the web app in Safari, adds it to the
# home screen and opens it from there (UI test in web-check/ios), saving screenshots in $OUT.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
URL="${1:?url}"; OUT="${2:?out dir}"; mkdir -p "$OUT"
UDID=$(xcrun simctl list devices available -j | jq -r \
  '[.devices | to_entries[] | select(.key | test("iOS")) | .value[] | select(.name | test("iPhone .* Pro Max"))] | last | .udid')
NAME=$(xcrun simctl list devices available -j | jq -r --arg u "$UDID" '[.devices[][] | select(.udid == $u)][0].name')
RUNTIME=$(xcrun simctl list devices available -j | jq -r --arg u "$UDID" '.devices | to_entries[] | select(.value[] | .udid == $u) | .key' | head -1)
echo "Simulator: $NAME ($RUNTIME) $UDID" | tee "$OUT/device.txt"
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl ui "$UDID" appearance light || true
brew list xcodegen >/dev/null 2>&1 || brew install xcodegen >/dev/null
( cd "$here/ios" && xcodegen generate >/dev/null )
TEST_RUNNER_CHECK_URL="$URL" TEST_RUNNER_OUT_DIR="$OUT" TEST_RUNNER_LOAD_WAIT="${LOAD_WAIT:-40}" \
  xcodebuild test -project "$here/ios/WebCheck.xcodeproj" -scheme WebCheck \
  -destination "id=$UDID" -derivedDataPath "$RUNNER_TEMP/webcheck-dd" CODE_SIGNING_ALLOWED=NO \
  -resultBundlePath "$OUT/result.xcresult" 2>&1 | tail -60 || echo "UI test failed (screens so far are saved)"
xcrun simctl io "$UDID" screenshot "$OUT/8-final-simctl.png" || true
xcrun xcresulttool export attachments --path "$OUT/result.xcresult" --output-path "$OUT/attachments" >/dev/null 2>&1 || true
rm -rf "$OUT/result.xcresult"
ls -la "$OUT"
