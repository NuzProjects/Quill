# Changelog

All notable changes to Quill. Each version links to its release, where you can download it.

Versions 1.3.5 and earlier were released under the Feather name.

## Unreleased

## [1.4.6](https://github.com/NuzProjects/Quill/releases/tag/v1.4.6) - 2027-01-02

### New
- **Developer Tools** (Settings → Advanced): live console, process monitor, crash reports, packet capture, location simulation, a file browser for apps and more. Needs a pairing file and a VPN
- **Sign several apps at once** from the Library, and **Duplicate App** to install a second copy
- **Pin sources** to keep them at the top
- **Keep the app extensions you want** on a free Apple ID, as far as your spare App IDs allow
- **Per-app signing presets**, saved and loaded for each app
- **Custom Plist and entitlements editor** and **Mach-O Inspector** when signing
- **Export Libraries** in Get Info
- Signing options: **Separate Keychain**, **Fix White Icon**, **Inject into Watch App** (watchOS libraries only) and **Strip Debug Symbols** (on by default)
- **Japanese and Lithuanian** (newer Quill screens stay in English) and a sidebar on iPhone Duo's inner display
- **Own Certificate** server type (experimental)

### Changed
- **Run in LiveContainer** (was Open in LiveContainer) explains what it does, offers to get LiveContainer and can queue several apps
- **Featured** sources show right away in Add Source
- **Sign Over** is now red, like Replace
- Better VoiceOver labels

### Fixed
- Injected tweaks crashing or not loading on iOS 26.4
- "Cannot find RSD adapter" staying until Quill was restarted
- **File Sharing** not showing the app's folder in Files
- Very large apps closing Quill during on-device install
- Source update notifications could stay quiet for hours after a check came up empty

## [1.4.6 Beta 6](https://github.com/NuzProjects/Quill/releases/tag/v1.4.6-beta6) - 2027-01-02

### New
- **Pin sources** to keep them at the top of the list
- **Sign several apps at once**: select them in the Library and tap the signature button
- **Export Libraries** (Get Info) saves or shares the dylibs and frameworks inside an app
- **Separate Keychain** signing option, so other apps signed with the same certificate can't read an app's saved logins
- **Duplicate App** (press and hold an app) signs a second copy that installs next to the first
- **Fix White Icon** signing option, for apps whose icon comes out blank
- **Inject into Watch App** signing option, for libraries built for watchOS
- **Japanese and Lithuanian**, using Feather's translations. Newer Quill screens stay in English
- The sidebar layout on iPhone Duo's inner display
- **Own Certificate** server type (experimental): Quill makes the install server's certificate on this device, and you trust it once

### Changed
- **Featured** sources in Add Source show right away. Quill saves them and loads them in the background, then updates them when you open the sheet
- **Sign Over** is now a red button, like Replace
- VoiceOver now says what icon buttons, install pills, app tiles, selections and download rings are and do

### Fixed
- Installing a very large app over the on-device connection could close Quill, because the whole file was loaded into memory
- Injected tweaks and libraries were signed as if they were apps, which iOS 26.4 rejects: the app closed on launch or the tweak didn't load
- After one failed connection, installs kept showing "Cannot find RSD adapter" until you restarted Quill
- The **File Sharing** signing option now makes the app's folder show up in Files

## [1.4.6 Beta 5](https://github.com/NuzProjects/Quill/releases/tag/v1.4.6-beta5) - 2027-01-01

### Changed
- **Run in LiveContainer** (was Open in LiveContainer) now explains what it does and what won't work the first time, and offers **Get LiveContainer** if it isn't installed. Choosing several apps queues them, and each starts when you come back to Quill
- **Developer Tools** is tidier: shorter names, four groups, and a screen for each tool that works the same way. Launching a test runner is now part of Launch App, and crash reports open like folders

### Fixed
- **Location** and **Network & Temperature** ended the moment they started, because Quill closed the connection that keeps them on. They now last until you stop them or close Quill
- **Screenshots** used a service that iOS 17 removed
- **Live Console** could freeze Quill on a busy device, and a filter lost its matches as other lines came in
- **Packet Capture** files were marked as the wrong type, so Wireshark couldn't read them properly
- **Crash Reports** listed folders as reports that couldn't be opened
- **App Files** showed every folder as a file when there were more than 60 items, and couldn't open apps that only share their documents
- **Sysdiagnose** gave up after three minutes and could save a cut-off file. It now shows its progress
- **Launch App** cleared your arguments while you typed an app's ID
- A dropped connection no longer deletes the downloaded developer disk image
- Closing a process checks it's still the same one, and turning on Developer Mode asks before it restarts your device

## [1.4.6 Beta 4](https://github.com/NuzProjects/Quill/releases/tag/v1.4.6-beta4) - 2026-12-30

### Changed
- **Preloaded numbers (animation kept)**: `NBRollingText` starts preloaded with the real value instead of `0` on appear, keeping the rolling/blur transition when values actually change (all `View+numericRoll`, `CertificateValidityRing`, `LibraryView`, and `UpdatesView` animations kept)
- **Developer Tools caching**: added `DevToolsCache` (persisting apps, condition profiles, diagnostics, and location coordinates in `UserDefaults`) and cached disk image mount state in `DevDiskImageCoordinator`

### Fixed
- **Developer Tools freezes**: moved blocking socket/interface checks (`isTunnelUp`, `isVPNOn`) off the main thread in `VPNConnector` and `DevTunnelRunner.prepare()`, and tightened timeouts to 12s
- **Glitchy buttons**: added per-action inline spinners across Developer Tools views, added `Connecting…` state to Live Console and Packet Capture to prevent overlapping streams, and kept Process Monitor scrollable while sending signals

## [1.4.6 Beta 3](https://github.com/NuzProjects/Quill/releases/tag/v1.4.6-beta3) - 2026-12-30

### Changed
- **Developer Tools UI**: removed the duplicate Setup section (uses `Settings → Installation → Setup` and mounts the developer disk image automatically when needed) and switched tool rows to native Apple-style `Label` icons matching Settings
- **Developer Tools stability**: added `idevice_set_global_timeout(12)` and `_OnceContinuation` timeout gates, fast-failed when no VPN is active, capped Live Console at 300 entries without per-row text selection while streaming, removed the 20s timeout on active Packet Capture, and skipped per-file `files.info()` round-trips in Container Browser folders over 60 items

## [1.4.6 Beta 2](https://github.com/NuzProjects/Quill/releases/tag/v1.4.6-beta2) - 2026-12-30

