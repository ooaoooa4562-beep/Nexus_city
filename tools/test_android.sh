#!/usr/bin/env bash
set -euo pipefail
cd device-test
app=city.nexus.harbor
collect_logs() {
  adb logcat -d -s godot Godot AndroidRuntime > android.log || true
  adb logcat -b crash -d > crash.log || true
  tail -45 android.log
  if [[ -s crash.log ]]; then tail -60 crash.log; fi
}
trap collect_logs EXIT
adb shell getprop ro.product.cpu.abilist
adb shell wm size 720x1280
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard
adb install --abi "${TEST_ABI:?}" -r NEXUS-CITY.apk
adb logcat -c
adb logcat -b crash -c
adb shell am start -W -n "$app/com.godot.game.GodotAppLauncher"
# Wait for the first 3D scene on a cold emulator, including shader setup.
sleep 20
adb shell pidof "$app"
adb exec-out screencap -p > menu.png
adb shell input tap 280 355
for attempt in {1..25}; do
  adb shell pidof "$app" >/dev/null
  adb logcat -d -s godot | grep -F 'NEXUS CITY entered playable district' >/dev/null && break
  sleep 2
done
adb logcat -d -s godot > entered.log
grep -F 'NEXUS CITY entered playable district' entered.log
adb shell input swipe 125 598 125 535 1300
adb exec-out screencap -p > city.png
adb shell pidof "$app"
adb logcat -d -s godot Godot AndroidRuntime > android.log
if grep -Eq 'SCRIPT ERROR|FATAL EXCEPTION|createContext failed|Program linking failed' android.log; then exit 1; fi
