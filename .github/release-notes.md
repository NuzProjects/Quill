## Update 1.4.0

**New:**
* Update and Install: one tap downloads a source app's update, signs it with the same certificate, settings, icon and name, and installs it
* Install IPA from URL: a new Shortcuts action, and quill:///install/ links now sign and install. Share a link to an .ipa from Safari, Discord or any app and pick Quill
* Inspect App shows what's inside an app before you sign it and says whether it will run on this device
* Signing keeps an app's extensions (share sheets, widgets, Safari extensions) unless you sign with a free Apple ID. Advanced > App Extensions has a switch for each
* Share IPA, Sign with Quill, Control Center controls (iOS 18), Custom app icons, and Remember Icon and Name
* iCloud Sync for certificates and sources, and password-protected one-file backups
* iPad gets a sidebar and the same clean rows as iPhone; Library has List and Grid views
* Sources has Edit and Sort By, and app pages look like the App Store
* Settings is reorganized, and Default Signing Options and Installation Method have their own pages
* Signing, download and update progress show in a rounded capsule
* Quill warns before signing or installing if this device isn't in your certificate's provisioning profile
* Quill opens quill:// links. Older feather:// links still work

**Fixes:**
* Install failures explain what went wrong in plain words. Big apps such as Unbound no longer show a false install error
* Apple ID certificates show the real 7 days left
* Cancelling a signing now stops before the slow signing step
* Updating an unsigned app replaces the old copy instead of leaving a duplicate
* GitHub updates keep the custom icon you picked
* Many layout fixes in Library, Sources, Inspect App and the accent color picker
