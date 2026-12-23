#!/usr/bin/env bash
set -euo pipefail

APK="${1:-/tmp/nj-x86_64-smoke.apk}"
PKG="dev.dmapp.download_manager"

adb wait-for-device
adb install "$APK"
adb shell pm path "$PKG"
adb shell dumpsys package "$PKG" | grep -E "(versionCode=|versionName=|ALLOW_BACKUP)" || true
adb logcat -c
adb shell am start -W -n "$PKG/.MainActivity"
sleep 6

PID=$(adb shell pidof "$PKG" | tr -d '\r' || true)
echo "RUNNING_PID=$PID"

if [ -z "$PID" ]; then
  echo "=== PROCESS NOT RUNNING: DUMPING DIAGNOSTICS ==="
  adb shell dumpsys activity processes | grep -A 5 -i "dmapp" || true
  adb shell ps -A | grep -i "dmapp" || true
  echo "=== LOGCAT (AndroidRuntime / flutter / System.err / DEBUG / ActivityManager / Process / libc) ==="
  adb logcat -d -v time -s AndroidRuntime:E flutter:V System.err:W DEBUG:F ActivityManager:I Process:I libc:F || true
  echo "=== LOGCAT TAIL (last 120 lines) ==="
  adb logcat -d -v time -t 120 || true
  exit 1
fi

FATAL=$(adb logcat -d -s AndroidRuntime:E | grep -E "FATAL EXCEPTION" || true)
if [ -n "$FATAL" ]; then
  adb logcat -d -s AndroidRuntime:E
  exit 1
fi

echo "ANDROID_API35_SMOKE=PASS"
