# Auric iOS (`com.paidguy.auric`) — Native Swift & SwiftUI Target

This directory contains the native iOS 17.0+ **Swift 5 + SwiftUI** source code, XcodeGen project specification (`project.yml`), and zero-dependency build verification scripts for **Auric** (`com.paidguy.auric`), maintained by **paidguy** under the [PolyForm Noncommercial License 1.0.0](../LICENSE).

---

## 1. Application Identity & Configuration

| Property | Value |
| :--- | :--- |
| **Display Name** | `Auric` |
| **Bundle Identifier** | `com.paidguy.auric` |
| **Bundle ID Prefix** | `com.paidguy` |
| **Marketing Version** | `1.0.0` (`Build 1`) |
| **Deployment Target** | `iOS 17.0+` (Universal iPhone & iPad) |
| **Swift Version** | `5.0+` |
| **Database Dependency** | `GRDB.swift` (`from: 6.29.3`, MIT License) |
| **License** | [PolyForm Noncommercial License 1.0.0](../LICENSE) |

---

## 2. Pre-Build Verification & Icon Generation

Before running `xcodegen` or opening Xcode, run the zero-dependency Python verification scripts from the repository root:

```bash
# Generate the 1024x1024 8-bit RGB AppIcon.png (no external pip libraries required)
python3 ios/scripts/generate_icon.py

# Verify Swift syntax delimiters, forbidden API patterns, AppIcon format, and com.paidguy.auric Bundle ID
python3 ios/scripts/verify_ios_project.py
```

---

## 3. Generating `Auric.xcodeproj` with XcodeGen

```bash
cd ios
xcodegen generate
open Auric.xcodeproj
```

---

## 4. Unsigned `.ipa` Packaging & Free Apple ID Sideloading

- See **[../docs/BUILD_AND_INSTALLATION.md](../docs/BUILD_AND_INSTALLATION.md)** for full instructions on downloading the automated `Auric.ipa` from GitHub Actions and installing it via **AltStore**, **SideStore**, or **Sideloadly**.
- See **[../docs/TROUBLESHOOTING.md](../docs/TROUBLESHOOTING.md)** for USB-C DAC bit-perfect sample-rate switching and security-scoped folder troubleshooting.
