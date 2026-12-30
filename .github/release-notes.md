## Update 1.4.6 Beta 2

**Changed:**
* **Developer Tools UI** now matches the rest of Quill: clean Apple-style `Label` icons matching Settings, `QuillEmptyState` for empty and error screens, consistent `NBSection` footers, and confirmation dialogs for destructive actions (Setup section removed from Developer Tools — it uses `Settings → Installation → Setup`)
* **Developer Tools stability:**
  * Added timeouts (`idevice_set_global_timeout(12)` + continuation timeout gates) and fast VPN checks so tools never spin forever when disconnected
  * Serialized Developer Disk Image checks and mounts so concurrent tool screens never race
  * Batched Live Console (`os_trace_relay`) log updates (newest 300 entries, text selection disabled while streaming so scrolling doesn't freeze)
  * Faster Container Browser loading for large folders, safer C-string marshaling, proper error reporting for packet capture/log streams/sysdiagnose, and cleaner Battery / MobileGestalt value formatting
  * Guarded all tunnel actions against double-taps, added `PairingHealth` recovery when pairing is refused, and validated GPS coordinate ranges

**Fixed:**
* **Source notifications** no longer get skipped for 3 hours if a check was already running or offline, no longer mark items as seen if posting the notification fails, and now run in parallel with GitHub/revocation checks during background refresh so they don't time out
* Background refresh is now rescheduled when leaving the app and logs notification/refresh failures to Developer Logs

**Also included from 1.4.6:**
* **Developer Tools** (`Settings → Advanced → Developer Tools`): Launch XCUITest Runner, Launch with Args & Env, Live Console, Process & Energy Monitor, Crash Reports & Sysdiagnose, Packet Capture (`.pcap`), Location Simulation, Network & Thermal Conditions, Diagnostics & Screenshot, and Container File Browser
* **Selective extension provisioning on free Apple IDs**, **`.xctest` identifier rewriting**, **automatic `.dSYM` stripping**, **Custom Plist & Entitlements editor**, **Mach-O Inspector**, and **per-app signing presets**

This beta hasn't been tested on a device.
