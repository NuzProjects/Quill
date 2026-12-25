#!/bin/bash
# Temporary: does the Library / My iPhone switch scroll with the page? Setup is shared with ui-screenshots.sh.
here="$(dirname "$0")"
sed -n '1,/^xcrun simctl launch "\$UDID" "\$BUNDLE"$/p' "$here/ui-screenshots.sh" > "$here/.switch-run.sh"
cat >> "$here/.switch-run.sh" <<'STEPS'
wait_for "Sources"
sleep 3
tap "Not Now"
import_sample_apps
swipe_up() { axe swipe --start-x 200 --start-y 650 --end-x 200 --end-y 300 --udid "$UDID" >/dev/null 2>&1 || echo "Swipe failed"; sleep 2; }
run() {
	xcrun simctl terminate "$UDID" "$BUNDLE" || true
	xcrun simctl spawn "$UDID" defaults write "$PREFS" Quill.libraryLayout -string "$1"
	xcrun simctl launch "$UDID" "$BUNDLE"
	wait_for "Sources"; sleep 2
	tap "Not Now" >/dev/null
	tap "Library"; shot "$1-$2-library-top"
	swipe_up; shot "$1-$2-library-scrolled"
	xcrun simctl terminate "$UDID" "$BUNDLE" || true
	xcrun simctl launch "$UDID" "$BUNDLE"
	wait_for "Sources"; sleep 2
	tap "Library"; tap "My iPhone"; shot "$1-$2-phone-top"
	swipe_up; shot "$1-$2-phone-scrolled"
}
run list normal
run grid normal
# Large text makes the pages long enough to stay scrolled.
xcrun simctl ui "$UDID" content_size accessibility-extra-extra-large
run list large
run grid large
xcrun simctl shutdown "$UDID" || true
STEPS
bash "$here/.switch-run.sh" "$@"
