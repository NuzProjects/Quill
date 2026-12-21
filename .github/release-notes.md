## Update 1.4.1

**New:**
* Signing, importing and downloading show progress in a header at the top of the screen
* Settings is flatter: more pages are reachable straight from the main screen
* Source app pages have an App Permissions card in plain English, the app list sorts like the Library, and an app's Info page shows which source it came from
* New Certificate has Import Both Files at Once
* Quill notices when it's on a new device and uses that device's UDID

**Changed:**
* Library rows have one swipe action on each side; the rest are in the long-press menu, and swiping no longer deletes in one go
* Switching tabs brings each page back to the top of its first page
* Empty Library, Sources and Certificates screens now show on iOS 16 too

**Fixes:**
* Semi Local installs on cellular no longer give iOS the cellular address, which could leave the install stuck on Ready
* Signing failures caused by the certificate suggest choosing another one, and "integrity" install errors explain the likely cause

**Removed:**
* Live Activities on the Lock Screen and in the Dynamic Island. They looked wrong and could get stuck; they may return later
