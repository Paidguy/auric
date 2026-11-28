## Summary

<!-- Briefly describe the changes introduced by this pull request and why they are needed. -->

## Related Issue

<!-- Link any related issue, e.g., Closes #12 -->

## Subsystem Affected

- [ ] Now Playing, Synced Lyrics & Playing Next Queue (`ios/Auric/UI/NowPlaying`)
- [ ] Library Organisation, Sorting & Playlists (`ios/Auric/UI/Library`, `ios/Auric/Library`)
- [ ] Audio DSP, Bit-Perfect Routing & 6-Band Parametric EQ (`ios/Auric/Audio`)
- [ ] FLAC / Tag Metadata, Artwork & GRDB SQLite Persistence (`ios/Auric/Metadata`, `ios/Auric/Persistence`)
- [ ] App Interface & Settings (`ios/Auric/UI/Settings`, `ios/Auric/UI/Components`)
- [ ] Build System, IPA Packaging & Documentation (`ios/project.yml`, `ios/scripts`, `.github/workflows`, `docs`)

## Pre-Merge Verification Checklist

- [ ] `python3 ios/scripts/verify_ios_project.py` passes with **0 errors**.
- [ ] Bundle identifier (`com.paidguy.auric`) and zero paid Apple Developer entitlements are preserved in `ios/project.yml`.
- [ ] UI changes adhere to **Auric's Apple Music iOS HIG & Liquid Glass design system** (`DesignSystem.swift`).
- [ ] No external secrets, telemetry trackers, or incompatible copyleft dependencies have been added.
- [ ] I agree that my contribution is licensed under the **[PolyForm Noncommercial License 1.0.0](../LICENSE)**.
