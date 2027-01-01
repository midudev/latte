<p align="center">
  <img src="media/icon.png" width="128" height="128" alt="Latte icon">
</p>

<h1 align="center">Latte</h1>

<p align="center">
  Keep your Mac awake, in style.<br>
  A menu bar app for macOS 26, in native SwiftUI with Liquid Glass.
</p>

<p align="center">
  <b>English</b> · <a href="README.es.md">Español</a>
</p>

<p align="center">
  <a href="media/latte-demo.mp4"><img src="media/poster.png" width="720" alt="Frame from the Latte video: the two modes, with the panel in OLED mode"></a><br>
  <sub>▶ <a href="media/latte-demo.mp4">Watch the video</a> (0:46)</sub>
</p>

## What it does

Click the cup in the menu bar and your Mac stays awake. You choose for how long and how:

| | Mac sleep | Screen saver | Display |
| --- | --- | --- | --- |
| **Display on** | Blocked | Blocked | Always on |
| **OLED mode** | Blocked | Runs | Turns off when macOS says so |

**OLED mode** is for downloads, builds, renders or music: your Mac keeps working while the screen rests, with no burn-in on OLED panels.

<p align="center">
  <img src="media/panels.png" width="640" alt="The Latte panel with the display on and in OLED mode">
</p>

- **Quick durations**: no limit, 15 min to 8 h, “until…” a set time, and +15 min to extend.
- **Time left** on the dial and next to the menu bar icon.
- **Global shortcut** (⌃⌥⌘L) from any app, no accessibility permissions needed.
- **Automatic** while the apps you choose are open: Keynote, Zoom, OBS…
- **While Claude works**: detects Claude Code (terminal or app) and Claude app replies, and offers to keep your Mac awake until it finishes, plus 15 min just in case. Or turns on by itself, if you prefer.
- **Low battery**: pauses below 20% and lets you know.
- **Lightweight**: 0% CPU at idle and about 13 MB of memory.
- **In English and Spanish**, following your system language.

Under the hood it uses the same IOKit assertions as `caffeinate` (check with `pmset -g assertions`).

## Install

Download the DMG from the [latest release](https://github.com/midudev/latte/releases/latest), open it and drag Latte to Applications. Requires macOS 26, on Apple silicon or Intel.

To build it from source you need Xcode 26: `make install` builds it, copies it to `/Applications`, opens it and adds it to your login items.

<sub>The video’s music uses samples from VCSL (CC0) and FluidR3_GM by Frank Wen (CC BY 3.0).</sub>
