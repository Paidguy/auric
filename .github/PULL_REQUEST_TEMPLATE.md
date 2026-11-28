## Summary

<!-- Briefly describe the changes introduced by this pull request and why they are needed. -->

## Related Issue

<!-- Link any related issue, e.g., Closes #12 -->

## Subsystem Affected

- [ ] Native iOS App (`/ios/Auric` — `com.paidguy.auric`)
- [ ] Interactive Web Audio Studio Companion (`/src` — `@paidguy/auric`)
- [ ] Audio DSP / 6-Band Parametric EQ / Signal Path Inspector
- [ ] Lyrics / Metadata Waterfall Engine
- [ ] Build System / CI Workflows / Documentation

## Pre-Merge Verification Checklist

- [ ] `npm run verify` (`tsc --noEmit`, `vite build`, and `python3 ios/scripts/verify_ios_project.py`) passes with **0 errors**.
- [ ] Bundle identifier (`com.paidguy.auric`) and zero paid Apple Developer entitlements are preserved in `ios/project.yml`.
- [ ] UI changes strictly adhere to **Auric's Apple Music iOS HIG design system** (`.insetGrouped` rounded tables, `51×31px` iOS capsule switches, Apple Music Red `#FA2D48` accent, and clean typography).
- [ ] No external secrets, telemetry trackers, or incompatible copyleft dependencies have been added.
- [ ] I agree that my contribution is licensed under the **[PolyForm Noncommercial License 1.0.0](./LICENSE)**.
