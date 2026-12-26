set -eux
cd "$(dirname "$0")"
mkdir -p out /tmp/shots
# The code under test comes straight from the app.
sed -n '/^\/\/\/ Puts a tab back at the top/,/^}/p' ../../Quill/App/TabbarView.swift > App/reset.swift
sed -i '' '1s/^/import SwiftUI\nimport UIKit\n/' App/reset.swift
printf '\n@main struct Start { static func main() { ReproApp.main() } }\n' >> App/main.swift
mv App/main.swift App/App.swift
brew install xcodegen >/dev/null
xcodegen generate
DEVICE=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; print([x["udid"] for k,v in sorted(d.items()) if "iOS-26" in k for x in v if x["name"].startswith("iPhone")][0])')
xcrun simctl boot "$DEVICE"
xcrun simctl bootstatus "$DEVICE" -b
status=0
xcodebuild -project Repro.xcodeproj -scheme Repro -destination "id=$DEVICE" -derivedDataPath /tmp/dd CODE_SIGNING_ALLOWED=NO test > out/test.log 2>&1 || status=$?
grep -E "error:|XCTAssert|Test Case|TEST (SUCCEEDED|FAILED)" out/test.log || tail -40 out/test.log
for f in /tmp/shots/*.png; do n=$(basename "$f" .png); sips -Z 600 -s format jpeg -s formatOptions 60 "$f" --out "out/$n.jpg" >/dev/null; done
echo "RESULT $status"
