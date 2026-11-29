#!/usr/bin/env python3
"""
Static & structural pre-build verifier for the Auric iOS project.
Verifies:
1. AppIcon.png exists and is a valid 1024x1024 8-bit/color RGB PNG (no alpha channel).
2. All Swift files in ios/Auric have balanced delimiters ({}, (), []) ignoring string literals and comments.
3. No known deprecated/broken API calls or mismatched symbols remain.
"""

import re
import struct
import sys
from pathlib import Path


def strip_swift_comments_and_strings(source: str) -> str:
    # Remove multi-line strings """...""", single-line strings "...", block comments /*...*/, line comments //...
    pattern = re.compile(
        r'"""[\s\S]*?"""|"(?:\\.|[^"\\])*"|/\*[\s\S]*?\*/|//[^\n]*',
        re.MULTILINE,
    )
    return pattern.sub(lambda m: " " * len(m.group(0)), source)


def verify_app_icon(icon_path: Path) -> list[str]:
    errors: list[str] = []
    if not icon_path.exists():
        errors.append(f"Missing AppIcon PNG at {icon_path}")
        return errors

    data = icon_path.read_bytes()
    if len(data) < 32 or data[:8] != b"\x89PNG\r\n\x1a\n":
        errors.append(f"Invalid PNG signature in {icon_path}")
        return errors

    width, height, bit_depth, color_type = struct.unpack(">IIBB", data[16:26])
    if (width, height) != (1024, 1024):
        errors.append(f"AppIcon dimensions must be 1024x1024, got {width}x{height}")
    if bit_depth != 8 or color_type != 2:
        errors.append(f"AppIcon must be 8-bit RGB (color_type=2, no alpha), got bit_depth={bit_depth}, color_type={color_type}")
    return errors


def verify_swift_files(auric_dir: Path) -> list[str]:
    errors: list[str] = []
    swift_files = sorted(auric_dir.rglob("*.swift"))
    if not swift_files:
        errors.append(f"No .swift files found in {auric_dir}")
        return errors

    forbidden_patterns = [
        ("matchingPrefixIn:", "Use FTS5Pattern(matchingAllPrefixesIn:) instead of non-existent matchingPrefixIn:"),
        ("FTS5Pattern(rawPattern:", "Use FTS5Pattern(matchingAllPrefixesIn:) instead of non-existent FTS5Pattern(rawPattern:)"),
        ("?? (try ", "Swift nil-coalescing operator ?? is rethrows; do not put 'try' only on the RHS of ??"),
        ("?? try ", "Swift nil-coalescing operator ?? is rethrows; do not put 'try' only on the RHS of ??"),
        ("MusicBrainzCandidate", "Use MusicBrainzLookupCandidate instead of non-existent MusicBrainzCandidate"),
        ("showsRouteButton", "MPVolumeView.showsRouteButton is deprecated; omit it"),
        ("ArtworkCache.shared.store(", "Use ArtworkCache.shared.storeArtworkData(_:) instead"),
    ]

    pairs = {"{": "}", "(": ")", "[": "]"}
    closing = {v: k for k, v in pairs.items()}

    for sf in swift_files:
        raw = sf.read_text(encoding="utf-8")
        for pat, msg in forbidden_patterns:
            if pat in raw:
                errors.append(f"{sf}: Found '{pat}' -> {msg}")

        cleaned = strip_swift_comments_and_strings(raw)
        stack: list[tuple[str, int]] = []
        for idx, ch in enumerate(cleaned):
            if ch in pairs:
                line_no = raw.count("\n", 0, idx) + 1
                stack.append((ch, line_no))
            elif ch in closing:
                line_no = raw.count("\n", 0, idx) + 1
                if not stack or stack[-1][0] != closing[ch]:
                    errors.append(f"{sf}:{line_no}: Unmatched closing '{ch}'")
                    break
                stack.pop()
        if stack:
            open_ch, open_line = stack[-1]
            errors.append(f"{sf}:{open_line}: Unclosed '{open_ch}'")

    # Guard against duplicate top-level types across all Swift files and duplicate methods within a file
    top_level_types: dict[str, tuple[Path, int]] = {}
    type_decl_re = re.compile(r"^(?:public\s+|internal\s+|final\s+)*(?:struct|class|enum|actor|protocol)\s+([A-Za-z_][A-Za-z0-9_]*)\b")
    func_decl_re = re.compile(r"^\s{4}(?:@MainActor\s+)?(?:private\s+|internal\s+|public\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*\s*\([^)]*\))")

    for sf in swift_files:
        raw = sf.read_text(encoding="utf-8")
        cleaned_lines = strip_swift_comments_and_strings(raw).splitlines()
        raw_lines = raw.splitlines()
        seen_funcs_in_type: dict[str, int] = {}
        current_top_type: str | None = None

        for line_idx, line in enumerate(cleaned_lines, start=1):
            m_type = type_decl_re.match(line)
            if m_type:
                tname = m_type.group(1)
                current_top_type = tname
                seen_funcs_in_type = {}
                if tname in top_level_types:
                    prev_path, prev_line = top_level_types[tname]
                    errors.append(
                        f"{sf}:{line_idx}: Duplicate top-level type '{tname}' (already declared at {prev_path}:{prev_line})"
                    )
                else:
                    top_level_types[tname] = (sf, line_idx)

            m_func = func_decl_re.match(raw_lines[line_idx - 1])
            if m_func and current_top_type:
                sig = re.sub(r"\s+", " ", m_func.group(1).strip())
                if sig in seen_funcs_in_type:
                    errors.append(
                        f"{sf}:{line_idx}: Duplicate function declaration '{sig}' in '{current_top_type}' (first declared at line {seen_funcs_in_type[sig]})"
                    )
                else:
                    seen_funcs_in_type[sig] = line_idx

    print(f"✓ Audited {len(swift_files)} Swift source files in {auric_dir}")
    return errors


