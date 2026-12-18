## Update 1.4.1 Beta 9

**Changed:**
* Quill now notices when it's running on a different device (a new phone or a restored backup) and forgets the old device's UDID instead of trusting it, so signing warnings reflect this device
* Apple ID signing registers this device's current UDID
* Install errors that mention "integrity" now explain the likely cause and fix
* New Certificate has an "Import Both Files at Once" button, so you can pick the certificate and provisioning file in one file picker
