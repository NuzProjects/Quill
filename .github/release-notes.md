## Update 1.4.6 Beta 4

**Changed:**
* **Preloaded numbers (animation kept):** `NBRollingText` now starts preloaded with the real value instead of `0` when opening a page, while keeping the rolling/blur animation whenever a number actually changes (also kept all rolling transitions in Certificate rings, Library counts, and Updates)
* **Developer Tools caching:** added `DevToolsCache` to save installed apps, running processes, energy samples, crash reports, condition profiles, active condition, device diagnostics, container browser listings, and location coordinates/status so reopening pages shows saved data right away

**Fixed:**
* **Location Simulation & Developer Tools freezes:** moved blocking VPN/socket checks (`isTunnelUp`, `isVPNOn`) off the main thread in `VPNConnector` and `DevTunnelRunner.prepare()`, tightened connection timeout to 12s, and cached the Developer Disk Image mount state so repeat actions skip redundant tunnel checks
* **Glitchy buttons:** added per-action inline `ProgressView` spinners across Location Simulation, Network & Conditions, Diagnostics, Crash Reports, and Container Browser, added `Connecting…` state to Live Console and Packet Capture to prevent overlapping streams, and kept Process Monitor scrollable while sending signals

**Also included from 1.4.6 Beta 2 & 3:**
* Developer Tools duplicate Setup section removed and Apple-style `Label` icons matching Settings
* Source notifications cooldown fix, concurrent background refresh checks, background rescheduling, and `DevLog` diagnostics

This beta hasn't been tested on a device.
