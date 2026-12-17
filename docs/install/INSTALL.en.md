# Install DockStay Select

**0.1 build 7 · Test build** — Apple silicon, macOS 13 or later, extended displays and the standard Dock at the bottom. The app interface is in Japanese.

> This guide is for a first install. The app is self-signed and has not been notarized by Apple. macOS may block it. Stop if you can’t verify the source and integrity of the file. If you already have Select installed, don’t overwrite it using these steps.

Figures 1–3 are illustrations. Labels and layout vary by macOS version. Figure 4 shows the app’s settings with sample values.

[日本語](INSTALL.ja.md) · [Build from source](../../README.md)

## 1　Copy the app to Applications

Quit any other Dock managers. Double-click the DMG you received. Drag **DockStay Select.app** onto the **Applications** folder.

![Drag DockStay Select from the disk image to Applications](images/en-1.png)

Once copying finishes, eject the disk image. Open DockStay Select from Applications in Finder. If it opens, skip to step 3.

## 2　Only if macOS can’t verify the developer

**Stop if macOS reports damage, malware or a risk of harm to your Mac.** Only follow this step for a developer verification or notarization warning, and only if you trust the source and are certain the app hasn’t been tampered with.

Right after trying to open the app, go to System Settings → Privacy & Security. Scroll down, confirm that the message names DockStay Select, then click **Open Anyway**. Authenticate if prompted and confirm with **Open**.

![Check the app name next to Open Anyway in Privacy & Security](images/en-2.png)

If the button is missing, try opening the app from Applications once more and check again. Stop if it still doesn’t appear. Managed Macs may restrict this option. Leave Gatekeeper enabled. [Apple’s guidance](https://support.apple.com/en-us/102445)

## 3　Allow Accessibility access

Select uses this permission to locate the Dock and filter mouse movement at the bottom of other displays. Grant it only if you trust the app.

Go to System Settings → Privacy & Security → **Accessibility**. Turn on **DockStay Select**. If it’s missing, click **+** and select DockStay Select in Applications.

![Enable DockStay Select in Accessibility or use the plus button to add it](images/en-3.png)

## 4　Choose the display for your Dock

Return to Select. Click **状態を再確認** (Check again) at the bottom left. Choose your display from **固定先モニター** (Target display). If you can’t find the settings window, reopen the app from Finder.

![Sample Japanese settings with the built-in display selected and protection active](images/settings.png)

Move your pointer to the bottom of that display where there’s no other screen directly below. Wait for the Dock to appear. Look for **固定中** (Active) and the display name at the top. If the status hasn’t changed, click **状態を再確認** again.

If you see **のみ接続中** (Only display connected), the selected screen is the only one connected. Select stops monitoring mouse movement until another display is available.

## Using Select

Select doesn’t move the Dock for you. If it moves, bring it back as in step 4. Unplugging the selected display pauses protection and preserves your choice. Hover effects can be affected in the bottom one point of other displays.

Leave **ログイン時に起動** (Launch at login) off for your first test. Closing settings leaves Select running. Click **DockStay Selectを終了** (Quit) to stop it. To also prevent it from launching next time you log in, turn off Launch at login before quitting.
