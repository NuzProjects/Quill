## Update 1.4.3

**New:**
* Tweak Store (Sources tab, or Settings, Signing): add Cydia, Sileo or GitHub tweak sources, keep your tweaks saved, and inject one into an app in a tap. When an app updates, its tweaks are added again
* Discover: one page for the apps in all your sources, with New, Recently Updated, categories and a search that forgives a typo. Open it from Sources, or add it as its own tab in Settings, Navigator
* My iPhone (switch at the top of the Library): see the sideloaded apps actually installed and when each one really expires, delete them, and remove provisioning profiles nothing uses
* WireGuard support for idevice installs, JIT and My iPhone, now that LocalDevVPN is off the App Store (Settings → Installation Method → WireGuard)
* Built-in JIT (Settings → Built-in JIT): turn on JIT for emulators and other apps signed with an Apple ID or development certificate, without StikDebug
* Auto-Refresh (Settings → Installation) re-signs and reinstalls apps before they expire, and a Refresh Expiring Apps action does the same from Shortcuts
* App Data (Settings → Advanced): back up and restore the saves and files of your installed apps, and move them to a new phone
* Install on Another Device: hold a signed app in the Library to show a QR code that installs it over the same Wi-Fi
* Open in LiveContainer: long-press an app in the Library to run it in LiveContainer without installing it
* Weekly Summary (Settings → Notifications, off by default): what's expiring, which apps have updates and how your certificates are doing
* App Updates control for Control Center, the Lock Screen and the Action button (iOS 18)
* Delete Original After Installing (Settings → Installation, off by default) removes the imported IPA once the signed app is installed

**Changed:**
* Quill opens on Library instead of Sources
* Display Names and Identifiers look like the other Settings pages
* A "Liking it?" popup asks for a star on GitHub at a random moment, at most once a day for one week
* Faster launch, and large sources and big IPAs are quicker to open and import

**Fixes:**
* Control Center, Lock Screen and Action button controls now open Quill at the right place (iOS 18)
* Apple ID sign-in that keeps failing with "busy" (HTTP 503) now tries another sign-in helper server
* Apple ID sign-in only offers to revoke your certificates when Apple refuses a new one, not after a connection problem
* Signing with an Apple ID now says when Apple's profile doesn't include your device, instead of failing at install
* "Open in" and "Share to Quill" import apps again on iOS 27, and files ending in .IPA import too
* Deleting a certificate, or one arriving from iCloud, no longer changes which certificate is selected
* A source you remove and add back stays added when iCloud source sync is on
* Restoring a backup from another device no longer brings over that device's UDID, pairing file or install records
* Two downloads with the same file name no longer overwrite each other
* Auto-Refresh asks about updating Quill after the other apps are done, so the Refresh button isn't ignored
* Reset Certificates and Reset Sources no longer get undone by the next iCloud sync (that sync is turned off)
* Resetting certificates now signs out of Apple ID too
* Fixed crashes when viewing entitlements of a damaged app, exporting sources, or signing a malformed binary
* Security hardening for links, the install pages and backup files
* On iOS 27, large titles in Settings no longer vanish when you swipe back or show twice
* Dropdowns such as Older Versions and a certificate's devices no longer push the page down and spring back
