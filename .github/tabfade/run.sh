set -eux
cd "$(dirname "$0")"
mkdir -p Repro.app out
swiftc -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target "$(uname -m)-apple-ios26.0-simulator" main.swift -o Repro.app/Repro
plutil -create xml1 Repro.app/Info.plist
plutil -insert CFBundleIdentifier -string dev.repro.tabfade Repro.app/Info.plist
plutil -insert CFBundleExecutable -string Repro Repro.app/Info.plist
plutil -insert CFBundlePackageType -string APPL Repro.app/Info.plist
plutil -insert UILaunchScreen -json '{}' Repro.app/Info.plist
xcrun simctl list runtimes
DEVICE=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; print([x["udid"] for k,v in sorted(d.items()) if "iOS-26" in k for x in v if x["name"].startswith("iPhone")][0])')
xcrun simctl boot "$DEVICE"
xcrun simctl bootstatus "$DEVICE" -b
xcrun simctl install "$DEVICE" Repro.app
for MODE in old new; do
  SIMCTL_CHILD_MODE=$MODE xcrun simctl launch --stdout="$PWD/out/$MODE.log" "$DEVICE" dev.repro.tabfade
  sleep 2; xcrun simctl io "$DEVICE" screenshot out/$MODE-0-before.png
  sleep 5; xcrun simctl io "$DEVICE" screenshot out/$MODE-1-early.png
  sleep 5; xcrun simctl io "$DEVICE" screenshot out/$MODE-2-mid.png
  sleep 9; xcrun simctl io "$DEVICE" screenshot out/$MODE-3-after.png
  cat out/$MODE.log || true
  xcrun simctl terminate "$DEVICE" dev.repro.tabfade
done