### Changed
- **Developer Tools UI** now matches Quill's Setup, App Data, and JIT screens (`Setup` status rows with pairing sheet and `DeviceVPNButton`, `QuillEmptyState` empty/error screens, `.nbReadableWidth()`, consistent alerts and confirmation dialogs)
- **Developer Tools stability**: serialized Developer Disk Image mount coordinator, batched Live Console (`os_trace_relay`) updates, safer C-string marshaling, proper error propagation for streaming/capture operations, cleaner Battery/MobileGestalt formatting, double-tap guards, and `PairingHealth` recovery

### Fixed
- **Source notifications**: prevented the 3-hour cooldown from locking out future checks when `UpdateManager.checkForUpdates` returned empty (busy/offline), deferred saving `SourceNews` seen state until notification delivery succeeds, ran source checks concurrently with GitHub and revocation checks in `BGAppRefreshTask`, rescheduled refresh on entering background, and added `DevLog` diagnostics

## [1.4.6 Beta 1](https://github.com/NuzProjects/Quill/releases/tag/v1.4.6-beta1) - 2026-12-29

### New
- **Developer Tools** (`Settings → Advanced → Developer Tools`): Launch XCUITest Runner, Launch with Args & Env, Live Console (`os_trace_relay`), Process & Energy Monitor, Crash Reports & Sysdiagnose, Packet Capture (`.pcap`), Location Simulation, Network & Thermal Conditions, Diagnostics & Screenshot, AMFI Developer Mode actions, and Container File Browser (with delete/rename)
- **Selective extension provisioning on free Apple IDs**: keep individual `.appex` bundles when you have spare App IDs, view weekly App ID usage, and list registered App IDs directly in App Extensions
- **Custom Plist & Entitlements editor** and **Mach-O Inspector** under `Signing → Advanced → Modify`
- **Per-app signing presets**: save and auto-load full signing options per bundle ID

### Changed
- `SigningHandler._modifyPluginIdentifiers` now rewrites `.xctest` bundles alongside `.app` and `.appex`
- Signing strips `*.dSYM` and `*.bcsymbolmap` bundles (including inside `PlugIns/`) by default, controlled by a new `Strip Debug Symbols (.dSYM)` toggle under `Properties → Removal`
- Zsign patch updates `application-identifier` for nested bundles that carry their own `embedded.mobileprovision`

## [1.4.5](https://github.com/NuzProjects/Quill/releases/tag/v1.4.5) - 2026-12-28

### New
- Pair without a computer (iOS 27 and later): Quill makes the pairing file on your iPhone, from My iPhone, Settings → Installation Method or Built-in JIT
- Setup (the first row under Settings → Installation) shows what's done and what's left: your certificate, pairing, VPN and notifications
- The Library warns when an installed app (or Quill) stops opening within 3 days, with a button to re-sign and install it
- Pair Again reminder: changing your passcode breaks Quill's pairing, and Quill now notices and offers to fix it

### Changed
- Set Up WireGuard is one centered screen with three short steps
- My iPhone is tidier, says right away when the VPN is off, and loads by itself once it connects
- Swipe to delete on My iPhone works like the Library's
- Cleaner New Certificate and Apple ID screens

### Removed
- Weekly Summary, the Sunday notification

### Fixed
- Apple ID sign-in said your account information was wrong even when it was right (-20970)
- Apple ID sign-in no longer spins forever on a slow helper server, and retries if Apple refuses a setup
- The X on My iPhone → Set Up WireGuard now closes the screen
- An idevice install that failed because the VPN was off no longer makes every later one fail until Quill is reopened

## [1.4.5 Beta 7](https://github.com/NuzProjects/Quill/releases/tag/v1.4.5-beta7) - 2026-12-28

### Removed
- The Turn Off button on the Set Up WireGuard screen

### Changed
- My iPhone says to turn on your VPN straight away when none is on, with no spinner first

### Fixed
- Apple ID sign-in said the account information was wrong (-20970) even when it was right. Apple now turns down sign-ins that don't name the app they come from, so Quill's do. This hasn't been tested against Apple yet

## [1.4.5 Beta 6](https://github.com/NuzProjects/Quill/releases/tag/v1.4.5-beta6) - 2026-12-27

### Changed
- The pairing choices in Setup open from their row, and the VPN step ticks whenever your VPN is on
- Off Wi-Fi, My iPhone now says it may need Wi-Fi instead of only pointing at the VPN
- Swipe to delete on My iPhone works like the Library's, and the "Swipe an app to delete it" line is gone
- Cleaner New Certificate and Apple ID screens

### Fixed
- The rows in Setup now match, and it can see that the VPN is on over cellular
- Apple ID sign-in gives up on a slow helper server instead of spinning, and retries with a new setup if Apple refuses one. This hasn't been tested against Apple yet

## [1.4.5 Beta 5](https://github.com/NuzProjects/Quill/releases/tag/v1.4.5-beta5) - 2026-12-27

### Changed
- My iPhone says right away when the VPN is off, and loads by itself once it connects
- My iPhone is tidier: shorter text, one main button, app rows show just the version

### Fixed
- My iPhone's buttons no longer stay greyed out while it reconnects after you close the pairing screen
- Open Settings on the pairing screen opened the Apps list. It now opens the first page of Settings, with Privacy & Security one tap away

## [1.4.5 Beta 4](https://github.com/NuzProjects/Quill/releases/tag/v1.4.5-beta4) - 2026-12-27

### Changed
- Setup is now the first row under Settings → Installation
- The tip about keeping WireGuard on moved off the Set Up WireGuard screen to Settings → Installation Method, under WireGuard
- Pairing without a computer asks for Wi-Fi again. Trying it without Wi-Fi in Beta 3 didn't work: Settings didn't show Quill
- The pairing screen slides from step to step when you tap Start Pairing, instead of switching instantly
- My iPhone's loading spinner is now in the middle of the screen
- When My iPhone can't be read, it now says the VPN (WireGuard) might be turned off

## [1.4.5 Beta 3](https://github.com/NuzProjects/Quill/releases/tag/v1.4.5-beta3) - 2026-12-27

### New
- Setup (Settings) shows what's done and what's left in one place: your certificate, pairing, VPN and notifications
- The Library warns when an installed app (or Quill) stops opening within 3 days, even if its certificate is still fine, with a button to re-sign and install it
- Pair again reminder: changing your passcode breaks Quill's pairing. Quill now notices when it opens, or when an idevice install, My iPhone, Built-in JIT or App Data can't connect because of it, and offers Pair Again

