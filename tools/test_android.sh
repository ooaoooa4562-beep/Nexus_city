#!/usr/bin/env bash
set -euo pipefail
cd device-test
app=city.nexus.harbor
trap 'adb logcat -d -s godot Godot AndroidRuntime > android.log || true' EXIT
adb shell getprop ro.product.cpu.abilist
adb shell wm size 720x1280
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard
adb install -r NEXUS-CITY.apk
adb logcat -c
adb shell am start -W -n "$app/com.godot.game.GodotAppLauncher"
# Wait for the first 3D scene on a cold emulator, including shader setup.
sleep 20
adb shell pidof "$app"
adb exec-out screencap -p > menu.png
adb shell input tap 280 355
sleep 7
adb shell input swipe 125 598 125 535 1300
adb exec-out screencap -p > city.png
adb shell pidof "$app"
adb logcat -d -s godot Godot AndroidRuntime > android.log
if grep -Eq 'SCRIPT ERROR|FATAL EXCEPTION|createContext failed' android.log; then exit 1; fi
