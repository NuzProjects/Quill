set -eux
cd "$(dirname "$0")"
mkdir -p Repro.app out
swiftc -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target "$(uname -m)-apple-ios26.0-simulator" main.swift reset.swift -o Repro.app/Repro
plutil -create xml1 Repro.app/Info.plist
plutil -insert CFBundleIdentifier -string dev.repro.tabfade Repro.app/Info.plist
plutil -insert CFBundleExecutable -string Repro Repro.app/Info.plist
plutil -insert CFBundlePackageType -string APPL Repro.app/Info.plist
plutil -insert UILaunchScreen -json '{}' Repro.app/Info.plist
DEVICE=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; print([x["udid"] for k,v in sorted(d.items()) if "iOS-26" in k for x in v if x["name"].startswith("iPhone")][0])')
xcrun simctl boot "$DEVICE"
xcrun simctl bootstatus "$DEVICE" -b
xcrun simctl install "$DEVICE" Repro.app
xcrun simctl launch --stdout="$PWD/out/app.log" "$DEVICE" dev.repro.tabfade
# Take a picture each time the app says a step is ready.
taken=0
for i in $(seq 1 300); do
  n=$(grep -c '^STEP' out/app.log || true)
  if [ "$n" -gt "$taken" ]; then
    name=$(grep '^STEP' out/app.log | sed -n "${n}p" | awk '{print $2}')
    xcrun simctl io "$DEVICE" screenshot "out/$name.png"
    sips -Z 800 -s format jpeg -s formatOptions 60 "out/$name.png" --out "out/$name.jpg" >/dev/null
    taken=$n
  fi
  [ "$taken" -ge 9 ] && break
  sleep 1
done
cat out/app.log