### Changed
- Experimental: pairing without a computer no longer stops when you're off Wi-Fi. Quill tries over Personal Hotspot or cellular, but iOS may refuse
- Set Up WireGuard is now one centered screen with three short steps, matching the pairing screen

## [1.4.5 Beta 2](https://github.com/NuzProjects/Quill/releases/tag/v1.4.5-beta2) - 2026-12-27

### Removed
- Weekly Summary, the Sunday notification (Settings → Notifications)

### Changed
- On iOS 27 and later, the My iPhone setup no longer shows an Import Pairing File link under Pair This iPhone. Importing a file is still in Settings → Installation Method

## [1.4.5 Beta 1](https://github.com/NuzProjects/Quill/releases/tag/v1.4.5-beta1) - 2026-12-27

### New
- Pair without a computer (iOS 27 and later): Quill makes the pairing file on your iPhone, from My iPhone, Settings → Installation Method or Built-in JIT

### Fixed
- The X on My iPhone → Set Up WireGuard now closes the screen
- An idevice install that failed because the VPN was off no longer makes every later one fail until Quill is reopened

## [1.4.4](https://github.com/NuzProjects/Quill/releases/tag/v1.4.4) - 2026-12-26

### New
- Source Updates (Settings → Notifications, off by default) notifies you when any added source lists a new app or version
- Tapping Identifier while signing opens a sheet where you can use the certificate's identifier or the app's original one in a tap

### Changed
- Name and Version on the signing screen open in the same sheet as Identifier, with a one-tap Original row
- The pairing file setup on My iPhone is one simple screen: what you need, one main button, and the VPN button under it
- From Your Seller opens as a half-height sheet with a cleaner seller list, a loading bar on the seller's page and a back button to the list
- The Get button keeps its size while it turns into a spinner, a progress ring and a checkmark
- GitHub files spin inside their own Get button, so the list no longer jumps during a download
- Release lists and source app lists fade in, and the progress bar at the top slides the tabs down smoothly
- The QR code on Install on Another Device now fades under the top bar

## [1.4.4 Beta 3](https://github.com/NuzProjects/Quill/releases/tag/v1.4.4-beta3) - 2026-12-26

### Changed
- The Get button keeps its size while it turns into a spinner, a progress ring and a checkmark
- GitHub files spin inside their own Get button, so the list no longer jumps during a download
- Release lists and source app lists fade in, and the progress bar at the top slides the tabs down smoothly

## [1.4.4 Beta 2](https://github.com/NuzProjects/Quill/releases/tag/v1.4.4-beta2) - 2026-12-26

### Changed
- Name and Version on the signing screen open in the same sheet as Identifier, with a one-tap Original row
- The pairing file setup on My iPhone is one simple screen: what you need, one main button, and the VPN button under it
- From Your Seller opens as a half-height sheet with a cleaner seller list, a loading bar on the seller's page and a back button to the list

## [1.4.4 Beta 1](https://github.com/NuzProjects/Quill/releases/tag/v1.4.4-beta1) - 2026-12-26

### New
- Source Updates (Settings → Notifications, off by default) notifies you when any added source lists a new app or version
- Tapping Identifier while signing opens a sheet where you can use the certificate's identifier or the app's original one in a tap

### Changed
- The Import Pairing File button on My iPhone is now a filled button in your accent color
- The QR code on Install on Another Device now fades under the top bar

## [1.4.3](https://github.com/NuzProjects/Quill/releases/tag/v1.4.3) - 2026-12-26

### New
- Tweak Store (Sources tab, or Settings, Signing): add Cydia, Sileo or GitHub tweak sources, keep your tweaks saved, and inject one into an app in a tap. When an app updates, its tweaks are added again
- Discover: one page for the apps in all your sources, with New, Recently Updated, categories and a search that forgives a typo. Open it from Sources, or add it as its own tab in Settings, Navigator
- My iPhone (switch at the top of the Library): see the sideloaded apps actually installed and when each one really expires, delete them, and remove provisioning profiles nothing uses
- WireGuard support for idevice installs, JIT and My iPhone, now that LocalDevVPN is off the App Store (Settings → Installation Method → WireGuard)
- Built-in JIT (Settings → Built-in JIT): turn on JIT for emulators and other apps signed with an Apple ID or development certificate, without StikDebug
- Auto-Refresh (Settings → Installation) re-signs and reinstalls apps before they expire, and a Refresh Expiring Apps action does the same from Shortcuts
- App Data (Settings → Advanced): back up and restore the saves and files of your installed apps, and move them to a new phone
- Install on Another Device: hold a signed app in the Library to show a QR code that installs it over the same Wi-Fi
- Open in LiveContainer: long-press an app in the Library to run it in LiveContainer without installing it
- Weekly Summary (Settings → Notifications, off by default): what's expiring, which apps have updates and how your certificates are doing
- App Updates control for Control Center, the Lock Screen and the Action button (iOS 18)
- Delete Original After Installing (Settings → Installation, off by default) removes the imported IPA once the signed app is installed

### Changed
- Quill opens on Library instead of Sources
- Display Names and Identifiers look like the other Settings pages
- A "Liking it?" popup asks for a star on GitHub at a random moment, at most once a day for one week
- Faster launch, and large sources and big IPAs are quicker to open and import

### Fixes
- Control Center, Lock Screen and Action button controls now open Quill at the right place (iOS 18)
- Apple ID sign-in that keeps failing with "busy" (HTTP 503) now tries another sign-in helper server
- Apple ID sign-in only offers to revoke your certificates when Apple refuses a new one, not after a connection problem
- Signing with an Apple ID now says when Apple's profile doesn't include your device, instead of failing at install
- "Open in" and "Share to Quill" import apps again on iOS 27, and files ending in .IPA import too
- Deleting a certificate, or one arriving from iCloud, no longer changes which certificate is selected
- A source you remove and add back stays added when iCloud source sync is on
- Restoring a backup from another device no longer brings over that device's UDID, pairing file or install records
- Two downloads with the same file name no longer overwrite each other
- Auto-Refresh asks about updating Quill after the other apps are done, so the Refresh button isn't ignored
- Reset Certificates and Reset Sources no longer get undone by the next iCloud sync (that sync is turned off)
- Resetting certificates now signs out of Apple ID too
- Fixed crashes when viewing entitlements of a damaged app, exporting sources, or signing a malformed binary
- Security hardening for links, the install pages and backup files
- On iOS 27, large titles in Settings no longer vanish when you swipe back or show twice
- Dropdowns such as Older Versions and a certificate's devices no longer push the page down and spring back

