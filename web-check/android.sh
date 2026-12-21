#!/usr/bin/env bash
# Runs inside reactivecircus/android-emulator-runner: opens the web app in Chrome, installs it to the home screen
# from Chrome's menu, opens it from the icon, and saves screenshots (and UI trees when a step fails) in $OUT.
set -uo pipefail
URL="${1:?url}"; OUT="${2:?out dir}"; TITLE="${3:-الملك}"; WAIT="${LOAD_WAIT:-60}"
mkdir -p "$OUT"
shot() { adb exec-out screencap -p > "$OUT/$1.png"; echo "saved $1"; }
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml "$OUT/$1.xml" >/dev/null 2>&1; }
# Taps the first node whose text, content-desc or resource-id matches the regex; returns 1 when none does.
tap() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || return 1
  local xy
  xy=$(python3 - "$1" <<'PY'
import re, sys, xml.etree.ElementTree as ET
pat = re.compile(sys.argv[1], re.I)
for n in ET.parse('/tmp/ui.xml').iter('node'):
    if any(pat.search(n.get(k) or '') for k in ('text', 'content-desc', 'resource-id')) and n.get('bounds'):
        a = list(map(int, re.findall(r'\d+', n.get('bounds'))))
        print((a[0] + a[2]) // 2, (a[1] + a[3]) // 2); break
PY
)
  [ -n "$xy" ] || return 1
  adb shell input tap $xy; echo "tapped $1 at $xy"
}
{ adb shell getprop ro.build.version.release; adb shell pm list packages | grep -i chrome; adb shell wm size; adb shell wm density; } | tee "$OUT/device.txt"
adb root >/dev/null 2>&1; sleep 3
adb shell "echo '_ --disable-fre --no-default-browser-check --no-first-run --disable-signin-promo' > /data/local/tmp/chrome-command-line"
adb shell am set-debug-app --persistent com.android.chrome >/dev/null 2>&1
adb reverse tcp:8765 tcp:8765
adb shell am start -n com.android.chrome/com.google.android.apps.chrome.Main -a android.intent.action.VIEW -d "'$URL'" 2>&1 | tee -a "$OUT/device.txt"
sleep 15
# First-run screens, in case the flags were ignored.
for _ in 1 2 3; do tap '^(Accept & continue|No thanks|Use without an account|Continue|Got it|Skip)$' && sleep 3; done
sleep "$WAIT"
shot 1-chrome
tap '^(Later|بعدين)$' && sleep 2   # our own install card
tap 'menu_button|More options' || { dump 2-menu-tree; }
sleep 2; shot 2-menu
if tap '^(Install app|Add to home screen|Add to Home screen)$'; then
  sleep 3; shot 3-install-dialog
  tap '^(Install|Add)$' && sleep 4
  tap '^(Add|Add automatically|Add to home screen)$' && sleep 3
  shot 4-after-install
else
  dump 3-menu-tree
fi
adb shell input keyevent KEYCODE_HOME; sleep 3; shot 5-home
if tap "^${TITLE}\$"; then
  sleep "$WAIT"; shot 6-standalone
else
  dump 5-home-tree
  # The icon may be in the app drawer.
  adb shell input swipe 540 1800 540 400 300; sleep 2
  if tap "^${TITLE}\$"; then sleep "$WAIT"; shot 6-standalone; else dump 5-drawer-tree; fi
fi
sleep 5; shot 7-standalone-later
ls -la "$OUT"
