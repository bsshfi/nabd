#!/bin/bash
# لقطات من محاكي الآيفون والآيباد: التطبيق يتنقّل لحاله ويكتب اسم كل شاشة في shot.txt
APP="$1"; NAME="$2"; OUT="$3"
mkdir -p "$OUT"
ID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']; n='$NAME'
l=[(k,x['udid'],x['name']) for k,v in d.items() if 'iOS' in k for x in v if n in x['name']]
l.sort(); print(l[-1][1] if l else '')")
[ -z "$ID" ] && { echo "ما لقيت $NAME"; xcrun simctl list devices available; exit 1; }
xcrun simctl boot "$ID" || true
xcrun simctl bootstatus "$ID" -b
xcrun simctl status_bar "$ID" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 || true
xcrun simctl io "$ID" screenshot --type=png /tmp/warm.png >/dev/null 2>&1; sleep 20
xcrun simctl install "$ID" "$APP"
xcrun simctl launch --stdout="$PWD/$OUT/out.txt" --stderr="$PWD/$OUT/err.txt" "$ID" com.wamdarc.nabd
seen=" "
D=$(xcrun simctl get_app_container "$ID" com.wamdarc.nabd data)
F=""
for i in $(seq 1 2500); do
  sleep 0.2
  [ -z "$F" ] && F=$(find "$D" -name shot.txt 2>/dev/null | head -1)
  [ -z "$F" ] && continue
  for n in $(cat "$F"); do
    case "$seen" in *" $n "*) continue;; esac
    seen="$seen$n "
    [ "$n" = "done" ] && break 2
    xcrun simctl io "$ID" screenshot --type=png "$OUT/$n.png" >/dev/null 2>&1
    printf '<%s>' "$n" >> "$(dirname "$F")/ack.txt"
  done
done
echo "captured:$seen"
[ "$seen" = " " ] && xcrun simctl io "$ID" screenshot --type=png "$OUT/00-stuck.png"
xcrun simctl spawn "$ID" log show --last 12m --predicate 'process == "Runner"' --style compact 2>/dev/null | grep -iE "flutter|exception|error" | tail -200 > "$OUT/log.txt" || true
xcrun simctl shutdown "$ID" || true