## 1.4.3 Beta 7 (pre-release) - 2026-12-26

### Changed
- The blur behind the Library / My iPhone switch now runs on from the top bar, and the extra glass behind the switch is gone
- Tabs now change at once, without the fade

### Fixed
- The Edit button no longer turns huge when you switch tabs
- A page you left could fail to open again after switching tabs (a bug in 1.4.3 Beta 6)

## 1.4.3 Beta 6 (pre-release) - 2026-12-25

### Changed
- Quill opens on Library instead of Sources
- The Library / My iPhone switch has Liquid Glass behind it on iOS 26, with a blur at the top once you scroll
- The "Liking it?" popup's button just says Star
- The loading indicator on Add from GitHub is centered

### Fixed
- Library and My iPhone no longer shake while you scroll: the switch is now a standard pinned header
- A fix for the oversized Edit button that could flash when you come back to a tab
- Dropdowns such as Older Versions and a certificate's devices no longer push the page down and spring back

## 1.4.3 Beta 5 (pre-release) - 2026-12-25

### New
- WireGuard support for idevice installs, JIT and My iPhone, now that LocalDevVPN is off the App Store (Settings → Installation Method → WireGuard)
- A "Liking it?" popup that asks for a star on GitHub at a random moment, at most once a day for one week

### Fixed
- The Library / My iPhone switch stays under the search field as you scroll down, where it used to stop behind it and show through, and still moves with it when you pull down
- The bottom of the screen no longer shows a hard line while switching tabs

## 1.4.3 Beta 4 (pre-release) - 2026-12-24

### Changed
- Display Names and Identifiers look like the other Settings pages, with a Rules section, an Add a Rule row and the how-to as the footer
- Switching between Library and My iPhone quickly fades the old screen out and the new one in

## 1.4.3 Beta 3 (pre-release) - 2026-12-24

### Changed
- The Library / My iPhone switch scrolls with the list like the search field and title, and switching fades the content in place instead of sliding it sideways

### Fixed
- On iOS 27, pages inside Settings no longer show their large title twice
- iCloud Sync has the same large title as the other Settings pages

## 1.4.3 Beta 2 (pre-release) - 2026-12-24

### Changed
- The Library / My iPhone switch has side margins like the search field, slides between the two, and the screen underneath animates with it

### Fixed
- On iOS 27, a page's large title no longer vanishes when you start swiping back from it

## 1.4.3 Beta 1 (pre-release) - 2026-12-24

### New
- Tweak Store (Sources tab, or Settings, Signing): add Cydia, Sileo or GitHub tweak sources, keep your tweaks saved, and inject one into an app in a tap. When an app updates, its tweaks are added again
- Discover: one page for the apps in all your sources, with New, Recently Updated and categories, and a search that looks through names, developers, bundle IDs and descriptions and forgives a typo. Open it from Sources, or add it as its own tab in Settings, Navigator
- My iPhone (switch at the top of the Library): see the sideloaded apps actually installed, when each one really expires, delete them, and remove provisioning profiles nothing uses. Needs a pairing file, LocalDevVPN and iOS 17.4 or later
- App Data (Settings → Advanced): back up and restore the saves and files of your installed apps, and move them to a new phone. Apps signed with an Apple ID or development certificate back up documents and settings; other apps only if signed with iTunes File Sharing on. Needs a pairing file and LocalDevVPN
- Weekly Summary (Settings → Notifications, off by default): one notification on Sunday mornings with what's expiring, which apps have updates and how your certificates are doing
- App Updates control for Control Center, the Lock Screen and the Action button: opens your Library and checks your apps for updates (iOS 18)
- Open in LiveContainer: long-press an app in the Library to send it to LiveContainer, which runs it without installing it. LiveContainer must be installed, and needs a development certificate
- Install on Another Device: hold a signed app in the Library to show a QR code that a friend's iPhone or your iPad can scan to install it over the same Wi-Fi. Nothing is uploaded, and the certificate has to cover that device
- Delete Original After Installing (Settings → Installation, off by default): once a signed app is installed, Quill removes the imported IPA it was signed from and keeps the signed copy
- Built-in JIT (Settings → Built-in JIT): turn on JIT for emulators and other apps signed with an Apple ID or development certificate, without StikDebug. Needs a pairing file and LocalDevVPN; on iOS 26 and later the app has to support it
- Auto-Refresh (Settings, Installation) re-signs and reinstalls apps before they expire. With the idevice method and LocalDevVPN connected it needs no tap; with the Server method Quill reminds you and refreshes when you open it
- A Refresh Expiring Apps action for Shortcuts, to run as a daily automation

### Changed
- Faster launch, and large sources and big IPAs are quicker to open and import

### Fixes
- Control Center, Lock Screen and Action button controls now open Quill at the right place (iOS 18)
- Apple ID sign-in that keeps failing with "busy" (HTTP 503) now tries another sign-in helper server
- Apple ID sign-in only offers to revoke your certificates when Apple refuses a new one, not after a connection problem
- Signing with an Apple ID now says when Apple's profile doesn't include your device, instead of failing at install
- "Open in" and "Share to Quill" import apps again on iOS 27, and files ending in .IPA import too
- Deleting a certificate, or one arriving from iCloud, no longer changes which certificate is selected
- A source you remove and add back stays added when iCloud source sync is on
- Restoring a backup from another device no longer brings over that device's UDID, pairing file or install records
- Two downloads with the same file name no longer overwrite each other
- Auto-Refresh asks about updating Quill after the other apps are done, so the Refresh button isn't ignored
- Reset Certificates and Reset Sources no longer get undone by the next iCloud sync (that sync is turned off)
- Resetting certificates now signs out of Apple ID too
- Fixed crashes when viewing entitlements of a damaged app, exporting sources, or signing a malformed binary
- Security hardening for links, the install pages and backup files

## [1.4.2](https://github.com/NuzProjects/Quill/releases/tag/v1.4.2) - 2026-12-23

### New
- Import from a Seller: open your certificate order page inside Quill, download your files, and Quill adds the certificate. KravaSign and DxSign are listed, and you can type any other seller's address
- The Library warns when a certificate is revoked, expired or about to expire, and re-signs the affected apps in one tap
- An arrow beside Get on a source app page lists older versions, and Version History has a Get button on each one
- Apple ID certificates show how many of your 10 weekly App IDs are used, and Get Info shows when the next one frees up
- The first time an install fails, a short checklist covers VPN, certificate and Developer Mode. It only shows once
- Shake your iPhone after deleting apps in the Library to bring them back
- Share Quill in Settings sends a link to the website

