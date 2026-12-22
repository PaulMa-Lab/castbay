# MacCast for CastBay · Public Beta 1

[简体中文](CONNECT.md) · [Download both installers](https://github.com/PaulMa-Lab/castbay/releases/tag/maccast-0.5.0-beta.1) · [Agent installation](#install-with-an-agent)

Choose an unlocked Mac on an Android TV to request its desktop over native AirPlay. Once the Mac is paired, you can start mirroring from the receiver without opening a remote desktop session.

**Credits** — [CastBay](https://github.com/weenas/castbay) by **weenas and contributors** provides the Android receiver, AirPlay, decoding, playback and immersive display. **PaulMa-Lab** maintains this independent fork, the receiver controls and the Mac companion. Thanks to [easonxiang for reviewing the approach](https://github.com/weenas/castbay/issues/532#issuecomment-7920175209). [GPLv3](../LICENSE). Upstream builds do not include these controls.

## Before installing

- MacCast 0.5.0 Beta 1 targets Apple Silicon and macOS 15+. UI automation has limited hardware coverage. Display controls may differ by system version and language. Mac helper UI is Chinese. A headless Mac needs a way to log in and grant permission initially.
- The receiver is based on CastBay 1.14.0 with the [immersive mirroring fix](https://github.com/weenas/castbay/pull/523). Use the ARM APK on Android 6+ (arm64-v8a and armeabi-v7a). It installs separately. Stop any other AirPlay receiver on the same device before testing.
- Use a trusted private IPv4 LAN with Bonjour/mDNS, no client isolation and distinct receiver names. Anyone operating the paired TV can request your **entire unlocked desktop**. Close sensitive windows before pairing.
- The Mac app is locally signed and not Apple notarized. Verify SHA256SUMS.txt and review the source. If your Mac blocks the app, build locally or stop. Keep Gatekeeper and system protections enabled.

## Setup

1. Open the DMG, drag MacCast to Applications and launch it. Allow Local Network. Click **授权显示器控制** to request control. macOS may require full control of the Mac and all apps to operate the Displays menu. Only proceed if you trust the software. Login launch is optional.
2. Install the matching APK and open **CastBay · MacCast Beta**. On the Mac, click **显示配对码**. Keep the window open. Select the Mac on TV and match its six-character ID to the Mac. Enter the six-digit code on the TV only. One attempt, ten minutes.
3. **Pair and mirror** saves the pairing and requests mirroring once. Complete any separate AirPlay verification. Later, select the Mac to reconnect. Choose Mac lists multiple discovered Macs. Each Mac remembers one TV. A new pairing replaces the previous one.
4. To revoke a TV, click **解除配对** on the Mac. End an existing AirPlay session separately in macOS. Closing the window leaves the menu app running. **退出 MacCast** stops it.

The Mac must be logged in and unlocked. There is no remote unlock, Apple Watch integration or wake request in this beta. Audio routing follows macOS. Auto-update is disabled. Obtain upgrades from this fork.

## Troubleshooting and privacy

Refresh discovery after restarting the helper. Check that the receiver is open, names are unique, the Mac is unlocked and no other AirPlay display is active. If pairing succeeded but no picture appeared, select the Mac once more. The control protocol uses local TLS with a discovered certificate fingerprint and a pairing credential. Discovery itself relies on your LAN. The final system picker selects by name. Do not expose the service to the internet. Never share the contents of ~/Library/Application Support/MacCastPublic. Review local MacCastPublic.log and redact identifiers before sharing diagnostics. CastBay's existing network features remain subject to the receiver settings.

## Install with an agent

> Install the two matching MacCast Public Beta 1 packages from PaulMa-Lab/castbay. Verify hashes first. Keep existing apps, pairings, lock policy and OS protections intact. Pause for me to grant permissions, confirm the Mac ID and enter the pairing code. Never read the code or credentials. Ask before sharing my desktop. Verify the picture on the TV.

See [build instructions](CONNECT.md#build-from-source) for the matching source. Report OS versions, device architecture and the failing step to the fork maintainer. Please keep private data out of reports.
