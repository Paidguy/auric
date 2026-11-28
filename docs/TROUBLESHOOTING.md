# Troubleshooting & Diagnostics Guide

This guide covers common issues and solutions when building, sideloading, or using **Auric** (`com.paidguy.auric`).

---

## 1. iOS Build & XcodeGen Diagnostics

### Issue: `Missing AppIcon PNG` or `AssetCatalog compiler error: AppIcon has alpha channel`
- **Cause**: iOS App Store / Xcode asset catalog compilation requires a `1024×1024` 8-bit RGB PNG **without** an alpha channel (`color_type = 2`).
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
- If the **Build iOS IPA** workflow fails on a fork, open the failed workflow run in the **Actions** tab and scroll down to the **Job Summary**. The workflow automatically extracts the last 80 lines of `error:` / `fatal error:` / `Undefined symbols` from `ios/build.log`.

---

## 2. Sideloading & Device Installation

### Issue: `"Untrusted Developer"` Popup When Launching Auric
- **Solution**: On your iPhone or iPad, open **Settings → General → VPN & Device Management**, tap your Apple ID under *Developer App*, and tap **Trust**.

### Issue: `"Developer Mode Required"` on iOS 16 / 17 / 18+
- **Solution**: Open **Settings → Privacy & Security → Developer Mode**, toggle it **ON**, restart your device, and tap **Turn On** on the post-boot alert.

### Issue: App Stops Opening After 7 Days (Free Apple ID)
- **Cause**: Free Apple Developer provisioning profiles expire after 7 days.
- **Solution**: Re-sign `Auric.ipa` using AltStore, SideStore, or Sideloadly **without deleting the app first**. All your watched folders, security-scoped bookmarks, playlists, EQ presets, and SQLite database remain intact.

---

## 3. External USB-C DAC & Bit-Perfect Audio Routing

### Issue: External USB-C DAC Does Not Switch Sample Rate Automatically
- **Checklist**:
  1. Ensure **Bit-Perfect Mode** is enabled in **Settings → Audio Output, 6-Band EQ & Playback** (or via the **Audio DSP / Bit-Perfect** button at the bottom of the Now Playing sheet).
  2. Connect your USB-C DAC **directly** (or via an Apple USB-C Digital AV / Camera Adapter) rather than through a Bluetooth transmitter.
  3. Tap the centered **Lossless / Hi-Res Lossless** badge on the Now Playing sheet to open the **Signal Path Inspector** and verify that Node 3 reports your USB DAC and native sample rate (`44.1`–`192 kHz`).
  4. Note that AirPlay 2 and Bluetooth (`AAC`/`LDAC`) resample audio at the iOS system layer; bit-perfect sample-rate switching requires a wired USB-C / Lightning DAC or compatible hardware interface.

### Issue: Parametric EQ Sliders Have No Audible Effect
- **Cause**: When **Bit-Perfect Mode** is enabled, Auric intentionally bypasses all software DSP (including the 6-band Parametric EQ, AutoEq headphone curves, and ReplayGain) to preserve bit-exact PCM output.
- **Solution**: Toggle **Bit-Perfect Mode** **OFF** to activate the 64-bit 6-band Parametric EQ and AutoEq processing chain.

---

## 4. Library Scanning & Synced Lyrics

### Issue: External Folder Files Show as Unavailable After Reboot
- **Cause**: If an external USB-C drive was unplugged or moved in the iOS `Files` app, the security-scoped bookmark may need to be re-mounted.
- **Solution**: Reconnect the USB-C drive or open **Settings → On My iPhone & Watched Folders** and tap **Rescan All Watched Folders**.

### Issue: Sidecar `.lrc` or `.ttml` Lyrics Are Not Detected Automatically
- **Solution**: Ensure the `.ttml` or `.lrc` file sits in the **same directory** as the audio file and shares the **exact same base filename** (for example, `01 - Track Title.flac` and `01 - Track Title.lrc`). You can also adjust per-track timing offsets (`-2000 ms` to `+2000 ms`) or run the online **Lyrics Provider Waterfall** directly from the **Lyrics Studio** sheet.