### Changed
- Icons now match Apple's usual outline style, and Share IPA, Export, Copy and Open use Apple's standard symbols
- Signing warns when Remove Provisioning is on, which usually makes iOS refuse the app with an integrity error
- Import Both Files at Once is gone from New Certificate. Import the certificate and provisioning files one at a time

### Fixes
- The What's New screen stays left-aligned when its text is short

## 1.4.2 Beta 4 (pre-release) - 2026-12-22

### Fixed
- The What's New screen stays left-aligned when its text is short

## 1.4.2 Beta 3 (pre-release) - 2026-12-22

### Changed
- Icons now match Apple's usual outline style, and Share IPA, Export, Copy and Open use Apple's standard symbols

## 1.4.2 Beta 2 (pre-release) - 2026-12-22

### New
- Import from a Seller: open your certificate order page inside Quill, download your files, and Quill adds the certificate. KravaSign and DxSign are listed, and you can type any other seller's address
- Apple ID certificates show how many of your 10 weekly App IDs are used, and Get Info shows when the next one frees up
- Share Quill in Settings sends a link to the website

### Changed
- Import Both Files at Once is gone from New Certificate. Import the certificate and provisioning files one at a time

## 1.4.2 Beta 1 (pre-release) - 2026-12-21

### New
- The Library warns when a certificate is revoked, expired or about to expire, and re-signs the affected apps in one tap
- An arrow beside Get on a source app page lists older versions, and Version History has a Get button on each one
- The first time an install fails, a short checklist covers VPN, certificate and Developer Mode. It only shows once
- Shake your iPhone after deleting apps in the Library to bring them back

### Changed
- Signing now warns when Remove Provisioning is on, which leaves out the provisioning profile and usually makes iOS refuse the app with an integrity error

## [1.4.1](https://github.com/NuzProjects/Quill/releases/tag/v1.4.1) - 2026-12-21

### New
- Signing, importing and downloading show progress in a header at the top of the screen
- Settings is flatter: more pages are reachable straight from the main screen
- Source app pages have an App Permissions card in plain English, the app list sorts like the Library, and an app's Info page shows which source it came from
- New Certificate has Import Both Files at Once
- Quill notices when it's on a new device and uses that device's UDID

### Changed
- Library rows have one swipe action on each side; the rest are in the long-press menu, and swiping no longer deletes in one go
- Switching tabs brings each page back to the top of its first page
- Empty Library, Sources and Certificates screens now show on iOS 16 too

### Fixes
- Semi Local installs on cellular no longer give iOS the cellular address, which could leave the install stuck on Ready
- Signing failures caused by the certificate suggest choosing another one, and "integrity" install errors explain the likely cause

### Removed
- Live Activities on the Lock Screen and in the Dynamic Island. They looked wrong and could get stuck; they may return later

## 1.4.1 Beta 10 (pre-release) - 2026-12-21

### Changed
- The errors-only and share buttons on a log screen are outline icons, and the triangle now fills only while errors-only is on

### Fixed
- Semi Local installs on cellular no longer give iOS the cellular address to download the app from, which could leave the install stuck on Ready

## 1.4.1 Beta 9 (pre-release) - 2026-12-18

### Changed
- Quill now notices when it's running on a different device (a new phone or a restored backup) and forgets the old device's UDID instead of trusting it, so signing warnings reflect this device
- Apple ID signing registers this device's current UDID
- Install errors that mention "integrity" now explain the likely cause and fix
- Signing, importing and downloading now show progress in a header at the top of the screen, like Feather's download header, instead of a bottom popup (Quill's own update keeps the popup)
- New Certificate has an "Import Both Files at Once" button, so you can pick the certificate and provisioning file in one file picker

## 1.4.1 Beta 8 (pre-release) - 2026-12-15

### Changed
- Empty Library, Sources and Certificates screens now show on iOS 16 too, instead of a blank page
- Library rows have one swipe action on each side: Install (or Sign) on the left, and Delete, Info and Update on the right. Re-sign, Export and Share IPA are in the long-press menu, and swiping right no longer deletes in one go
- When signing fails because of the certificate, the failure sheet suggests choosing another certificate

## 1.4.1 Beta 7 (pre-release) - 2026-12-15

### Changed
- Source app page: the banner is back at the top, Description comes before What's New, and permissions are shown as an App Permissions card in plain English
- The share icon on the source app page is an outline instead of filled

## 1.4.1 Beta 6 (pre-release) - 2026-12-15

### Changed
- The source app page looks like the App Store: larger icon and title, a solid Get button in normal case, no banner, and an outline share icon in the nav bar

### Removed
- Select All / Deselect All when editing the Library

## 1.4.1 Beta 5 (pre-release) - 2026-12-15

### Added
- Select All / Deselect All button when editing the Library
- The app's Info page shows which source it came from

### Changed
- A source's app list sorts like the Library and Sources pages (Default, Name, Newest, Oldest), with no side index letters or section headers
- The page opened from All Repositories is titled All Repositories

## 1.4.1 Beta 4 (pre-release) - 2026-12-14

### Changed
- Switching tabs now brings each page back at the top of its first page instead of where you left off
- Signing, importing, downloading and Quill updating or reinstalling itself now use the same popup as installing, with the same icon size and ring, and no Cancel button

### Removed
- Settings search

## 1.4.1 Beta 3 (pre-release) - 2026-12-14

### Added
- Search in Settings: finds pages by name, related words and typos, using on-device language models

### Changed
- Expand arrows are grey and expanded rows no longer show a black background
- iCloud Sync rows animate in smoothly
- Display Names and Identifiers explain how they work and show an empty state

## 1.4.1 Beta 2 (pre-release) - 2026-12-14

### Changed
- Signing, importing and downloading now show the same popup as installing, with the app icon filling in as a pie, instead of the rounded capsule

## 1.4.1 Beta 1 (pre-release) - 2026-12-14

### Changed
- Settings is flatter: Certificates, iCloud Sync, App Icon, Navigator, Default Signing Options, Display Names, Identifiers and Installation Method are now rows on the main Settings page instead of sub-pages inside other pages
- Signing, importing and downloading now show the same popup as installing, with the app icon filling in as a pie, instead of the rounded capsule
- Removed the string menu button from Default Signing Options
- Open Files moved from the main Settings page into Data

## [1.4.0](https://github.com/NuzProjects/Quill/releases/tag/v1.4.0) - 2026-12-14

