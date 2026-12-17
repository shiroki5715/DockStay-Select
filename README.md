<img src="Resources/AppIcon.png" width="112" alt="">

# DockStay Select

English · [日本語](README.ja.md)

Keep the macOS Dock on the display you choose, even when you reach the bottom of another screen.

**Free source preview** · macOS 13+ · Bottom Dock only · Japanese interface

![The pointer reaches the bottom of the right display while the Dock stays on the left.](docs/displays.svg)

**Keep your external monitor as the main display and your Dock on your MacBook.** Choose either screen from the menu bar, then bring the Dock there once.

DockStay Select never moves your pointer or changes your main display, Spaces or screen layout. If the selected screen disconnects, protection pauses and your choice is saved. If the Dock moves, bring it back manually.

## How it works

With Accessibility permission, the app checks where the Dock is and filters mouse movement along the exposed bottom **one point** of other screens. You can still cross a shared edge between vertically stacked displays. Hover effects on that narrow strip can be affected. Clicks, drags, scrolling and keystrokes are not filtered.

Display preferences and the selected display identifier stay on your Mac. The app does not save pointer paths, send analytics or make network requests. See [the event handler](Sources/App.swift) and [edge calculations](Sources/Geometry.swift).

## Build from source

You need Xcode Command Line Tools and a persistent code signing identity. This preview has no notarized download. To run the tests alone, use `scripts/test.sh`.

In Keychain Access, choose Certificate Assistant → Create a Certificate. Name it `DockStay Local Signing`, choose **Self Signed Root** and **Code Signing**, and keep the private key on your Mac. Alternatively, set `DOCKSTAY_SIGNING_IDENTITY` to your existing signing identity. Keep using the same identity for updates.

From the repository root, run these commands for a first install.

```sh
scripts/build.sh
scripts/install.sh
open "/Applications/DockStay Select.app"
```

## Get started

1. Quit any other Dock managers. If the original DockStay is running, Select pauses.
2. In System Settings → Privacy & Security → Accessibility, enable **DockStay Select**.
3. Click **状態を再確認** (Check again), then choose **固定先モニター** (Target display). The initial choice is the built-in display.
4. Move the pointer to the exposed bottom edge of that display until the Dock appears. Look for **固定中** (Active).

A dim icon means paused. Orange means action is needed and red means an error. The icon reflects the last check. If the Dock moves, bring it back manually and check again. Mirroring, an unidentified display or an unknown Dock position can pause protection. Reopen the app from Finder to recover hidden controls.

## Update or remove

For updates, rebuild and run `scripts/install.sh --update`. For a change of signing identity, see the [migration notes](README.ja.md#更新削除).

**ログイン時に起動** (Launch at login) is off by default. Turning it off leaves the app running. **DockStay Selectを終了** (Quit) stops filtering without changing that preference.

To uninstall, disable launch at login, quit, then move DockStay Select from Applications to the Trash. You can also remove its Accessibility entry and `~/Library/Application Support/DockStaySelect`. Leave the original DockStay intact.

## Feedback

Include your macOS version, display layout, Dock settings and steps to reproduce. Omit serial numbers and personal details. Long-running use and display changes across different Macs still need testing. See [verification notes in Japanese](docs/VERIFICATION.md).

[MIT License](LICENSE)
