## Update 1.4.1 Beta 9

**Changed:**
* Quill now notices when it's running on a different device (a new phone or a restored backup) and forgets the old device's UDID instead of trusting it, so signing warnings reflect this device
* Apple ID signing registers this device's current UDID
* Install errors that mention "integrity" now explain the likely cause and fix
* New Certificate has an "Import Both Files at Once" button, so you can pick the certificate and provisioning file in one file picker
* Signing, importing and downloading now show progress in a header at the top of the screen, like Feather's download header, instead of a bottom popup (Quill's own update keeps the popup)
