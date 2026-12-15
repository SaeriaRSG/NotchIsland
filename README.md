<div align="center">

<img src="images/icon.png" width="128" alt="Notch Island icon">

# Notch Island

**Your MacBook's notch, turned into a Dynamic Island.**

Music, calls, timers, AirPods, downloads, notifications and more, right where the notch is.<br>
Native, lightweight, free, and the source code is right here.

[**Download for macOS**](https://github.com/SaeriaRSG/NotchIsland/releases/latest/download/NotchIsland.dmg) · [All releases](https://github.com/SaeriaRSG/NotchIsland/releases) · [Website](https://saeriarsg.github.io/NotchIsland/) · [Support the project](#support)

macOS 13 Ventura or later · Apple Silicon and Intel · English and French

<br>

<img src="images/macbook.png" alt="Notch Island open on a MacBook Pro, showing the music player in Liquid Glass">

</div>

## What it does

The notch on a MacBook is dead space. Notch Island covers it with a black island that stays invisible until something happens, then grows to show it, the way the Dynamic Island does on iPhone.

<img src="images/states.png" alt="The three states of the island: idle, compact and expanded">

- **Idle**: nothing at all, or the information you pick on each side of the notch (clock, date, battery, next meeting, CPU, memory, weather, reminders).
- **Compact**: the activity in progress, with a second one in a small bubble next to it.
- **Expanded**: hover the notch, click it, or press <kbd>⌥</kbd><kbd>⌘</kbd><kbd>N</kbd> to open the full panel with its controls.

A short click opens the app behind the activity. A long press expands the island.

## Make it yours

A theme is a **material** plus an optional **colour**. Around the notch the island always stays black, so the notch itself never shows; colour, glass and outline only appear further away and fade into it.

<img src="images/themes.png" alt="Six themes: matte black, frosted glass and Liquid Glass, with and without colour">

| Material | What you get |
|---|---|
| **Matte black** | The classic look, plain or washed with a two-tone gradient. |
| **Frosted glass** | Apple's standard materials in four thicknesses, from ultra-thin to thick. |
| **Liquid Glass** | A real glass lens on macOS 26: sharp in the middle, bending what's behind it along the edges. |

Ten gradients are built in, plus three that follow you: your system accent colour, the artwork of the song that's playing, or your own two-colour gradient. Sliders cover colour strength, glass transparency and dark tint, a glowing outline, and how far the fade to black reaches.

<img src="images/hero.png" alt="Close-up of the island in Liquid Glass, refracting the wallpaper behind it">

## Everything the island can show

**Media**
- Artwork, title, artist, progress and ⏮ ⏯ ⏭ controls for Music, Spotify and anything playing in Safari, Chrome and other browsers.
- Animated bars tinted by the artwork in compact mode.
- Steps aside when the video is already on screen, and comes back when you switch tab or app.

**Calls, camera and microphone**
- Green and orange dots when the camera or microphone is in use, and the name of the app using the mic (macOS 14.4 or later).
- One button to mute the microphone for every app during a call. It's switched back on when the call ends.

**Your Mac**
- Volume and brightness in the island, optionally replacing the macOS bubble.
- Charger plugged in, low battery at 20% and 10%, fully charged.
- AirPods connecting, with the battery of each bud and the case.
- Alerts when the Mac runs hot or the disk is almost full.
- Focus mode and unlock animations.
- A "Stay awake" button to keep the display on for 15 minutes to forever.

**Your day**
- Next Calendar meeting with a countdown and a Join button (Teams, Zoom, Meet…).
- Today's reminders, tickable without opening Reminders.
- Timer and stopwatch with presets, a progress ring, sound and haptics.
- Weather for the city you choose, with no account and no location access.

**Tools**
- A file shelf: drop files on the notch, drag them back out, or send them with AirDrop.
- Downloads in progress from Safari, Chrome, Edge and Firefox, then a shortcut to the finished file.
- Clipboard history for your last five copied texts, kept in memory only.
- Notifications from Messages, Mail, Slack, WhatsApp, Teams and others.

You decide what appears. A running activity always shows; everything else can be switched off, app by app if you like.

## Settings that stay out of your way

Five tabs, one per subject: the notch, the menu bar background, the theme, the widgets, and general options. The theme tab previews your choices live, with the real materials.

<table>
<tr>
<td><img src="images/settings-theme.png" alt="Theme settings with a live preview"></td>
<td><img src="images/settings-notch.png" alt="Notch settings"></td>
</tr>
</table>

The menu bar around the notch can be dressed too: a horizontal or vertical gradient, a virtual bezel, smoked glass, or soft curves that melt the notch into the bar.

## Install

1. [Download `NotchIsland.dmg`](https://github.com/SaeriaRSG/NotchIsland/releases/latest/download/NotchIsland.dmg) and open it.
2. Drag **Notch Island** into **Applications**.
3. Launch it. The settings open on first launch, and an icon appears in the menu bar.

> **First launch.** Notch Island isn't distributed through the App Store and isn't notarised by Apple, so macOS will ask you to confirm. Right-click the app and choose **Open**, or go to **System Settings → Privacy & Security** and click **Open Anyway**.

Updates are built in: the app checks once a day, and one click downloads and installs the new version, after verifying it comes from the same developer.

### Permissions

Everything works out of the box. A few features ask for access the first time you turn them on, and each one is optional:

| Permission | Used for |
|---|---|
| Accessibility | Replacing the macOS volume and brightness bubble |
| Calendar and Reminders | Next meeting and today's reminders |
| Bluetooth | AirPods connection and battery |
| Full Disk Access | Notifications and Focus mode |

### Privacy

Notch Island has no account, no analytics and no tracking. It reaches the internet for three things only: checking GitHub for updates, fetching cover art from Spotify when Spotify is playing, and, if you enter a city, asking Open-Meteo for its weather.

## Build it yourself

The source code is in this repository: Swift and SwiftUI, Swift Package Manager, no external dependency. With the Xcode Command Line Tools installed:

```bash
git clone https://github.com/SaeriaRSG/NotchIsland.git
cd NotchIsland
bash build.sh --install
```

[BUILD.md](BUILD.md) has the details (in French) and a tour of the code. Read the [license](#license) first: personal and noncommercial use only.

## Requirements

- macOS 13 Ventura or later.
- Built for MacBooks with a notch. It also runs on other Macs and external displays, where the island stays hidden until there's something to show.
- Liquid Glass needs macOS 26. Earlier versions get a close imitation.

## A word from the maker

I'm a small vibe coder. I believe AI is finally letting creative people turn their ideas into real things, and Notch Island is one of mine.

But AI and tokens aren't free. The app is, and it will stay that way, which is exactly why I ask one thing in return: please don't take this project and resell it. A lot of my time, and a lot of tokens, went into it.

## Support

Notch Island is free and will stay free forever. If you'd like to support me with a tip or a coffee, I'd be very grateful.

[**Donate with PayPal**](https://paypal.me/bryankawala)

Found a bug or have an idea? [Open an issue](https://github.com/SaeriaRSG/NotchIsland/issues).

## License

The source code of Notch Island is available under the [PolyForm Noncommercial License 1.0.0](LICENSE.md). You can read it, use it for yourself, modify it and share your changes, as long as it is not for commercial purposes. **Any commercial use is forbidden.**

This is a source-available license, not an open source license as defined by the OSI. The Notch Island name and icon are not covered by it. © 2026 SaeriaRSG.
