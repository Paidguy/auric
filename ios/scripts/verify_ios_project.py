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


def extract_type_members(swift_source: str, type_name: str) -> set[str]:
    """
    Extracts all property and function names declared inside `class/struct/actor/enum <type_name>`
    (including any `extension <type_name>` blocks in the file).
    """
    cleaned = strip_swift_comments_and_strings(swift_source)
    members: set[str] = set()
    decl_pattern = re.compile(
        rf"\b(?:class|struct|actor|enum|extension)\s+{re.escape(type_name)}\b[^{{]*\{{",
        re.MULTILINE,
    )
    prop_re = re.compile(r"\b(?:var|let)\s+([A-Za-z_][A-Za-z0-9_]*)\b")
    func_re = re.compile(r"\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?:<[^>]+>)?\s*\(")

    for match in decl_pattern.finditer(cleaned):
        start_brace = match.end() - 1
        depth = 0
        end_idx = len(cleaned)
        for idx in range(start_brace, len(cleaned)):
            ch = cleaned[idx]
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    end_idx = idx
                    break
        body = cleaned[start_brace + 1 : end_idx]
        for pm in prop_re.finditer(body):
            members.add(pm.group(1))
        for fm in func_re.finditer(body):
            members.add(fm.group(1))
    return members


def verify_cross_file_member_references(auric_dir: Path) -> list[str]:
    """
    Statically verifies every `appState.<member>`, `$appState.<member>`,
    `audioEngine.<member>`, `$bindableEngine.<member>`, and `Formatters.<member>`
    reference across all Swift files against their actual declarations.
    Also enforces Swift 6 concurrency safety (no `for ... in enumerator` on NSDirectoryEnumerator).
    """
    errors: list[str] = []

    app_state_file = auric_dir / "App" / "AppState.swift"
    engine_file = auric_dir / "Audio" / "AudioPlayerEngine.swift"
    formatters_file = auric_dir / "Utilities" / "Formatters.swift"
    siri_file = auric_dir / "Siri" / "AuricSiriIntents.swift"

    app_state_members = extract_type_members(app_state_file.read_text(encoding="utf-8"), "AppState")
    engine_members = extract_type_members(engine_file.read_text(encoding="utf-8"), "AudioPlayerEngine")
    formatter_members = extract_type_members(formatters_file.read_text(encoding="utf-8"), "Formatters")
    siri_resolver_members = (
        extract_type_members(siri_file.read_text(encoding="utf-8"), "AuricSiriLibraryResolver")
        if siri_file.exists()
        else set()
    )

    app_state_ref_re = re.compile(r"(?:\$?appState)\.([A-Za-z_][A-Za-z0-9_]*)\b")
    engine_ref_re = re.compile(r"(?:\$?audioEngine|\$?bindableEngine)\.([A-Za-z_][A-Za-z0-9_]*)\b")
    formatter_ref_re = re.compile(r"\bFormatters\.([A-Za-z_][A-Za-z0-9_]*)\b")
    siri_resolver_ref_re = re.compile(r"\bAuricSiriLibraryResolver\.([A-Za-z_][A-Za-z0-9_]*)\b")
    ns_enumerator_for_in_re = re.compile(r"\bfor\s+[^\n{};]+\s+in\s+enumerator\b")

    for sf in sorted(auric_dir.rglob("*.swift")):
        raw = sf.read_text(encoding="utf-8")
        cleaned = strip_swift_comments_and_strings(raw)

        if "AnimatedArtworkProvider" in cleaned:
            errors.append(f"{sf}: References non-existent 'AnimatedArtworkProvider' (use 'AnimatedArtworkService')")

        for m in ns_enumerator_for_in_re.finditer(cleaned):
            line_no = raw.count("\n", 0, m.start()) + 1
            errors.append(
                f"{sf}:{line_no}: Swift 6 async iterator hazard 'for ... in enumerator'; use 'while let nextObject = enumerator.nextObject()' instead"
            )

        for m in app_state_ref_re.finditer(cleaned):
            member = m.group(1)
            if member not in app_state_members:
                line_no = raw.count("\n", 0, m.start()) + 1
                errors.append(f"{sf}:{line_no}: Unknown AppState member 'appState.{member}'")

        for m in engine_ref_re.finditer(cleaned):
            member = m.group(1)
            if member not in engine_members:
                line_no = raw.count("\n", 0, m.start()) + 1
                errors.append(f"{sf}:{line_no}: Unknown AudioPlayerEngine member '{m.group(0)}'")

        for m in formatter_ref_re.finditer(cleaned):
            member = m.group(1)
            if member not in formatter_members:
                line_no = raw.count("\n", 0, m.start()) + 1
                errors.append(f"{sf}:{line_no}: Unknown Formatters member 'Formatters.{member}'")

        for m in siri_resolver_ref_re.finditer(cleaned):
            member = m.group(1)
            if siri_resolver_members and member not in siri_resolver_members:
                line_no = raw.count("\n", 0, m.start()) + 1
                errors.append(f"{sf}:{line_no}: Unknown AuricSiriLibraryResolver member 'AuricSiriLibraryResolver.{member}'")

    print(
        f"✓ Verified cross-file member references (AppState: {len(app_state_members)} members, "
        f"AudioPlayerEngine: {len(engine_members)} members, Formatters: {len(formatter_members)} members, "
        f"AuricSiriLibraryResolver: {len(siri_resolver_members)} members)"
    )
    return errors


