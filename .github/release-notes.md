## Update 1.4.0 Beta 4

**New:**
* Update and Install: one tap downloads a source app's update, signs it with the same certificate, settings, icon and name, and installs it. If that certificate was revoked or expired, Quill uses your selected one
* Install IPA from URL: a new Shortcuts action that downloads, signs and installs an app from a link, including install links
* Share to Quill: share a link to an .ipa from Safari, Discord, Messages or any app, pick Quill, and it installs after you confirm
* Inspect App now says whether an app will run on this device, and flags injected tweaks and libraries that are missing from the app
* Password-protected backups: a backup can be one encrypted file that only restores with your password. Backups without apps now include your custom app icons
* iCloud Sync for sources: sources you add or remove show up the same on your other devices. Turn it on in Settings > iCloud Sync

**Fixes:**
* Install failures now explain what went wrong and how to fix it, instead of showing raw error text
* GitHub updates keep the custom icon you picked for the app
* Updating an unsigned app replaces the old copy instead of leaving a duplicate with an update badge
* quill:///install/ links now sign and install the app instead of only downloading it
