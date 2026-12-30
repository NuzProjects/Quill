## Update 1.4.6 Beta 2

**Changed:**
* **Developer Tools UI** now matches the rest of Quill: `Setup` status rows (`Pairing File`, `VPN Tunnel`, `Developer Disk Image`) with on-device pairing and import sheets, `QuillEmptyState` for empty and error screens, readable width on iPad, consistent `NBSection` footers, and confirmation dialogs for destructive actions
* **Developer Tools stability:**
  * Serialized Developer Disk Image checks and mounts so concurrent tool screens never race
  * Batched Live Console (`os_trace_relay`) log updates so high-volume logs don't freeze scrolling (newest 800 entries)
  * Safer C-string marshaling, proper error reporting for packet capture, log streams, and sysdiagnose, and cleaner Battery / MobileGestalt value formatting
  * Guarded all tunnel actions against double-taps, added `PairingHealth` recovery when pairing is refused, and validated GPS coordinate ranges

**Fixed:**
* **Source notifications** no longer get skipped for 3 hours if a check was already running or offline, no longer mark items as seen if posting the notification fails, and now run in parallel with GitHub/revocation checks during background refresh so they don't time out
* Background refresh is now rescheduled when leaving the app and logs notification/refresh failures to Developer Logs

**Also included from 1.4.6:**
* **Developer Tools** (`Settings → Advanced → Developer Tools`): Launch XCUITest Runner, Launch with Args & Env, Live Console, Process & Energy Monitor, Crash Reports & Sysdiagnose, Packet Capture (`.pcap`), Location Simulation, Network & Thermal Conditions, Diagnostics & Screenshot, and Container File Browser
* **Selective extension provisioning on free Apple IDs**, **`.xctest` identifier rewriting**, **automatic `.dSYM` stripping**, **Custom Plist & Entitlements editor**, **Mach-O Inspector**, and **per-app signing presets**

This beta hasn't been tested on a device.