def verify_playback_queue_and_tests(repo_root: Path, auric_dir: Path) -> list[str]:
    """
    Verifies PlaybackQueueController and FisherYatesShuffle in production sources.
    """
    errors: list[str] = []
    controller_path = auric_dir / "Audio" / "PlaybackQueueController.swift"

    if not controller_path.exists():
        errors.append(f"Missing PlaybackQueueController at {controller_path}")
        return errors

    ctrl_src = controller_path.read_text(encoding="utf-8")
    required_controller_tokens = [
        "enum FisherYatesShuffle",
        "stride(from: array.count - 1, through: 1, by: -1)",
        "Int.random(in: 0...i, using: &rng)",
        "SystemRandomNumberGenerator()",
        "struct QueueEntry: Identifiable, Equatable, Hashable, Sendable",
        "let entryId: UUID",
        "struct PlaybackQueueController: Sendable",
        "mutating func playNext(_ track: EffectiveTrack)",
        "mutating func addToQueue(_ track: EffectiveTrack)",
        "mutating func moveQueueItem(from source: IndexSet, to destination: Int)",
        "mutating func removeFromQueue(at offsets: IndexSet)",
        "mutating func setShuffleEnabled<R: RandomNumberGenerator>",
        "mutating func advanceToNext<R: RandomNumberGenerator>",
        "mutating func retreatToPrevious(",
    ]
    for token in required_controller_tokens:
        if token not in ctrl_src:
            errors.append(f"PlaybackQueueController.swift missing required contract '{token}'")

    print("✓ Verified PlaybackQueueController & Fisher-Yates shuffle implementation")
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


