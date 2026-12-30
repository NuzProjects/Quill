## Update 1.4.6 Beta 1

**New:**
* **Developer Tools** (`Settings → Advanced → Developer Tools`): on-device tools over the paired loopback tunnel, including:
  * Launch XCUITest Runner (discovers `testmanagerd` over RSD and launches with `XCTestConfigurationFilePath`, unbuffered I/O, and disabled memory limit)
  * Launch apps with custom arguments and environment variables (saved per bundle ID)
  * Live Console (`os_trace_relay`) with PID, level, and text filtering plus log export
  * Process & Energy Monitor with `SIGTERM` / `SIGKILL` controls and 2-second energy sampling
  * Crash Reports & Sysdiagnose capture, Packet Capture (`.pcap` export via `pcapd`), Location Simulation, Network & Thermal Condition Inducer, Diagnostics & Screenshots, Developer Mode reveal/enable, and a Container File Browser (browse, export, rename, delete)
* **Selective extension provisioning on free Apple IDs**: keep specific extensions (such as widgets) when you have spare App IDs available; Quill shows your weekly App ID budget, lists registered App IDs, and provisions/embeds each kept extension's own profile
* **Custom Plist & Entitlements editor** and **Mach-O Inspector** under `Signing → Advanced → Modify`
* **Per-app signing presets**: save, auto-load, and delete full signing configurations per bundle ID

**Changed:**
* Bundle identifier rewriting now includes `.xctest` bundles alongside `.app` and `.appex`
* Signing automatically strips `*.dSYM` and `*.bcsymbolmap` debug artifacts (including inside `PlugIns/`) by default, with a toggle under `Properties → Removal`
* Zsign now updates `application-identifier` for nested bundles that carry their own `embedded.mobileprovision`

This beta hasn't been tested on a device.