### New
- Update and Install: one tap downloads a source app's update, signs it with the same certificate, settings, icon and name, and installs it
- Install IPA from URL: a new Shortcuts action, and quill:///install/ links now sign and install. Share a link to an .ipa from Safari, Discord or any app and pick Quill
- Inspect App shows what's inside an app before you sign it and says whether it will run on this device
- Signing keeps an app's extensions (share sheets, widgets, Safari extensions) unless you sign with a free Apple ID. Advanced > App Extensions has a switch for each
- Share IPA, Sign with Quill, Control Center controls (iOS 18), Custom app icons, and Remember Icon and Name
- iCloud Sync for certificates and sources, and password-protected one-file backups
- iPad gets a sidebar and the same clean rows as iPhone; Library has List and Grid views
- Sources has Edit and Sort By, and app pages look like the App Store
- Settings is reorganized, and Default Signing Options and Installation Method have their own pages
- Signing, download and update progress show in a rounded capsule
- Quill warns before signing or installing if this device isn't in your certificate's provisioning profile
- Auto-VPN Connection (Settings → Installation Method, idevice): before an idevice install, Quill checks the LocalDevVPN tunnel and, if it's down, opens LocalDevVPN to connect and returns to finish the install.
- Quill opens quill:// links. Older feather:// links still work

### Fixes
- Install failures explain what went wrong in plain words. Big apps such as Unbound no longer show a false install error
- Apple ID certificates show the real 7 days left
- Cancelling a signing now stops before the slow signing step
- Updating an unsigned app replaces the old copy instead of leaving a duplicate
- GitHub updates keep the custom icon you picked
- Many layout fixes in Library, Sources, Inspect App and the accent color picker

## 1.4.0 Beta 9 (pre-release) - 2026-12-14

### New
- Signing & Installation is split up: Default Signing Options and Installation Method now have their own pages
- Edit in Library and Sources shows an accent-colored Liquid Glass checkmark instead of "Done"

### Fixes
- The accent color picker in Appearance now blends with its section
- Removed the wrench (Make a Source) button from Sources

## 1.4.0 Beta 8 (pre-release) - 2026-12-13

### New
- Settings is reorganized into Certificates, Signing & Installation, Data and Appearance
- Signing keeps an app's extensions (share sheets, widgets, Safari extensions) unless you sign with a free Apple ID, which can't sign them. Advanced > App Extensions lists them with a switch for each, so you can still remove any you don't want
- Sources has an Edit button to select and delete several sources, and a Sort By menu (Name, Newest First, Oldest First)
- Signing, download and update progress now show in a rounded capsule with no timer or percent

### Fixes
- Library Edit no longer leaves an empty space to the left of the trash button

## 1.4.0 Beta 7 (pre-release) - 2026-12-13

### New
- The Modify arrow in Signing is grey, and the wrench in Sources opens Make a Source
- Sources and Library lists show a line only between rows, not above the first or below the last
- Settings is tidier: one Open Files menu, Developer Logs next to Report an Issue, and Backup & Transfer and Reset together under Advanced

### Fixes
- Copied IPA links are always offered with the Paste button. The Offer Copied IPA Links setting is gone
- Check Sources is removed from the Sources tools menu
- Cancelling a signing now stops before the slow signing step instead of finishing anyway

## 1.4.0 Beta 6 (pre-release) - 2026-12-12

### New
- Signing lists the app's extensions under Advanced > App Extensions and says whether your certificate keeps or removes them
- Tapping Name, Identifier or Version in Signing opens a small popup to edit it instead of a full page
- What's New shows a different icon for each change
- The Sources tools menu uses a single wrench icon, and the Modify rows in Signing are grey like the rest

### Fixes
- iCloud Sync no longer shows the Good to Know box
- Big apps such as Unbound no longer show a false install error when iOS cancels one of its overlapping downloads. Quill now waits to see whether the install really stopped, and the log shows what iOS asked for
- A failed install shows its error once instead of in two identical popups, and install failures like NIOCore.IOError are explained in plain words

## 1.4.0 Beta 5 (pre-release) - 2026-12-08

### New
- Quill warns you before signing removes an app's extensions, such as a Safari extension. A wildcard certificate keeps them
- Importing a link that isn't an IPA but is a source (Install IPA from URL, quill:///install/ links, Share to Quill) now adds it as a source instead of failing

- App pages in Sources now look like the App Store: large icon, bold name, developer, GET and share buttons, and an info strip with version, size, category and last update
- App page headers use the source's header image, and the blur is gone from headers and news cards
- The Sources tools menu uses a wrench and screwdriver icon instead of circled dots
- What's New lists only the changes in each beta and doesn't pop up after updating a beta. Open it from Settings > Updates

### Fixes
- Apple ID certificates showed about 270 days left. They now show the real 7 days from the provisioning profile, and update after each signing
- Inspect App no longer leaves a large empty gap at the bottom of the Compatibility card

## 1.4.0 Beta 4 (pre-release) - 2026-11-30

### New
- Update and Install: one tap downloads a source app's update, signs it with the same certificate, settings, icon and name, and installs it. If that certificate was revoked or expired, Quill uses your selected one
- Install IPA from URL: a new Shortcuts action, and quill:///install/ links now sign and install instead of only downloading
- Share a link to an .ipa, or an install link, from Safari, Discord or any app and pick Quill to install it
- Inspect App says whether the app will run on this device, and flags injected tweaks and libraries that are missing from the app
- Password-protected backups: backups can be one encrypted file that only restores with your password. Backups without apps now include custom app icons
- iCloud Sync for sources: sources you add or remove show up the same on your other devices

### Fixes
- Install failures explain what went wrong and how to fix it, instead of showing raw error text
- GitHub updates keep the custom icon you picked for the app
- Updating an unsigned app replaces the old copy instead of leaving a duplicate with an update badge

## [1.4.0 Beta 3](https://github.com/NuzProjects/Quill/releases/tag/v1.4.0-beta3-build182) (pre-release) - 2026-11-25

### New
- Inspect App: see what's inside an app before you sign it, including its permissions, frameworks, tweaks, extensions and size
- Share IPA: send a signed or unsigned app to someone from the Library's menu
- Sign with Quill: open an .ipa from Files, Safari or any app's share sheet and Quill imports it. Turn on Sign Right After Opening in Settings to go straight to signing
- Control Center controls (iOS 18): Import IPA, Download Copied Link, Sign Latest IPA, and a certificate control that shows how many days you have left. You can also put these on the Lock Screen or the Action button
- Check Sources: find out which of your sources are broken, slow, or haven't been updated in a while, and remove the broken ones with a swipe
- Make a Source: turn apps in your Library into a source file you can host anywhere and add to Quill, AltStore or SideStore
- iCloud Sync for certificates: your certificates are saved in iCloud Keychain, end-to-end encrypted, and show up in Quill on your other devices. Turn it on in Settings > iCloud Sync
- Custom app icons: paste a copied image, or download one from a link
- Remember Icon and Name: Quill uses the same custom icon and name next time you sign that app
- Quill now opens quill:// links. Older feather:// links still work

