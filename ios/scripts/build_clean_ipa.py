#!/usr/bin/env python3
"""
Strict PKZIP 2.0 / minizip-compatible iOS .ipa packager & byte-level verifier.

Why this exists instead of macOS `ditto -c -k` or arbitrary `zip` flags:
- iOS sideloaders using marmelroy/Zip (minizip 1.x), SSZipArchive, or libzip
  throw `Zip.ZipError error 1` (ZipError.unzipFail) on archives containing:
    * macOS `__MACOSX/` AppleDouble entries or extended attributes
    * General Purpose Bit 3 Data Descriptors (`flag_bits & 0x08`) written by `ditto`
    * ZIP64 extra headers (`extract_version > 20` or `0x0001` extra field)
    * Non-standard Info-ZIP extra fields (`UX`/`UT`) or raw symlink entries
    * Missing parent directory entries or unsorted/duplicate paths

This script writes a deterministic, pure PKZIP 2.0 archive (`allowZip64=False`,
`flag_bits=0`, `extra=b""`, `extract_version<=20`, STORED directories + standard
DEFLATE level 6 files, explicit Unix permissions in `external_attr`), and then
audits every Local File Header and Central Directory record byte-for-byte.
"""

from __future__ import annotations

import os
import stat
import struct
import sys
import zipfile
from pathlib import Path

FORBIDDEN_NAMES = {".DS_Store", "__MACOSX", "_CodeSignature", "embedded.mobileprovision", "SC_Info"}
FIXED_DOS_TIME = (2026, 1, 1, 0, 0, 0)


def should_skip(rel_parts: tuple[str, ...]) -> bool:
    for part in rel_parts:
        if part in FORBIDDEN_NAMES or part.startswith("._"):
            return True
    return False


def build_pkzip20_ipa(app_dir: Path, output_ipa: Path, executable_name: str) -> None:
    app_dir = app_dir.resolve()
    if not app_dir.is_dir() or not app_dir.name.endswith(".app"):
        raise SystemExit(f"❌ Expected a .app bundle directory, got: {app_dir}")

    app_name = app_dir.name
    output_ipa = output_ipa.resolve()
    output_ipa.parent.mkdir(parents=True, exist_ok=True)
    if output_ipa.exists():
        output_ipa.unlink()

    # Collect directories and regular files deterministically, dereferencing any symlinks
    # so minizip / marmelroy/Zip never fails creating symlinks or opening files under them.
    dir_entries: set[str] = {"Payload/", f"Payload/{app_name}/"}
    file_entries: list[tuple[str, Path, bool]] = []

    for root, dirs, files in os.walk(app_dir, followlinks=True):
        root_path = Path(root)
        rel_root = root_path.relative_to(app_dir)

        # Prune forbidden directories in-place
        dirs[:] = sorted(
            d for d in dirs if not should_skip(rel_root.parts + (d,))
        )

        for d in dirs:
            rel_dir = (rel_root / d).as_posix()
            dir_entries.add(f"Payload/{app_name}/{rel_dir}/")

        for f in sorted(files):
            rel_file_parts = rel_root.parts + (f,)
            if should_skip(rel_file_parts):
                continue
            full_file = root_path / f
            if not full_file.is_file():
                continue
            rel_posix = (rel_root / f).as_posix()
            arcname = f"Payload/{app_name}/{rel_posix}"
            mode = full_file.stat().st_mode
            is_exec = (rel_posix == executable_name) or bool(mode & stat.S_IXUSR)
            file_entries.append((arcname, full_file, is_exec))

    # Write strict PKZIP 2.0 archive: parent directories first, then sorted files
    with zipfile.ZipFile(
        output_ipa,
        mode="w",
        compression=zipfile.ZIP_DEFLATED,
        allowZip64=False,
        compresslevel=6,
    ) as zf:
        for d_arcname in sorted(dir_entries):
            zinfo = zipfile.ZipInfo(filename=d_arcname, date_time=FIXED_DOS_TIME)
            zinfo.compress_type = zipfile.ZIP_STORED
            zinfo.create_system = 3  # Unix
            zinfo.create_version = 20
            zinfo.extract_version = 20
            zinfo.flag_bits = 0
            zinfo.extra = b""
            zinfo.external_attr = (0o040755 << 16) | 0x10
            zf.writestr(zinfo, b"", compress_type=zipfile.ZIP_STORED)

        for f_arcname, src_path, is_exec in sorted(file_entries, key=lambda x: x[0]):
            data = src_path.read_bytes()
            zinfo = zipfile.ZipInfo(filename=f_arcname, date_time=FIXED_DOS_TIME)
            zinfo.compress_type = zipfile.ZIP_DEFLATED if len(data) > 0 else zipfile.ZIP_STORED
            zinfo.create_system = 3  # Unix
            zinfo.create_version = 20
            zinfo.extract_version = 20
            zinfo.flag_bits = 0
            zinfo.extra = b""
            zinfo.external_attr = (0o100755 if is_exec else 0o100644) << 16
            zf.writestr(
                zinfo,
                data,
                compress_type=zinfo.compress_type,
                compresslevel=6,
            )


