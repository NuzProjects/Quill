set -eux
set -m
cd "$(dirname "$0")"
mkdir -p Repro.app out
swiftc -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target "$(uname -m)-apple-ios26.0-simulator" main.swift -o Repro.app/Repro
swiftc -sdk "$(xcrun --sdk macosx --show-sdk-path)" sheet.swift -o sheet
plutil -create xml1 Repro.app/Info.plist
plutil -insert CFBundleIdentifier -string dev.repro.tabfade Repro.app/Info.plist
plutil -insert CFBundleExecutable -string Repro Repro.app/Info.plist
plutil -insert CFBundlePackageType -string APPL Repro.app/Info.plist
plutil -insert UILaunchScreen -json '{}' Repro.app/Info.plist
DEVICE=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; print([x["udid"] for k,v in sorted(d.items()) if "iOS-26" in k for x in v if x["name"].startswith("iPhone")][0])')
xcrun simctl boot "$DEVICE"
xcrun simctl bootstatus "$DEVICE" -b
xcrun simctl install "$DEVICE" Repro.app
for MODE in current noreset noanim txn; do
  SIMCTL_CHILD_MODE=$MODE xcrun simctl launch "$DEVICE" dev.repro.tabfade
  sleep 5
  xcrun simctl io "$DEVICE" recordVideo --codec=h264 --force out/$MODE.mov &
  REC=$!
  sleep 25
  kill -INT $REC
  wait $REC || true
  ./sheet out/$MODE.mov out/$MODE.jpg
  xcrun simctl terminate "$DEVICE" dev.repro.tabfade
done