def verify_project_yml(project_yml: Path) -> list[str]:
    errors: list[str] = []
    if not project_yml.exists():
        errors.append(f"Missing XcodeGen configuration at {project_yml}")
        return errors
    content = project_yml.read_text(encoding="utf-8")
    if "bundleIdPrefix: com.paidguy" not in content:
        errors.append("ios/project.yml must specify 'bundleIdPrefix: com.paidguy'")
    if "APP_BUNDLE_ID: com.paidguy.auric" not in content:
        errors.append("ios/project.yml must specify 'APP_BUNDLE_ID: com.paidguy.auric'")
    if '"Resources/Info.plist"' not in content and "'Resources/Info.plist'" not in content:
        errors.append("ios/project.yml must exclude Resources/Info.plist from target sources to prevent unexpanded Info.plist copy")
    if "\n    resources:\n" in content:
        errors.append("ios/project.yml contains invalid top-level 'resources:' target key; let 'sources:' handle Assets.xcassets")
    if "CFBundlePackageType: APPL" not in content:
        errors.append("ios/project.yml must explicitly set 'CFBundlePackageType: APPL'")
    return errors


def verify_info_plist(plist_path: Path) -> list[str]:
    import plistlib

    errors: list[str] = []
    if not plist_path.exists():
        errors.append(f"Missing Info.plist at {plist_path}")
        return errors
    try:
        with plist_path.open("rb") as f:
            pl = plistlib.load(f)
    except Exception as exc:
        errors.append(f"Invalid XML in {plist_path}: {exc}")
        return errors

    if pl.get("CFBundlePackageType") != "APPL":
        errors.append(f"Info.plist CFBundlePackageType must be 'APPL', got {pl.get('CFBundlePackageType')!r}")
    if pl.get("LSRequiresIPhoneOS") is not True:
        errors.append("Info.plist LSRequiresIPhoneOS must be true")
    if not pl.get("CFBundleExecutable"):
        errors.append("Info.plist must define CFBundleExecutable")
    if not pl.get("CFBundleIdentifier"):
        errors.append("Info.plist must define CFBundleIdentifier")
    return errors