def audit_pkzip20_ipa(output_ipa: Path, app_name: str, executable_name: str) -> None:
    raw = output_ipa.read_bytes()
    if len(raw) < 64 or raw[:4] != b"PK\x03\x04":
        raise SystemExit(f"❌ Invalid ZIP magic header in {output_ipa}")

    # Verify End of Central Directory exists cleanly at the tail (no trailing garbage)
    if b"PK\x05\x06" not in raw[-65558:]:
        raise SystemExit(f"❌ Missing End of Central Directory signature in {output_ipa}")

    seen_names: set[str] = set()
    with zipfile.ZipFile(output_ipa, "r") as zf:
        bad_member = zf.testzip()
        if bad_member is not None:
            raise SystemExit(f"❌ CRC failure inside {output_ipa} at entry: {bad_member}")

        infos = zf.infolist()
        if not infos:
            raise SystemExit(f"❌ Archive {output_ipa} contains zero entries")

        for info in infos:
            name = info.filename
            if name in seen_names:
                raise SystemExit(f"❌ Duplicate ZIP entry: {name}")
            seen_names.add(name)

            if not name.startswith("Payload/") or ".." in name.split("/") or name.startswith("/"):
                raise SystemExit(f"❌ Illegal ZIP path outside Payload/: {name}")

            if any(part in FORBIDDEN_NAMES or part.startswith("._") for part in name.split("/")):
                raise SystemExit(f"❌ Forbidden metadata/signature entry found: {name}")

            # Verify flags & PKZIP 2.0 compatibility for marmelroy/Zip (minizip)
            if info.flag_bits & 0x01:
                raise SystemExit(f"❌ Encrypted entry flag set on: {name}")
            if info.flag_bits & 0x08:
                raise SystemExit(f"❌ Streaming Data Descriptor flag (bit 3) set on: {name}")
            if info.extract_version > 20:
                raise SystemExit(f"❌ Extract version {info.extract_version} > 20 (ZIP64?) on: {name}")
            if info.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED):
                raise SystemExit(f"❌ Unsupported compression method {info.compress_type} on: {name}")
            if info.extra:
                raise SystemExit(f"❌ Unexpected extra field bytes ({len(info.extra)}) on: {name}")

            # Byte-level check of each Local File Header at info.header_offset
            off = info.header_offset
            sig, ver, flags, method, _mtime, _mdate, crc, csize, usize, nlen, elen = struct.unpack_from(
                "<4sHHHHHIIIHH", raw, off
            )
            if sig != b"PK\x03\x04":
                raise SystemExit(f"❌ Corrupt Local File Header signature at offset {off} for {name}")
            if flags & 0x09:
                raise SystemExit(f"❌ Local File Header has forbidden flag bits 0x{flags:04x} for {name}")
            if ver > 20:
                raise SystemExit(f"❌ Local File Header version {ver} > 20 for {name}")
            if elen != 0:
                raise SystemExit(f"❌ Local File Header has non-empty extra field ({elen}B) for {name}")
            if crc != info.CRC or csize != info.compress_size or usize != info.file_size:
                raise SystemExit(f"❌ Local vs Central Directory header mismatch for {name}")

    required = {
        "Payload/",
        f"Payload/{app_name}/",
        f"Payload/{app_name}/Info.plist",
        f"Payload/{app_name}/{executable_name}",
        f"Payload/{app_name}/Assets.car",
    }
    missing = sorted(required - seen_names)
    if missing:
        raise SystemExit(f"❌ Missing required entries in {output_ipa}: {', '.join(missing)}")

    print(
        f"✓ Verified strict PKZIP 2.0 IPA ({len(seen_names)} entries, {len(raw)} bytes, "
        f"zero data descriptors, zero extra fields, zero ZIP64, minizip/Zip.swift safe)"
    )


def main() -> int:
    if len(sys.argv) < 3:
        print("Usage: build_clean_ipa.py <path/to/App.app> <output.ipa> [ExecutableName]", file=sys.stderr)
        return 2

    app_dir = Path(sys.argv[1])
    output_ipa = Path(sys.argv[2])
    executable_name = sys.argv[3] if len(sys.argv) >= 4 else app_dir.stem

    build_pkzip20_ipa(app_dir, output_ipa, executable_name)
    audit_pkzip20_ipa(output_ipa, app_dir.name, executable_name)
    return 0


if __name__ == "__main__":
    sys.exit(main())
