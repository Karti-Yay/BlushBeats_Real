# BlushBeats 🎀
Audio-reactive wallpaper for macOS 13+. The heart pulses with bass, ribbons bend with mids, stars twinkle with treble.

## Build without admin rights
**A. Tools already installed** (check: `xcrun swiftc --version`). In Terminal, inside this folder:

    sh build.sh

The app appears in `build/`. You can drag it to `~/Applications`.

**B. No tools installed.** Installing Xcode or Command Line Tools normally needs an admin password. Instead, build in the cloud:
1. Create a GitHub repository and upload these files, including the hidden `.github` folder (Cmd+Shift+. shows it).
2. Open Actions, run **build**, and download the BlushBeats artifact. Unzip until you see `BlushBeats.app`.
3. macOS blocks unnotarized downloads. For this app you built yourself: `xattr -dr com.apple.quarantine ~/Downloads/BlushBeats.app`

The cloud build targets Apple silicon. A school or work Mac may block unapproved apps; ask IT in that case.

## Xcode (if you have it)
1. New Project > macOS > App (name BlushBeats).
2. Delete the template Swift files, then add the three files in `Sources`.
3. Build Settings: Swift Language Version 5; Default Actor Isolation `nonisolated` (if shown).
4. Info: add `Privacy - Microphone Usage Description`, and `Application is agent (UIElement)` = YES.
5. Signing: "Sign to Run Locally". Under App Sandbox / Hardened Runtime, tick **Audio Input**.
6. Press Cmd+R.

## Permissions
- **Microphone** only. Click Allow on first launch (later: System Settings > Privacy & Security > Microphone). Audio is never saved or sent.
- macOS shows an orange dot while the mic is on. Pause turns it off.
- It hears your speakers through the mic, so it will **not** react to headphone audio.
- No Screen Recording or Accessibility permission. Rebuilding may make macOS ask for the mic again.

## Using it
Click 🎀 for pause, overlay mode, theme, sensitivity and quit. Clicks pass through to icons and windows.

## Performance
Renders at 1x resolution; 60 fps with sound, 20 fps after 3 s of quiet, no drawing when covered. A noisy room may keep it at 60 fps: choose Soft.
