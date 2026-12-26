set -euo pipefail
x=$(ls -d /Applications/Xcode_26*.app | sort -V | tail -1); sudo xcode-select -s "$x/Contents/Developer"
mkdir -p out/Repro.app
xcrun -sdk iphonesimulator swiftc -parse-as-library -target $(uname -m)-apple-ios17.0-simulator repro/App.swift Quill/Shared/Extensions/QuillDisclosureStyle.swift -o out/Repro.app/Repro
cat > out/Repro.app/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>x.repro</string><key>CFBundleExecutable</key><string>Repro</string><key>CFBundlePackageType</key><string>APPL</string><key>UILaunchScreen</key><dict/></dict></plist>
P
swiftc repro/sheet.swift -o out/sheet
RT=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;r=[r for r in json.load(sys.stdin)["runtimes"] if r["platform"]=="iOS" and r["isAvailable"]];print(sorted(r,key=lambda r:r["version"])[-1]["identifier"])')
DEV=$(xcrun simctl create r com.apple.CoreSimulator.SimDeviceType.iPhone-16 "$RT")
xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV"
xcrun simctl install "$DEV" out/Repro.app
echo "runtime $RT"
# warm up so the first recording is not eaten by a slow first launch
xcrun simctl launch "$DEV" x.repro; sleep 20; xcrun simctl terminate "$DEV" x.repro
for look in light dark; do
  xcrun simctl ui "$DEV" appearance $look
  for v in current fixed; do
    [ $v = current ] && [ $look = dark ] && continue
    n=${v}_$look
    xcrun simctl io "$DEV" recordVideo --codec=h264 --force out/$n.mov & P=$!
    sleep 2
    SIMCTL_CHILD_VARIANT=$v xcrun simctl launch "$DEV" x.repro
    sleep 30; kill -INT $P; wait $P || true
    xcrun simctl terminate "$DEV" x.repro
    out/sheet out/$n.mov out/$n.jpg
    echo "===BEGIN $n==="; base64 -i out/$n.jpg | fold -w 4000; echo "===END $n==="
  done
done
# still picture with the nested group open
xcrun simctl ui "$DEV" appearance light
SIMCTL_CHILD_VARIANT=fixed SIMCTL_CHILD_HOLD=1 xcrun simctl launch "$DEV" x.repro; sleep 25
xcrun simctl io "$DEV" screenshot out/still.png
sips -Z 900 -s format jpeg -s formatOptions 50 out/still.png --out out/still.jpg >/dev/null
echo "===BEGIN still==="; base64 -i out/still.jpg | fold -w 4000; echo "===END still==="
