# Troubleshooting & Diagnostics Guide

This guide covers common issues and solutions when building, sideloading, or using **Auric** (`com.paidguy.auric`).

---

## 1. iOS Build & XcodeGen Diagnostics

### Issue: `Missing AppIcon PNG` or `AssetCatalog compiler error: AppIcon has alpha channel`
- **Cause**: iOS asset catalog compilation requires a `1024×1024` 8-bit RGB PNG **without** an alpha channel (`color_type = 2`).
- **Solution**: Run the zero-dependency icon generator before generating the Xcode project:
  ```bash
  python3 ios/scripts/generate_icon.py
  python3 ios/scripts/verify_ios_project.py
  ```

### Issue: `xcodegen: command not found` on macOS
- **Cause**: `Auric.xcodeproj` is generated deterministically from `ios/project.yml` so merge conflicts in `.pbxproj` files never occur.
- **Solution**: Install XcodeGen via Homebrew and generate the project:
  ```bash
  brew install xcodegen
  cd ios && xcodegen generate
  ```

### Issue: Inspecting GitHub Actions Build Failures
- If the **Build iOS IPA** workflow fails on a fork, open the failed workflow run in the **Actions** tab and scroll down to the **Job Summary**. The workflow automatically extracts the last 80 compiler error lines (`error:`, `fatal error:`, `Undefined symbols`) from `ios/build.log`.

---

## 2. Sideloading & Device Installation

### Issue: `Zip.ZipError error 1` or Corrupt Archive in Feather / KSign / ESign
- **Cause**: Downloading a GitHub Actions artifact zip without extracting the outer `.zip` wrapper first, or Safari serving a cached old `.ipa` file.
- **Solution**:
  1. Always download **`Auric.ipa`** or the build-numbered **`Auric-b<N>.ipa`** directly from the [**Latest Release**](https://github.com/paidguy/auric/releases/latest) page.
  2. Every release `.ipa` is verified in CI by running `ios/scripts/verify_with_marmelroy_zip.sh` against the live `marmelroy/Zip` v2.1.2 library.

### Issue: `"Untrusted Developer"` Popup When Launching Auric
- **Solution**: On your iPhone or iPad, open **Settings → General → VPN & Device Management**, tap your Apple ID under *Developer App*, and tap **Trust**.

### Issue: `"Developer Mode Required"` on iOS 17 / 18 / 26
- **Solution**: Open **Settings → Privacy & Security → Developer Mode**, toggle it **ON**, restart your device, and tap **Turn On** on the post-boot prompt.

### Issue: App Stops Opening After 7 Days (Free Apple ID)
- **Cause**: Free Apple Developer provisioning profiles expire after 7 days.
- **Solution**: Re-sign `Auric.ipa` using AltStore, SideStore, or Sideloadly **without deleting the app first**. All your watched folders, security-scoped bookmarks, playlists, custom sort orders, EQ presets, and SQLite database remain intact.

---

## 3. External USB-C DAC & Bit-Perfect Audio Routing

### Issue: External USB-C DAC Does Not Switch Sample Rate Automatically
- **Checklist**:
  1. Ensure **Bit-Perfect DAC Mode** is enabled in **Settings → Audio & Playback** (or inside the **Equalizer** sheet accessible from Now Playing).
  2. Connect your USB-C DAC **directly** (or via an Apple USB-C Digital AV / Camera Adapter) rather than through a Bluetooth transmitter.
  3. Tap the centered **Lossless / Hi-Res Lossless** badge on the Now Playing sheet to open the **Signal Path Inspector** (`SignalPathSheetView`) and verify that the Output stage reports your USB DAC and native sample rate (`44.1`–`192 kHz`).
  4. Note that AirPlay and Bluetooth (`AAC`) resample audio at the iOS system layer; bit-perfect sample-rate switching requires a wired USB-C / Lightning DAC or compatible hardware interface.

### Issue: 6-Band Parametric EQ Sliders or Crossfade Have No Audible Effect
- **Cause**: When **Bit-Perfect DAC Mode** is enabled, Auric intentionally bypasses all software DSP (including the 6-band Parametric EQ, ReplayGain, and Crossfade) to preserve bit-exact PCM output at `0.0 dBFS`.
- **Solution**: Toggle **Bit-Perfect DAC Mode** **OFF** in **Settings → Audio & Playback** to activate the 6-band Parametric EQ, ReplayGain, and Crossfade processing chain.

---

## 4. Library Scanning, Sorting & Synced Lyrics

### Issue: External Folder Files Show as Unavailable After Reboot
- **Cause**: If an external USB-C drive was unplugged or moved in the iOS `Files` app, the security-scoped bookmark may need to be re-mounted.
- **Solution**: Reconnect the USB-C drive or open **Settings → Library & Folders** and tap **Rescan All Watched Folders**.

### Issue: Reordering Tracks by Drag-and-Drop Inside a Playlist Is Disabled
- **Cause**: Manual drag-and-drop track reordering inside a playlist is active when the playlist's sort order is set to **Custom Order**. When viewing a playlist sorted by Title, Artist, Album, Duration, Date Added, or Track Number, Auric displays a non-destructive sorted view without overwriting your manual sequence.
- **Solution**: Tap the sort menu (`↑↓`) in the playlist toolbar and select **Custom Order** (or tap **Reorder**) to drag and reorder tracks manually.

### Issue: Sidecar `.lrc` or `.ttml` Lyrics Are Not Detected Automatically
- **Solution**: Ensure the `.ttml` or `.lrc` file sits in the **same directory** as the audio file and shares the **exact same base filename** (for example, `01 - Track Title.flac` and `01 - Track Title.lrc`).
