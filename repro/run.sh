set -euo pipefail
x=$(ls -d /Applications/Xcode_26*.app | sort -V | tail -1); sudo xcode-select -s "$x/Contents/Developer"
mkdir -p out/Repro.app
xcrun -sdk iphonesimulator swiftc -parse-as-library -target $(uname -m)-apple-ios17.0-simulator repro/App.swift -o out/Repro.app/Repro
cat > out/Repro.app/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>x.repro</string><key>CFBundleExecutable</key><string>Repro</string><key>CFBundlePackageType</key><string>APPL</string><key>UILaunchScreen</key><dict/></dict></plist>
P
swiftc repro/sheet.swift -o out/sheet
RT=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;r=[r for r in json.load(sys.stdin)["runtimes"] if r["platform"]=="iOS" and r["isAvailable"]];print(sorted(r,key=lambda r:r["version"])[-1]["identifier"])')
DEV=$(xcrun simctl create r com.apple.CoreSimulator.SimDeviceType.iPhone-16 "$RT")
xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV"
xcrun simctl install "$DEV" out/Repro.app
echo "runtime $RT"
for v in current rowstyle rowsview native; do
  SIMCTL_CHILD_VARIANT=$v xcrun simctl launch "$DEV" x.repro
  sleep 3
  xcrun simctl io "$DEV" recordVideo --codec=h264 --force out/$v.mov & P=$!
  sleep 9; kill -INT $P; wait $P || true
  xcrun simctl terminate "$DEV" x.repro
  out/sheet out/$v.mov out/$v.jpg
  echo "===BEGIN $v==="; base64 -i out/$v.jpg | fold -w 4000; echo "===END $v==="
done