def verify_ipa_packaging(repo_root: Path) -> list[str]:
    errors: list[str] = []
    workflow = repo_root / ".github" / "workflows" / "build-ios.yml"
    packager = repo_root / "ios" / "scripts" / "package_ipa.sh"
    builder = repo_root / "ios" / "scripts" / "build_clean_ipa.py"
    marmelroy_verifier = repo_root / "ios" / "scripts" / "verify_with_marmelroy_zip.sh"

    if not packager.exists():
        errors.append(f"Missing IPA packaging script at {packager}")
    else:
        pkg_text = packager.read_text(encoding="utf-8")
        if "codesign --force --sign - --timestamp=none" not in pkg_text:
            errors.append("package_ipa.sh must apply a clean ad-hoc code signature ('codesign --force --sign - --timestamp=none') for sideloader & installd compatibility")
        if "*.bundle" not in pkg_text:
            errors.append("package_ipa.sh must flatten/remove code-less SwiftPM *.bundle directories (e.g. GRDB_GRDB.bundle)")
    if not builder.exists():
        errors.append(f"Missing PKZIP 2.0 IPA builder at {builder}")
    else:
        builder_text = builder.read_text(encoding="utf-8")
        if '"_CodeSignature"' in builder_text:
            errors.append("build_clean_ipa.py must NOT forbid '_CodeSignature' (required for ad-hoc signed install-ready IPAs)")
    if not marmelroy_verifier.exists():
        errors.append(f"Missing live marmelroy/Zip verifier script at {marmelroy_verifier}")
    if workflow.exists():
        wf_text = workflow.read_text(encoding="utf-8")
        if "--sequesterRsrc" in wf_text:
            errors.append("build-ios.yml must NOT use 'ditto --sequesterRsrc' (injects __MACOSX AppleDouble entries that corrupt IPAs)")
        if "continue-on-error: true" in wf_text:
            errors.append("build-ios.yml must NOT set 'continue-on-error: true' (can silently serve stale/corrupted Auric.ipa releases)")
        if "--clobber" not in wf_text:
            errors.append("build-ios.yml must overwrite GitHub Release assets with 'gh release upload ... --clobber'")
        if "verify_with_marmelroy_zip.sh" not in wf_text:
            errors.append("build-ios.yml must run live marmelroy/Zip verification via verify_with_marmelroy_zip.sh")
    return errors


def verify_markdown_links(repo_root: Path) -> list[str]:
    errors: list[str] = []
    md_files = sorted(
        p for p in repo_root.rglob("*.md")
        if "node_modules" not in p.parts and ".git" not in p.parts
    )
    link_re = re.compile(r'(?:\[[^\]]*\]\(([^)]+)\)|src="([^"]+)")')
    for md in md_files:
        text = md.read_text(encoding="utf-8")
        for m in link_re.finditer(text):
            target = (m.group(1) or m.group(2) or "").strip()
            if not target or target.startswith(("http://", "https://", "mailto:", "#")):
                continue
            target_path = target.split("#")[0]
            if not target_path:
                continue
            resolved = (md.parent / target_path).resolve()
            if not resolved.exists():
                errors.append(
                    f"{md.relative_to(repo_root)}: Broken local link or missing asset '{target}'"
                )
    return errors


def main() -> int:
    repo_root = Path(__file__).resolve().parents[2]
    auric_dir = repo_root / "ios" / "Auric"
    project_yml = repo_root / "ios" / "project.yml"
    info_plist = auric_dir / "Resources" / "Info.plist"
    icon_path = auric_dir / "Resources" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon.png"

    errors = []
    errors.extend(verify_project_yml(project_yml))
    errors.extend(verify_info_plist(info_plist))
    errors.extend(verify_ipa_packaging(repo_root))
    errors.extend(verify_app_icon(icon_path))
    errors.extend(verify_swift_files(auric_dir))
    errors.extend(verify_markdown_links(repo_root))

    if errors:
        print("❌ Verification failed with errors:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print("✓ Verified bundle identifier: com.paidguy.auric")
    print("✓ Verified Info.plist, XcodeGen exclusions & clean IPA packaging pipeline")
    print("✓ Verified all Markdown documentation links & visual assets")
    print("✓ All iOS project verification checks passed!")
    return 0


if __name__ == "__main__":
    sys.exit(main())

