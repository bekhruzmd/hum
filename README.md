<div align="center">

# 🎵 Hum

### Your music around the notch, the edges of your screen, the desktop and the lock screen

[![macOS Deployment](https://img.shields.io/badge/macOS-14.0%2B-007AFF?logo=apple&logoColor=white)](https://apple.com/macos)
[![Swift Version](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white)](https://swift.org)

<br/>

Play something in Spotify or Apple Music and Hum brings it to the rest of your Mac: a player around the notch, lyrics that move as they're sung, light around the screen in time with the beat, and a player on the lock screen.

<br/><br/>

<a href="https://github.com/bekhruzmd/hum/releases/latest/download/Hum.dmg">
  <img src="https://img.shields.io/badge/Download%20Hum%20for%20macOS-007AFF?style=for-the-badge&logo=apple&logoColor=white" alt="Download Hum for macOS" height="46" />
</a>

<a href="https://github.com/bekhruzmd/hum/releases/latest"><img src="https://img.shields.io/github/v/release/bekhruzmd/hum?label=latest&color=34C759" alt="Latest version" /></a>

</div>

---

## 🎬 Tutorial

https://github.com/user-attachments/assets/937f1424-77c8-4acd-9983-7afc014ac308

---

## 📦 Install

You need a Mac with **macOS 14 or later** and Spotify or Apple Music. Liquid Glass needs macOS 26. It is made for Apple silicon; Intel Macs are included from 0.2.2, but not tested yet.

1. **[Download Hum.dmg](https://github.com/bekhruzmd/hum/releases/latest/download/Hum.dmg)** and open it.
2. Drag **Hum** into your **Applications** folder, then eject the Hum disk image.
3. Open Hum. macOS says it can't verify it. Click **Done**, not Move to Trash.
4. Open **System Settings → Privacy & Security**, scroll down to **Security**, and click **Open Anyway** next to Hum. Confirm with your password. You can also Control-click Hum in Applications and choose **Open**.

Steps 3 and 4 are only for the first time. They're there because Hum isn't signed with a paid Apple developer account, so Apple hasn't checked it. Only do this for the copy from this page.

### Want an AI to review the source first?

An AI can help inspect the source, but it cannot certify an app as safe or prove that a downloaded binary matches the source. Review the exact release tag and the release workflow too. You can give an AI this prompt:

```text
Review this macOS app repository as a security auditor before I install it:
https://github.com/bekhruzmd/hum

Inspect the source at the release tag I plan to install, its dependencies, build and
release workflows, entitlements, permission requests, network access, file access,
launch behavior, update mechanism, and bundled extensions. Look for data collection,
unexpected persistence, credential access, obfuscation, download-and-execute behavior,
or any mismatch between the published DMG and what the source builds.

Give findings with file paths and specific evidence, ordered by severity. Separate
confirmed issues from suspicions. State what you could not inspect or verify, including
whether the downloaded DMG matches this source. Do not call the app safe just because
you found no issue; explain what additional checks would be needed.
```

For a stronger check, compare the release tag and published asset digest on GitHub, or build Hum yourself from the tagged source. An AI review is useful guidance, not a replacement for macOS security checks or an independent review.

Hum lives in the **menu bar**, at the top right; it has no Dock icon. macOS asks whether Hum may control Spotify or Music: say yes, that's how it knows what's playing. Everything else it may ask for is optional, and listed in **Settings → General → Permissions**.

**Updates:** Hum checks once a day and installs them for you, in **Settings → General → Updates**. macOS may ask for permissions again after one.

**Screensaver:** optional. Install it in **Settings → Lock Screen**, then pick Hum in System Settings.

**Uninstall:** quit Hum from the menu bar, then put Hum in the Trash. Its data is in `~/Library/Application Support/Hum`, and the screensaver, if you installed it, in `~/Library/Screen Savers`.

### If something doesn't work

- **Nothing happens when I open it.** Look for the music note in the menu bar. On a Mac with a notch and many icons it can be hidden behind the notch.
- **There's no Open Anyway button.** Double-click Hum once first; the button appears for about an hour after that.
- **It doesn't see my music.** System Settings → Privacy & Security → Automation → Hum, and turn on your player.
- **The light doesn't follow the beat.** System Settings → Privacy & Security → Screen & System Audio Recording, and turn on Hum under System Audio Recording Only.

---

## 💡 What it does

- **Island:** a player around the notch (or floating), with lyrics, weather, calendar, timer, notes, tasks and a file tray.
- **Lyrics:** fourteen moving styles, in a window, on the desktop, over the lock screen and in the screensaver.
- **Beat Glow:** light around the screen that follows the music. Hum only measures loudness; nothing is recorded.
- **Lock screen:** the record, the cover and the lyrics while your Mac is locked.
- **Desktop and screensaver:** live scenes drawn from the album.

### Privacy

No accounts and no analytics. To find lyrics, Hum sends the song's title, artist and length to LRCLIB, and to NetEase Cloud Music (servers in China) unless you turn that off in Settings → Lyrics. Weather, if you use it, sends an approximate location to MET Norway. Updates are checked on GitHub.

---

## 🔧 Building from Source

### Prerequisites
- macOS 14.0 or later
- Xcode 15.4 or later

### Build Instructions

1. Clone the repository:
   ```bash
   git clone https://github.com/bekhruzmd/hum.git
   cd hum
   ```

2. Open the Xcode project:
   ```bash
   open Hum.xcodeproj
   ```

3. Select the **Hum** scheme and press `Cmd + R` to compile and run. To execute the automated test suite, press `Cmd + U`.

---

## 🤝 Contributing

Contributions are welcome. Feel free to submit issues, propose features, or open pull requests. Please review [CONTRIBUTING.md](CONTRIBUTING.md) for testing guidelines and development practices.

---

## 📑 Acknowledgments

- **[LRCLIB](https://lrclib.net)**: Community-driven synchronized lyrics database.
- **[NetEase Music](https://music.163.com)**: Comprehensive synchronized lyric resources for international tracks.
- **SwiftUI & Metal**: Apple frameworks powering native interface components and shader rendering.
- **[Liquid Glass Studio](https://github.com/iyinchao/liquid-glass-studio)** by Charles Yin (MIT): the refracting glass is ported from it.
- **[transitions.dev](https://transitions.dev)** by Jakub Antalik: timings and curves of the Settings transitions.

Hum is released under the [MIT License](LICENSE). Third-party credits are in [LICENSES.md](LICENSES.md).
