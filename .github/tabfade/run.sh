set -eux
cd "$(dirname "$0")"
mkdir -p out
brew install xcodegen >/dev/null
xcodegen generate
DEVICE=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; print([x["udid"] for k,v in sorted(d.items()) if "iOS-26" in k for x in v if x["name"].startswith("iPhone")][0])')
xcrun simctl boot "$DEVICE"
xcrun simctl bootstatus "$DEVICE" -b
rm -f /tmp/tabfade.log; touch /tmp/tabfade.log
xcodebuild -project Repro.xcodeproj -scheme Repro -destination "id=$DEVICE" -derivedDataPath /tmp/dd CODE_SIGNING_ALLOWED=NO test > out/test.log 2>&1 &
TEST=$!
# Two pictures during each slowed switch: just after the tap, and half way through.
taken=0
while kill -0 $TEST 2>/dev/null; do
  n=$(grep -c '^SWITCH' /tmp/tabfade.log || true)
  if [ "$n" -gt "$taken" ]; then
    taken=$((taken+1))
    name=$(printf '%02d-%s' $taken "$(grep '^SWITCH' /tmp/tabfade.log | sed -n "${taken}p" | awk '{print $2}')")
    xcrun simctl io "$DEVICE" screenshot "out/$name-a.png"
    sleep 3
    xcrun simctl io "$DEVICE" screenshot "out/$name-b.png"
    for f in out/$name-a out/$name-b; do sips -Z 600 -s format jpeg -s formatOptions 60 $f.png --out $f.jpg >/dev/null; done
  fi
  sleep 0.3
done
wait $TEST || tail -60 out/test.log
cat /tmp/tabfade.log
