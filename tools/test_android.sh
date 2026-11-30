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
# The input callback logs before the renderer presents the new district.
# Check the circular joystick in the frame so a stale menu cannot pass.
for attempt in {1..40}; do
  adb shell pidof "$app" >/dev/null
  adb exec-out screencap -p > city.png
  if python3 - <<'PYTHON'
from PIL import Image
import sys
im = Image.open("city.png").convert("RGB")
w, h = im.size
cx, cy = int(.097*w), int(.833*h)
samples = [im.getpixel((cx+x,cy+y)) for x in (-5,0,5) for y in (-5,0,5)]
sys.exit(0 if sum(g>149 and b>128 and g-r>25 for r,g,b in samples)>=6 else 1)
PYTHON
  then break; fi
  if [[ "$attempt" == 40 ]]; then echo "Joystick did not appear"; exit 1; fi
  sleep 2
done
adb shell input swipe 125 598 125 535 1300
sleep 3
adb exec-out screencap -p > city.png
adb shell pidof "$app"
adb logcat -d -s godot Godot AndroidRuntime > android.log
if grep -Eq 'SCRIPT ERROR|FATAL EXCEPTION|createContext failed|Program linking failed' android.log; then exit 1; fi