## [1.4.0 Beta 2](https://github.com/NuzProjects/Quill/releases/tag/v1.4.0-beta2-build179) (pre-release) - 2026-11-24

### New
- iPad: a sidebar that stays open, with Sources, Library and Settings, plus every GitHub repo and source you've added. Swipe to delete a source, or add one right from the sidebar
- iPad: Library and Sources now use the same clean rows as iPhone
- Library: switch between List and Grid from the sort menu
- Quill warns before signing or installing if this device isn't in your certificate's provisioning profile, and can check this device for you
- Copied an .ipa link? When you open Quill, a Paste button offers to import it. Turn this off under Settings > Misc

### Changes
- Days left on signed apps and certificates now roll up like an odometer
- What's New in Settings > Updates now looks like the update pop-up, with a heading and icon for each change
- The sidebar's Quill title is now left-aligned
- A cleaner icon for the Library sort menu

### Fixes
- Copying any web link no longer makes iOS ask to allow pasting when you open Quill
- iPad: switching in the sidebar keeps your place in each tab instead of starting over
- iPad: screens opened from Library and Sources use the full iPad layout again

## [1.3.9](https://github.com/NuzProjects/Quill/releases/tag/v1.3.9-build176) - 2026-11-23

### New
- Tap the certificate expiry reminder to jump straight to the apps signed with it, so you know what to re-sign
- Quill now checks your sources for newer versions of your Library apps on its own, shows the count as a badge on the Library tab, and sends a notification when new updates show up
- When signing fails, the card now says why. Tap it to open the full log
- Sort your Library by date signed, name, size or expires soonest
- Pre-sign check: before you sign, Quill warns if the app needs a newer iOS, your certificate is expired, revoked or about to expire, your free Apple ID is close to its 10 App IDs per week, or there isn't enough free space
- Pick which App Library folder a signed app goes in (Social, Utilities, Games and more) under Customization
- Quill now checks for revoked certificates in the background and sends a notification if one gets revoked
- Library apps now show up in Spotlight. Tap a result to open the app in Quill
- Siri and Shortcuts: sign your latest import, check for app updates, or ask how many days your certificate has left

### Changes
- Changing numbers now roll smoothly instead of jumping: progress percentages, signing time left, certificate days left, section counts, the screenshot counter, Home Screen widgets and Live Activities
- The update card now shows a rolling percentage while Quill updates itself
- Quill now taps a haptic when an install finishes or fails, and when an update download fails
- Website: the Download button now fetches Quill.ipa, and the FAQ credits Feather by Samara correctly

## [1.3.7](https://github.com/NuzProjects/Quill/releases/tag/v1.3.7-build166) - 2026-11-18

### Changes
- New softer Cornflower blue look across the app tint, app icon, alternate icons, widgets, Live Activities and artwork
- If you were using the old deep blue default, you move to Cornflower automatically. The old color is still in Settings → Appearance as "Deep Blue"

## [1.3.6](https://github.com/NuzProjects/Quill/releases/tag/v1.3.6-build163) - 2026-11-18

### New Features
- Feather is now Quill. The app name, Live Activity titles, signing progress and alternate icon names use the new name. Your certificates, apps and settings stay where they are
- Get a Certificate can sign in with your Apple ID, as well as use a trusted certificate provider, from Settings → Certificates
- New deep blue look across the app icon, alternate icons, widgets and artwork

## [1.3.5](https://github.com/NuzProjects/Quill/releases/tag/v1.3.5-build153) - 2026-11-14

### New Features
- Sign in with a free Apple ID: no certificate needed. Go to Settings → Certificates → + → Sign In with Apple ID, and Feather creates a free development certificate and signs each app with its own profile from Apple
- Find My UDID fills in your device's UDID for the Apple ID sign-in, and two-factor codes are asked for when Apple needs them. Your Apple ID details stay in this device's Keychain
- Free Apple ID limits apply: signed apps last 7 days, up to 3 can be installed at once, and up to 10 new apps can be added per week. Apps get a bundle ID ending in your team ID
- GitHub repositories in Sources show their icon, name and latest release, just like other sources
- Sources open instantly, even offline, and refresh in the background
- Better on iPad: Settings, app pages and lists keep to a comfortable width
- Lock Screen certificate widgets: a days-left gauge, a larger card with the expiry date, and a one-line version
- Feather warns before installing an app signed with an expired or revoked certificate, and offers to re-sign it
- Signing keeps going when you leave Feather, and you get a notification when it finishes
- A refreshed update sheet that matches the rest of Feather

### Fixes
- GitHub and download errors explain what went wrong in plain words
- Leftover files from signing and installing are cleared automatically
- Subtext no longer flickers between shades when screens open

### Security
- A malicious IPA or .deb tweak can no longer write files outside its own unpack folder
- Links that add a source now ask you first instead of adding it silently
- Removed a leftover exception that allowed one website to load over plain HTTP

## [1.3.4](https://github.com/NuzProjects/Quill/releases/tag/v1.3.4-build124) - 2026-11-07

### New Features
- Semi Local installs and updates go straight to iOS's install prompt, with no Safari page first
- The signing card shows about how long is left, based on how fast your device signed before
- New signing options: Remove Apple Watch App and Remove Unused Languages, for smaller apps
- Widgets, Live Activities and progress messages are translated into 13 languages

### Bug Fixes
- Updates always bring up the install prompt, and Feather retries when GitHub has a brief hiccup
- Certificates show their team name and team ID instead of a long device ID
- The Updates page only shows release notes when there's a newer version
- The install sheet is back to Feather's original look, and progress panels use the same glass as the tab bar
- Semi Local installs over cellular work on carriers that give phones unusual network addresses
- Widgets keep updating if Feather started before the phone was first unlocked
- Install alerts no longer appear after you close the install sheet

## [1.3.3](https://github.com/NuzProjects/Quill/releases/tag/v1.3.3-build112) - 2026-11-07

### New Features
- Fully Local works again: it uses Feather's own certificate for local.feather.madebynuz.dev, which renews automatically and is replaced if it's ever revoked
- Semi Local uses Feather's own install helper, so app names and bundle IDs aren't sent to a third-party service