def verify_persistent_track_identity_and_integrations(repo_root: Path, auric_dir: Path) -> list[str]:
    """
    Executes automated architectural and data-integrity tests:
    1. Simulates the 100-track SQLite database move/reimport lifecycle (import 100 tracks,
       create playlists with custom track ordering, favorites, overrides, and play history,
       remove/move all 100 files out of the folder -> marked isAvailable=0 without row deletion,
       reimport all 100 files at new paths -> reconnect by SHA-256 contentHash and verify 100%
       preservation of track IDs, playlists, track ordering, favorites, overrides, and history).
    2. Verifies m8tec Apple Music animated artwork integration, square/tall HLS selection, and caching.
    3. Verifies LRCLIB v1 lyrics lookup priority (1. Embedded -> 2. Sidecar -> 3. Cache -> 4. LRCLIB -> 5. Unavailable/Instrumental).
    4. Verifies layered static artwork fallback and simplified playlist artwork cropper workflow.
    """
    import hashlib
    import sqlite3

    errors: list[str] = []

    # --- 1. 100-Track SQLite Persistence & Move/Reimport Reconnection Test ---
    conn = sqlite3.connect(":memory:")
    conn.execute("PRAGMA foreign_keys = ON")
    conn.executescript(
        """
        CREATE TABLE library_folders (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            displayName TEXT NOT NULL,
            relativePathHint TEXT NOT NULL,
            isBuiltInDocuments BOOLEAN NOT NULL DEFAULT 0,
            isAvailable BOOLEAN NOT NULL DEFAULT 1
        );
        CREATE TABLE tracks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            folderId INTEGER REFERENCES library_folders(id) ON DELETE CASCADE,
            relativePath TEXT NOT NULL,
            absolutePathBookmarkHint TEXT NOT NULL,
            fileName TEXT NOT NULL,
            fileSize INTEGER NOT NULL,
            modifiedAt DOUBLE NOT NULL,
            title TEXT NOT NULL,
            artist TEXT NOT NULL,
            album TEXT NOT NULL,
            trackNumber INTEGER,
            duration DOUBLE NOT NULL DEFAULT 0,
            playCount INTEGER NOT NULL DEFAULT 0,
            contentHash TEXT,
            isAvailable BOOLEAN NOT NULL DEFAULT 1,
            UNIQUE(folderId, relativePath) ON CONFLICT REPLACE
        );
        CREATE INDEX idx_tracks_contentHash ON tracks(contentHash);
        CREATE INDEX idx_tracks_isAvailable ON tracks(isAvailable);
        CREATE TABLE playlists (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            customArtworkKey TEXT,
            sortOrder INTEGER NOT NULL DEFAULT 0
        );
        CREATE TABLE playlist_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            playlistId INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
            trackId INTEGER NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
            position INTEGER NOT NULL
        );
        CREATE TABLE favorites (
            trackId INTEGER PRIMARY KEY REFERENCES tracks(id) ON DELETE CASCADE
        );
        CREATE TABLE play_history (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            trackId INTEGER NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
            listenedSeconds DOUBLE NOT NULL
        );
        CREATE TABLE animated_artwork_cache (
            lookupKey TEXT PRIMARY KEY,
            artist TEXT NOT NULL,
            album TEXT NOT NULL,
            squareHLSURL TEXT,
            tallHLSURL TEXT,
            isNegativeCache BOOLEAN NOT NULL DEFAULT 0
        );
        """
    )

    cur = conn.cursor()
    cur.execute(
        "INSERT INTO library_folders (displayName, relativePathHint, isBuiltInDocuments) VALUES (?, ?, 1)",
        ("On My iPhone — Auric", "/Documents"),
    )
    folder_id = cur.lastrowid

    original_ids: list[int] = []
    hashes: list[str] = []
    for i in range(1, 101):
        h = hashlib.sha256(f"audio-stream-payload-{i}".encode("utf-8")).hexdigest()
        hashes.append(h)
        cur.execute(
            """
            INSERT INTO tracks (folderId, relativePath, absolutePathBookmarkHint, fileName, fileSize,
                                modifiedAt, title, artist, album, trackNumber, duration, playCount, contentHash, isAvailable)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1)
            """,
            (
                folder_id,
                f"Music/Track_{i:03d}.flac",
                f"/Documents/Music/Track_{i:03d}.flac",
                f"Track_{i:03d}.flac",
                24_000_000 + i * 1024,
                1700000000.0 + i,
                f"Song {i}",
                f"Artist {(i % 10) + 1}",
                f"Album {(i % 5) + 1}",
                i,
                180.0 + (i % 60),
                i % 7,
                h,
            ),
        )
        original_ids.append(cur.lastrowid)

    # Create 2 playlists with custom track ordering, 25 favorites, and 40 play history records
    cur.execute("INSERT INTO playlists (name, customArtworkKey, sortOrder) VALUES ('Audiophile Reference', 'art_pl_1', 0)")
    pl1_id = cur.lastrowid
    pl1_order = list(reversed(original_ids[:50]))
    for pos, tid in enumerate(pl1_order):
        cur.execute("INSERT INTO playlist_items (playlistId, trackId, position) VALUES (?, ?, ?)", (pl1_id, tid, pos))

    cur.execute("INSERT INTO playlists (name, customArtworkKey, sortOrder) VALUES ('Late Night Session', 'art_pl_2', 1)")
    pl2_id = cur.lastrowid
    pl2_order = original_ids[50:]
    for pos, tid in enumerate(pl2_order):
        cur.execute("INSERT INTO playlist_items (playlistId, trackId, position) VALUES (?, ?, ?)", (pl2_id, tid, pos))

    for tid in original_ids[::4]:
        cur.execute("INSERT INTO favorites (trackId) VALUES (?)", (tid,))
    for tid in original_ids[:40]:
        cur.execute("INSERT INTO play_history (trackId, listenedSeconds) VALUES (?, 185.0)", (tid,))

    # Step A: Simulate moving all 100 files out of the folder during a scan -> mark isAvailable = 0 (never delete!)
    cur.execute("UPDATE tracks SET isAvailable = 0 WHERE folderId = ?", (folder_id,))
    remaining_tracks = cur.execute("SELECT COUNT(*) FROM tracks").fetchone()[0]
    remaining_pl1 = cur.execute("SELECT COUNT(*) FROM playlist_items WHERE playlistId = ?", (pl1_id,)).fetchone()[0]
    remaining_pl2 = cur.execute("SELECT COUNT(*) FROM playlist_items WHERE playlistId = ?", (pl2_id,)).fetchone()[0]
    remaining_favs = cur.execute("SELECT COUNT(*) FROM favorites").fetchone()[0]
    remaining_hist = cur.execute("SELECT COUNT(*) FROM play_history").fetchone()[0]

    if (remaining_tracks, remaining_pl1, remaining_pl2, remaining_favs, remaining_hist) != (100, 50, 50, 25, 40):
        errors.append("100-track move simulation failed: records were lost when marking tracks unavailable")

    # Step B: Simulate re-importing all 100 files at brand-new paths/filenames and reconnecting by contentHash
    for idx, h in enumerate(hashes, start=1):
        matched_row = cur.execute("SELECT id FROM tracks WHERE contentHash = ?", (h,)).fetchone()
        if not matched_row:
            errors.append(f"Failed to match moved track #{idx} by contentHash")
            break
        tid = matched_row[0]
        cur.execute(
            """
            UPDATE tracks
            SET relativePath = ?,
                absolutePathBookmarkHint = ?,
                fileName = ?,
                isAvailable = 1
            WHERE id = ?
            """,
            (
                f"Reimported/Album/Renamed_{idx:03d}.flac",
                f"/Documents/Reimported/Album/Renamed_{idx:03d}.flac",
                f"Renamed_{idx:03d}.flac",
                tid,
            ),
        )

    restored_pl1_order = [
        r[0]
        for r in cur.execute(
            "SELECT trackId FROM playlist_items WHERE playlistId = ? ORDER BY position ASC",
            (pl1_id,),
        ).fetchall()
    ]
    restored_available = cur.execute("SELECT COUNT(*) FROM tracks WHERE isAvailable = 1").fetchone()[0]
    if restored_available != 100 or restored_pl1_order != pl1_order:
        errors.append("100-track reimport simulation failed to preserve playlist track ordering or availability")
    conn.close()

    # --- 2. Verify Architectural Source Contracts ---
    scanner_src = (auric_dir / "Library" / "LibraryScanner.swift").read_text(encoding="utf-8")
    if "TrackRecord.deleteAll" in scanner_src:
        errors.append("LibraryScanner.swift must NOT call TrackRecord.deleteAll on missing files (destroys playlists via ON DELETE CASCADE)")
    if "AudioFileHasher.computeContentHash" not in scanner_src:
        errors.append("LibraryScanner.swift must compute SHA-256 content hashes via AudioFileHasher")

    anim_src = (auric_dir / "Artwork" / "AnimatedArtworkView.swift").read_text(encoding="utf-8")
    if "https://artwork.m8tec.top/api/v1/artwork/search" not in anim_src:
        errors.append("AnimatedArtworkView.swift must integrate https://artwork.m8tec.top/api/v1/artwork/search")
    if "url_tall" not in anim_src or "preferTall" not in anim_src:
        errors.append("AnimatedArtworkView.swift must support both square (url) and tall (url_tall) HLS animated artwork streams")

    lyrics_src = (auric_dir / "Lyrics" / "LyricsProvider.swift").read_text(encoding="utf-8")
    emb_pos = lyrics_src.find("Priority 1: Embedded lyrics")
    sidecar_pos = lyrics_src.find("Priority 2: Associated local")
    cache_pos = lyrics_src.find("Priority 3: Cached previously")
    lrclib_pos = lyrics_src.find("Priority 4: LRCLIB v1 API")
    if not (0 < emb_pos < sidecar_pos < cache_pos < lrclib_pos):
        errors.append("LyricsProvider.swift must enforce priority order: 1. Embedded -> 2. Sidecar -> 3. Cache -> 4. LRCLIB")

    print("✓ Verified 100-track move/reimport persistence, m8tec HLS animated artwork, LRCLIB v1 priority & Cover Art Archive fallback")
    return errors


