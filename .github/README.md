
<div align="center">

<img title="Quill" alt="Quill" height="180" src="landing.png">

**Quill is a free, open-source IPA signer for iPhone and iPad. Sign and install apps right on your device with your own certificate or a free Apple ID. No computer, no jailbreak, and it updates itself.**

[Website](https://quill.madebynuz.dev) · [Download](#download) · [Quill vs Feather](#what-quill-adds-to-feather) · [FAQ](#faq) · [Changelog](../CHANGELOG.md) · [Discussions](https://github.com/NuzProjects/Quill/discussions)

[![Latest release](https://img.shields.io/github/v/release/NuzProjects/Quill?label=release&color=5B85F0)](https://github.com/NuzProjects/Quill/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/NuzProjects/Quill/total?label=downloads&color=5B85F0&cacheSeconds=3600)](https://github.com/NuzProjects/Quill/releases)
[![Stars](https://img.shields.io/github/stars/NuzProjects/Quill?style=flat&color=5B85F0)](https://github.com/NuzProjects/Quill/stargazers)
[![Core checks](https://img.shields.io/github/actions/workflow/status/NuzProjects/Quill/core-checks.yml?branch=main&label=tests&color=5B85F0)](https://github.com/NuzProjects/Quill/actions/workflows/core-checks.yml)
[![License](https://img.shields.io/github/license/NuzProjects/Quill?color=5B85F0)](https://github.com/NuzProjects/Quill/blob/main/LICENSE)

<img alt="Quill on iPhone: the Sources, Library and Settings tabs" width="820" src="../website/assets/screenshot.png">

</div>

## Download

Get the latest `Quill.ipa` from [Releases](https://github.com/NuzProjects/Quill/releases/latest), or add the AltStore source. Once installed, Quill keeps itself up to date from Settings → Updates.

<a href="https://altdirect.app/?url=https://raw.githubusercontent.com/NuzProjects/Quill/refs/heads/main/source.json&amp;old=true" target="_blank">
   <img src="https://github.com/CelloSerenity/altdirect/blob/main/assets/png/AltSource_Blue.png?raw=true" alt="Add AltSource" width="200">
</a>
<a href="https://github.com/NuzProjects/Quill/releases/latest/download/Quill.ipa" target="_blank">
   <img src="https://github.com/CelloSerenity/altdirect/blob/main/assets/png/Download_Blue.png?raw=true" alt="Download .ipa" width="200">
</a>

Quill runs on iOS and iPadOS 16 or later.

## What Quill adds to Feather

Quill is a fork of [Feather](https://github.com/claration/Feather). It signs on your device with your own certificate, reads AltStore sources and injects tweaks, just as Feather does. On top of that:

| | |
| --- | --- |
| 🔑 **Free Apple ID signing** | No certificate file needed. Quill makes the certificate and profiles for you. |
| 🔄 **Updates itself** | New versions download, sign and install from inside the app. |
| ⏰ **Auto-Refresh** | Re-signs apps before they expire. |
| 🔔 **Certificate alerts** | Warns you before a certificate expires, and when it's revoked. |
| ⚡ **Built-in JIT** | For emulators signed with an Apple ID or development certificate. |
| 🧩 **Tweak Store** | Get tweaks from Cydia, Sileo and GitHub sources. |
| 📦 **GitHub releases as sources** | Install IPAs straight from a repository's releases. |
| 💾 **Backups** | Move your setup to another device, and back up installed apps' saves. |
| 📱 **Widgets** | Home Screen and Lock Screen widgets, plus Control Center controls on iOS 18. |

Compared with Feather 2.10.1's published features and release notes, January 2027. Spot a mistake? [Open an issue](https://github.com/NuzProjects/Quill/issues). There's also a [longer comparison](https://quill.madebynuz.dev/compare/feather).

## More features

<details>
<summary><b>Signing</b></summary>

- Sign with a `.p12` and `.mobileprovision` pair, or a free Apple ID. **Get a Certificate** in Settings points you to Apple or a trusted provider.
- See a certificate's days left, capabilities, devices and signed apps at a glance.
- Warnings before signing apps that need a newer iOS, are still App Store encrypted, or won't run on this device.
- Change the name, bundle ID, icon and appearance, add Files app support, patch for Liquid Glass, strip the Apple Watch app and unused languages, and more.
- Inject `.deb` and `.dylib` files using [ElleKit](https://github.com/tealbathingsuit/ellekit).
- Sign several apps at once, duplicate an app, and keep widgets and share sheets working in signed apps.
- For power users: per-app presets, Info.plist and entitlements editing, a Mach-O inspector and a choice of extensions to keep.
</details>

<details>
<summary><b>Apps and sources</b></summary>

- Add [AltStore sources](https://faq.altstore.io/distribute-your-apps/make-a-source#apps) or GitHub releases and install straight from them.
- **Discover** every app from all your sources on one page, with categories and a search that forgives typos.
- See when apps were last updated, and get notified when apps in your Library have updates.
- Import from files, links or a copied `.ipa` link, find apps in Spotlight, and use Siri and Shortcuts.
</details>

<details>
<summary><b>Installing and after</b></summary>

- Install with **Server** or **idevice**. idevice uses the free [WireGuard](https://apps.apple.com/app/wireguard/id1441195209) app (or LocalDevVPN if you have it) and a pairing file, which Quill can make on the iPhone itself on iOS 27 and later.
- A setup checklist, expiry warnings in the Library, and a Pair Again reminder.
- **My iPhone** lists the sideloaded apps actually installed, with their real expiry dates.
- **Developer Tools** (Settings → Advanced): live console, process monitor, crash reports, packet capture, location simulation, app file browser and more. Needs a pairing file and a VPN.
- **Install on Another Device** with a QR code, or run an app in LiveContainer.
</details>

<details>
<summary><b>Everything else</b></summary>

- iPad sidebar, customizable tab bar, and Developer Logs with one-tap bug reports.
- Live progress for signing, downloads and updates.
- Available in many languages.
- No tracking or analytics.
</details>

Widgets need a certificate that covers all app IDs.

> [!TIP]
> If Quill is useful to you, **[star it on GitHub](https://github.com/NuzProjects/Quill)**. It helps other people find it.

## FAQ

<details>
<summary><b>Do I need a computer or a jailbreak?</b></summary>

No. Quill signs and installs apps entirely on your iPhone or iPad, on stock iOS.
</details>

<details>
<summary><b>Do I need a paid developer account?</b></summary>

No. You can sign in with a free Apple ID in Settings → Certificates. Apple's free limits apply: signed apps last 7 days, up to 3 can be installed at once, and up to 10 new apps can be added per week. A paid Apple Developer account ($99 a year) or a certificate from a provider removes those limits.
</details>

<details>
<summary><b>How is this different from AltStore or Sideloadly?</b></summary>

Those need a computer to sign apps or to refresh them. Quill does the signing on your device, so once it's installed you don't need a computer again. Quill can still read AltStore sources.
</details>

<details>
<summary><b>My certificate was revoked. What now?</b></summary>

Apps signed with a revoked certificate stop opening. Quill checks for this in the background and notifies you. Import or get a new certificate, then re-sign your apps; Quill shows which apps used the old one.
</details>

<details>
<summary><b>An app won't install or crashes on launch.</b></summary>

Check that the IPA isn't App Store encrypted, that your device is in the certificate's provisioning profile, and that the app supports your iOS version. Quill warns about all three before signing. If it still fails, open Settings → Developer Logs and [file a bug report](https://github.com/NuzProjects/Quill/issues/new?template=bug.yml).
</details>

<details>
<summary><b>How does Quill relate to Feather?</b></summary>

Quill started as a fork of [Feather](https://github.com/claration/Feather) by Samara and keeps its GPL-3.0 license. It isn't made or supported by Feather's developer, so report Quill problems here. There's also a [comparison with ESign](https://quill.madebynuz.dev/compare/esign).
</details>

<details>
<summary><b>Does Quill collect any data?</b></summary>

No. There's no tracking or analytics. Your certificates and Apple ID details stay on your device, in its Keychain.
</details>

## Contributing

Bug reports, ideas, translations and pull requests are all welcome.

- **Found a bug?** [Open a bug report](https://github.com/NuzProjects/Quill/issues/new?template=bug.yml).
- **Have an idea?** [Suggest a feature](https://github.com/NuzProjects/Quill/issues/new?template=feature.yml).
- **Questions or sources to share?** Head to [Discussions](https://github.com/NuzProjects/Quill/discussions).
- **Want to code or translate?** Read the [contributing guide](./CONTRIBUTING.md). It covers building, how the project is laid out, and translations in `Quill/Resources/Localizable.xcstrings`.
- **Security issue?** Please report it privately. See the [security policy](./SECURITY.md).

Curious how signing and installing work under the hood? See [How it works](./HOW_IT_WORKS.md).

## Acknowledgements

- [NuzFlameV2](https://github.com/NuzProjects) - Creator of Quill
- [Samara](https://github.com/claration) - Creator of the original Feather, which Quill is forked from
- [idevice](https://github.com/jkcoxson/idevice) - Backend for builds with this included, used for communication with `installd`.
- [*.backloop.dev](https://backloop.dev/) - localhost with public CA signed SSL certificate
- [Vapor](https://github.com/vapor/vapor) - A server-side Swift HTTP web framework.
- [Zsign](https://github.com/zhlynn/zsign) - Allows signing on-device, re-implemented to work on other platforms such as iOS.
- [LiveContainer](https://github.com/LiveContainer/LiveContainer) - Fixes/some help
- [Nuke](https://github.com/kean/Nuke) - Image caching.
- [Asspp](https://github.com/Lakr233/Asspp) - Some code for setting up the HTTP server.
- [plistserver](https://github.com/nekohaxx/plistserver) - Hosted on https://api.palera.in.

## License

Quill is licensed under GPL-3.0. You can see the full details of the license [here](https://github.com/NuzProjects/Quill/blob/main/LICENSE). It's under this license because I wanted certificate-based sideloading to be transparent to the user. Before this project, no open source project filled that gap.

By contributing to this project, you agree to license your code under the GPL-3.0 license as well (including agreeing to license exceptions), ensuring that your work, like all other contributions, remains freely accessible and open.