### Bug Fixes
- Feather asks before a link adds a certificate
- Certificates are only exported to other apps, never to websites, and the prompt shows which app is asking
- When it doesn't need your network, Feather's install server only listens on your device
- If Fully Local can't start an install, Feather offers to switch to Semi Local instead of waiting on Ready
- The install sheet has a bigger app icon and no extra box inside it

## [1.3.2](https://github.com/NuzProjects/Quill/releases/tag/v1.3.2-build107) - 2026-11-07

### New Features
- Home Screen widgets: a Certificate widget with days left and status, and a Library widget with your recently signed apps, each in small and medium, using your accent color
- Live Activities: signing, downloads and updates show their progress on the Lock Screen and in the Dynamic Island
- Feather warns you before signing an app that's still App Store encrypted or needs a newer iOS than your device has
- A small Liquid Glass pill above the tab bar shows when you're offline
- New screens, alerts and errors are translated into 13 languages
- After a crash, Report on GitHub opens a bug report with the details already filled in

### Bug Fixes
- Tidier Settings: App Icon and Navigator are inside Appearance, which is now under Features, and compression options are in Signing Options
- Widgets, share sheets and other extensions inside apps you sign get a signing profile, so they can open
- Feather explains when your certificate can't run widgets and Live Activities, instead of showing an empty Live Activity
- No divider line at the top of pages; content blurs under the bar when you scroll
- Get a Certificate uses your accent color
- Contributors in About show a loading placeholder while their GitHub picture loads

Widgets and Live Activities need a certificate that covers all app IDs.

## [1.3.0](https://github.com/NuzProjects/Quill/releases/tag/v1.3.0-build94) - 2026-11-06

### New Features
- Get a Certificate when you don't have one, with Apple and unofficial providers (with their logos) and a shortcut to import
- Pages blur content as it scrolls under the top bar, like the Settings app
- Version history and What's New show Markdown: bold, links and bullet points
- Receive Beta Updates asks before turning on, and the version and notes animate when you switch

### Bug Fixes
- Download and Install opens Get a Certificate when no certificate is selected, instead of doing nothing
- Resetting no longer crashes the first time Feather reopens, and most resets now happen without restarting
- Reset confirmations no longer show stray numbers
- Importing a certificate from Get a Certificate closes the sheet when you're done
- KravaSign uses its official website and logo
- What's New lists only this update's changes

## [1.2.5](https://github.com/NuzProjects/Quill/releases/tag/v1.2.5-build88) - 2026-11-06

### New Features
- Receive Beta Updates switch in Settings → Updates
- Feather can show announcements, and its certificate providers, featured sources and install server can be updated without a new version

### Bug Fixes
- Get a Certificate in Settings now looks like the other rows and only shows when you have no certificates
- If the selected certificate was deleted, Feather selects your newest one instead of showing no certificate

## [1.2.4](https://github.com/NuzProjects/Quill/releases/tag/v1.2.4-build86) - 2026-11-06

### New Features
- Get a Certificate in Settings when you don't have one, with official and third-party providers and a shortcut to import
- Tapping an app in a source opens its page on iOS 16

### Bug Fixes
- Fixed a crash when installing or exporting apps that have no version or name
- Fixed a crash when signing an app with a missing or broken Info.plist
- Fixed crashes when reading some .deb tweaks, and .deb files from more tools are read correctly
- Fixed a possible crash when the install server's port was busy, and installs now stop with a clear error if the server can't start
- Install progress no longer checks 1,000 times a second, saving battery during installs
- Fixed crashes from alerts or the share sheet appearing while Feather is in the background
- Failed downloads now show why, and server error pages are no longer imported as apps
- Downloads keep going in the background on iOS 26 again
- Importing a certificate shows an error instead of closing silently, and no longer writes to the database off the main thread
- Featured sources no longer go missing, Import explains an empty clipboard, and invalid source URLs show a message
- Sources that can't load show a message instead of spinning forever
- Retrying a sign keeps your .dylib tweaks
- Imports work right after Reset without relaunching
- Lists update immediately after Reset
- Exported certificates with special characters in the password reach other apps correctly
- Changing a bundle ID also updates watch extension identifiers
- Clearer errors for damaged IPAs and unreadable provisioning profiles

## [1.2.2](https://github.com/NuzProjects/Quill/releases/tag/v1.2.2-build85) - 2026-11-06

### Bug Fixes
- Edit and Done in Library fade smoothly, and the toolbar buttons no longer jump

## [1.2.1](https://github.com/NuzProjects/Quill/releases/tag/v1.2.1-build82) - 2026-11-05

### Bug Fixes
- Edit in Library no longer disappears or stops working after leaving the page
- Leaving Library or Navigator ends editing so the buttons stay usable

## [1.2.0](https://github.com/NuzProjects/Quill/releases/tag/v1.2.0-build78) - 2026-11-05

### New Features
- Certificate Overview: tap the certificate in Settings to see days left, capabilities, devices and signed apps
- Check Revocation shows a loading indicator and the result
- Developer Logs in Settings → Misc with crash reports, export and Save to Files
- Tap a featured source in Add Source to preview its apps before adding it
- The update popup opens Settings → Updates, with one progress bar for signing and installing
- GitHub section in Settings: Star on GitHub, Report an Issue and About
- Cleaner Navigator icon, and the tab bar animates when showing or hiding labels
- AltStore source for this fork

### Bug Fixes
- Descriptions and release notes expand without flashing, and More shows whenever text is cut off
- Adding a source from its preview no longer jumps back to Add Source
- The crash report prompt shows only once
- Check Revocation keeps its color while checking
- GitHub links and the featured source point to this fork, and "open an issue" is translated again
- Larger section titles in What's New, listing only this version's changes
- Signing and download panel icons no longer have a light outline

## [1.1.0](https://github.com/NuzProjects/Quill/releases/tag/v1.1.0) - 2026-11-05

### New Features
- Update Feather from Settings → Updates
- Backup & Transfer
- Revoked certificate alerts
- Certificate expiry notifications
- Search apps across sources
- Library swipe actions
- Cancel signing or downloads
- Welcome guide and What's New

### Bug Fixes
- Clearer signing errors
- Semi Local by default
- Apps with extensions sign correctly

## [1.0.0](https://github.com/NuzProjects/Quill/releases/tag/v1.0.0-build28) - 2026-11-05

### New Features
- Update Feather from Settings
- New featured sources

### Bug Fixes
- Reset button no longer turns into three dots
- Removed broken featured sources