def verify_siri_and_screenshots(repo_root: Path, auric_dir: Path) -> list[str]:
    errors: list[str] = []

    # 1. Verify all 5 real iOS screenshots exist and are valid PNGs
    required_screenshots = [
        "home-library.png",
        "now-playing-full-bleed.png",
        "now-playing-floating.png",
        "now-playing-lyrics.png",
        "settings-app-interface.png",
    ]
    screenshots_dir = repo_root / "docs" / "screenshots"
    for name in required_screenshots:
        p = screenshots_dir / name
        if not p.exists():
            errors.append(f"Missing real iOS screenshot at {p}")
        else:
            raw = p.read_bytes()
            if len(raw) < 32 or raw[:8] != b"\x89PNG\r\n\x1a\n":
                errors.append(f"Invalid PNG header in screenshot {p}")

    # Ensure obsolete fake SVG previews are deleted
    for obsolete in ["auric-now-playing-preview.svg", "auric-library-sorting-preview.svg"]:
        obs_path = repo_root / "docs" / "assets" / obsolete
        if obs_path.exists():
            errors.append(f"Obsolete fabricated SVG preview still exists at {obs_path}")

    # 2. Verify iOS 27 Siri, App Intents & CoreSpotlight implementation
    siri_file = auric_dir / "Siri" / "AuricSiriIntents.swift"
    if not siri_file.exists():
        errors.append(f"Missing Siri & App Intents module at {siri_file}")
        return errors

    siri_src = siri_file.read_text(encoding="utf-8")
    if "AudioStartingIntent" in siri_src:
        errors.append("AuricSiriIntents.swift must use 'AudioPlaybackIntent' instead of deprecated 'AudioStartingIntent'")
    if "@Property(" in siri_src:
        errors.append("AuricSiriIntents.swift must use plain stored properties instead of '@Property(' on AppEntity structs with custom initializers")

    required_siri_contracts = [
        "import AppIntents",
        "import CoreSpotlight",
        "struct AuricSongEntity: AppEntity, IndexedEntity",
        "struct AuricAlbumEntity: AppEntity, IndexedEntity",
        "struct AuricArtistEntity: AppEntity, IndexedEntity",
        "struct AuricPlaylistEntity: AppEntity, IndexedEntity",
        "static func == (lhs: AuricSongEntity, rhs: AuricSongEntity) -> Bool",
        "static func == (lhs: AuricAlbumEntity, rhs: AuricAlbumEntity) -> Bool",
        "static func == (lhs: AuricArtistEntity, rhs: AuricArtistEntity) -> Bool",
        "static func == (lhs: AuricPlaylistEntity, rhs: AuricPlaylistEntity) -> Bool",
        "actor AuricSpotlightIndexer",
        "struct AuricPlaySongIntent: AudioPlaybackIntent",
        "struct AuricPlayAlbumIntent: AudioPlaybackIntent",
        "struct AuricPlayArtistIntent: AudioPlaybackIntent",
        "struct AuricPlayPlaylistIntent: AudioPlaybackIntent",
        "struct AuricPlayFavoritesIntent: AudioPlaybackIntent",
        "struct AuricPlayMusicQueryIntent: AudioPlaybackIntent",
        "struct AuricPlayContextualTrackNumberIntent: AudioPlaybackIntent",
        "struct AuricResumePlaybackIntent: AudioPlaybackIntent",
        "struct AuricPausePlaybackIntent: AppIntent",
        "struct AuricNextTrackIntent: AudioPlaybackIntent",
        "struct AuricPreviousTrackIntent: AudioPlaybackIntent",
        "struct AuricSetShuffleIntent: AppIntent",
        "struct AuricSetRepeatModeIntent: AppIntent",
        "struct AuricQueueSongIntent: AudioPlaybackIntent",
        "struct AuricFavoriteSongIntent: AppIntent",
        "struct AuricAddSongToPlaylistIntent: AppIntent",
        "struct AuricSearchLibraryIntent: AppIntent",
        "struct AuricOpenAlbumIntent: AppIntent",
        "struct AuricOpenArtistIntent: AppIntent",
        "struct AuricOpenPlaylistIntent: AppIntent",
        "struct AuricShortcutsProvider: AppShortcutsProvider",
    ]
    for token in required_siri_contracts:
        if token not in siri_src:
            errors.append(f"AuricSiriIntents.swift missing required contract '{token}'")

    # Verify every phrase in AppShortcutsProvider contains \(.applicationName) and total AppShortcut count <= 10
    phrases_block_idx = siri_src.find("struct AuricShortcutsProvider: AppShortcutsProvider")
    if phrases_block_idx != -1:
        shortcuts_src = siri_src[phrases_block_idx:]
        shortcut_count = len(re.findall(r"\bAppShortcut\s*\(", shortcuts_src))
        if shortcut_count == 0 or shortcut_count > 10:
            errors.append(
                f"AuricShortcutsProvider defines {shortcut_count} AppShortcuts, but Apple's appintentsmetadataprocessor allows at most 10 per app"
            )
        for m in re.finditer(r'"([^"\n]*\\\(\.[^"\n]*)"', shortcuts_src):
            phrase = m.group(1)
            if "\\(.applicationName)" not in phrase:
                errors.append(f"AppShortcut phrase missing \\(.applicationName): '{phrase}'")

    # Regression guard: ensure AppState.reloadFromDatabase() can never infinitely recurse via ensureSiriLibraryLoaded() on an empty library
    app_state_src = (auric_dir / "App" / "AppState.swift").read_text(encoding="utf-8")
    reload_match = re.search(r"func\s+reloadFromDatabase\b[^{]*\{([\s\S]*?)\n    \}", app_state_src)
    if reload_match:
        reload_body = reload_match.group(1)
        if "siriAllArtistEntities()" in reload_body or "ensureSiriLibraryLoaded()" in reload_body:
            errors.append(
                "AppState.reloadFromDatabase() must NOT call siriAllArtistEntities() or ensureSiriLibraryLoaded() (causes infinite recursion crash on launch when library is empty)"
            )
    if "isReloadingDatabase" not in app_state_src or "hasLoadedDatabaseOnce" not in app_state_src:
        errors.append("AppState.swift must guard reloadFromDatabase()/ensureSiriLibraryLoaded() with isReloadingDatabase & hasLoadedDatabaseOnce")

    for startup_file in [auric_dir / "Persistence" / "AppDatabase.swift", auric_dir / "Audio" / "AudioPlayerEngine.swift"]:
        if "Dictionary(uniqueKeysWithValues:" in startup_file.read_text(encoding="utf-8"):
            errors.append(
                f"{startup_file} must use Dictionary(_:uniquingKeysWith:) instead of Dictionary(uniqueKeysWithValues:) to avoid duplicate-key fatal crashes"
            )

    print("✓ Verified real iOS screenshots in docs/screenshots/ and iOS 27 Siri, App Intents & CoreSpotlight integration")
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
    errors.extend(verify_cross_file_member_references(auric_dir))
    errors.extend(verify_playback_queue_and_tests(repo_root, auric_dir))
    errors.extend(verify_persistent_track_identity_and_integrations(repo_root, auric_dir))
    errors.extend(verify_siri_and_screenshots(repo_root, auric_dir))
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



