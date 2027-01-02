## Update 1.4.6

**New:**
* **Developer Tools** (Settings → Advanced): live console, process monitor, crash reports, packet capture, location simulation, a file browser for apps and more. Needs a pairing file and a VPN
* **Sign several apps at once** from the Library, and **Duplicate App** to install a second copy
* **Pin sources** to keep them at the top
* **Keep the app extensions you want** on a free Apple ID, as far as your spare App IDs allow
* **Per-app signing presets**, saved and loaded for each app
* **Custom Plist and entitlements editor** and **Mach-O Inspector** when signing
* **Export Libraries** in Get Info
* Signing options: **Separate Keychain**, **Fix White Icon**, **Inject into Watch App** (watchOS libraries only) and **Strip Debug Symbols** (on by default)
* **Japanese and Lithuanian** (newer Quill screens stay in English) and a sidebar on iPhone Duo's inner display
* **Own Certificate** server type (experimental)

**Changed:**
* **Run in LiveContainer** (was Open in LiveContainer) explains what it does, offers to get LiveContainer and can queue several apps
* **Featured** sources show right away in Add Source
* **Sign Over** is now red, like Replace
* Better VoiceOver labels

**Fixed:**
* Injected tweaks crashing or not loading on iOS 26.4
* "Cannot find RSD adapter" staying until Quill was restarted
* **File Sharing** not showing the app's folder in Files
* Very large apps closing Quill during on-device install
* Source update notifications could stay quiet for hours after a check came up empty
