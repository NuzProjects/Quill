## Update 1.4.6 Beta 3

**Changed:**
* **Developer Tools UI**: removed the duplicate Setup section (uses `Settings → Installation → Setup` and mounts the developer disk image automatically when needed) and switched tool rows to clean Apple-style `Label` icons matching Settings
* **Developer Tools stability:**
  * Added timeouts (`idevice_set_global_timeout(12)` + continuation timeout gates) and fast VPN checks so tools never spin forever when disconnected
  * Batched Live Console (`os_trace_relay`) log updates (newest 300 entries, text selection disabled while streaming so scrolling doesn't freeze)
  * `Packet Capture` no longer cuts off at 20s while recording
  * Faster Container Browser loading for large folders (skips per-file `stat` round-trips above 60 items)

**Also included from 1.4.6 Beta 2:**
* Source notifications cooldown fix, concurrent background refresh checks, background rescheduling, and `DevLog` diagnostics
* Serialized Developer Disk Image mount coordinator, safer C-string marshaling, clean Battery/MobileGestalt formatting, double-tap guards, and `PairingHealth` recovery

This beta hasn't been tested on a device.
