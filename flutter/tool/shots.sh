#!/bin/bash
# يثبّت نسخة العرض على المحاكي، والتطبيق يتنقّل لحاله ويكتب «NABDSHOT اسم» في السجل، فنصوّر عندها
set -x
mkdir -p shots
adb wait-for-device
until [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = "1" ]; do sleep 3; done
sleep 40
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS
adb shell wm density 440
adb shell settings put system font_scale 1.0
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell pm grant com.wamdarc.nabd android.permission.POST_NOTIFICATIONS || true
adb logcat -c
adb shell am start -n com.wamdarc.nabd/.MainActivity
seen=""
for i in $(seq 1 420); do
  sleep 1
  for n in $(adb logcat -d -s flutter | grep -o 'NABDSHOT [a-z0-9_-]*' | awk '{print $2}'); do
    case " $seen " in *" $n "*) continue;; esac
    seen="$seen $n"
    [ "$n" = "done" ] && break 2
    adb exec-out screencap -p > "shots/$n.png"
  done
done
echo "captured:$seen"
adb logcat -d -s flutter AndroidRuntime > shots/flutter-log.txt || true
adb exec-out screencap -p > shots/zz-end.png || true
adb logcat -d -t 4000 | grep -iE 'nabd|flutter|anr|chromium|libc|DEBUG|impeller|lowmemory' | tail -400 > shots/all-log.txt || true
P=$(adb shell pidof com.wamdarc.nabd | tr -d '\r'); adb root || true; sleep 2; [ -n "$P" ] && adb shell "debuggerd -b $P" > shots/stacks.txt 2>&1 || true
