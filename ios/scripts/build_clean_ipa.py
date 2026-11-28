#!/usr/bin/env python3
"""
Strict PKZIP 2.0 / minizip-compatible iOS .ipa packager & byte-level verifier.

Why this exists alongside native Info-ZIP `zip -qr -X -6`:
- iOS sideloaders using marmelroy/Zip (minizip 1.x), SSZipArchive, or libzip
  throw `Zip.ZipError error 1` (ZipError.unzipFail) on archives containing:
    * macOS `__MACOSX/` AppleDouble entries or extended attributes
    * General Purpose Bit 3 Data Descriptors (`flag_bits & 0x08`) written by `ditto`
    * ZIP64 extra headers (`extract_version > 20` or `0x0001` extra field)
    * Non-standard Info-ZIP extra fields (`UX`/`UT`) or raw symlink entries
    * Trailing bytes after End of Central Directory (EOCD)
    * Missing parent directory entries, invalid POSIX mode bits, or duplicate paths

Modes:
  Build + Audit:
    build_clean_ipa.py <path/to/App.app> <output.ipa> [ExecutableName]
  Audit Only (e.g. after packaging with native macOS `zip -qr -X -6`):
    build_clean_ipa.py --audit-only <path/to/Auric.ipa> <AppName.app> [ExecutableName]
"""

from __future__ import annotations

import os
import stat
import struct
import sys
import tempfile
import zipfile
import zlib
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

    # Collect directories and regular files deterministically, safely dereferencing
    # symlinks with cycle detection so minizip / marmelroy/Zip never fails on symlinks.
    dir_entries: set[str] = {"Payload/", f"Payload/{app_name}/"}
    file_entries: list[tuple[str, Path, bool]] = []
    visited_real_dirs: set[Path] = set()

    for root, dirs, files in os.walk(app_dir, followlinks=True):
        root_path = Path(root)
        real_root = root_path.resolve()
        if real_root in visited_real_dirs:
            dirs[:] = []
            continue
        visited_real_dirs.add(real_root)

        rel_root = root_path.relative_to(app_dir)

        kept_dirs: list[str] = []
        for d in sorted(dirs):
            if should_skip(rel_root.parts + (d,)):
                continue
            cand = root_path / d
            if not cand.exists():
                continue
            if cand.resolve() in visited_real_dirs:
                continue
            kept_dirs.append(d)
            rel_dir = (rel_root / d).as_posix()
            dir_entries.add(f"Payload/{app_name}/{rel_dir}/")
        dirs[:] = kept_dirs

        for f in sorted(files):
            rel_file_parts = rel_root.parts + (f,)
            if should_skip(rel_file_parts):
                continue
            full_file = root_path / f
            if not full_file.exists() or not full_file.is_file():
                continue
            rel_posix = (rel_root / f).as_posix()
            arcname = f"Payload/{app_name}/{rel_posix}"
            mode = full_file.stat().st_mode
            is_exec = (rel_posix == executable_name) or bool(mode & stat.S_IXUSR)
            file_entries.append((arcname, full_file, is_exec))

    # Write strict PKZIP 2.0 archive: parent directories first (version 10 STORED),
    # then sorted files (version 10 STORED for 0-byte files, version 20 DEFLATED otherwise).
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
            zinfo.extract_version = 10
            zinfo.flag_bits = 0
            zinfo.extra = b""
            zinfo.external_attr = (0o040755 << 16) | 0x10
            zf.writestr(zinfo, b"", compress_type=zipfile.ZIP_STORED)

        for f_arcname, src_path, is_exec in sorted(file_entries, key=lambda x: x[0]):
            data = src_path.read_bytes()
            use_deflate = len(data) > 0
            zinfo = zipfile.ZipInfo(filename=f_arcname, date_time=FIXED_DOS_TIME)
            zinfo.compress_type = zipfile.ZIP_DEFLATED if use_deflate else zipfile.ZIP_STORED
            zinfo.create_system = 3  # Unix
            zinfo.create_version = 20
            zinfo.extract_version = 20 if use_deflate else 10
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

    # 1. Verify exact End of Central Directory (EOCD) right at EOF with 0-byte comment
    #    and zero trailing garbage bytes (minizip / Zip.swift strictly scans from EOF).
    if len(raw) < 22 or raw[-22:-18] != b"PK\x05\x06":
        raise SystemExit(
            f"❌ EOCD signature PK\\x05\\x06 not at exact end of {output_ipa} "
            "(trailing garbage or non-empty archive comment detected)"
        )
    disk_no, cd_disk, entries_disk, entries_total, cd_size, cd_offset, comment_len = struct.unpack_from(
        "<HHHHIIH", raw, len(raw) - 18
    )
    if disk_no != 0 or cd_disk != 0 or entries_disk != entries_total:
        raise SystemExit(f"❌ Multi-disk ZIP archive is unsupported by iOS sideloaders: {output_ipa}")
    if comment_len != 0:
        raise SystemExit(f"❌ Non-empty ZIP comment ({comment_len} bytes) in {output_ipa}")
    eocd_offset = len(raw) - 22
    if cd_offset + cd_size != eocd_offset:
        raise SystemExit(
            f"❌ Central directory bounds mismatch: cd_offset({cd_offset}) + cd_size({cd_size}) != eocd({eocd_offset})"
        )
    if raw[cd_offset : cd_offset + 4] != b"PK\x01\x02":
        raise SystemExit(f"❌ Corrupt Central Directory magic at offset {cd_offset}")

    seen_names: set[str] = set()
    with zipfile.ZipFile(output_ipa, "r") as zf:
        bad_member = zf.testzip()
        if bad_member is not None:
            raise SystemExit(f"❌ CRC failure inside {output_ipa} at entry: {bad_member}")

        infos = zf.infolist()
        if not infos or len(infos) != entries_total:
            raise SystemExit(f"❌ Entry count mismatch in {output_ipa}: {len(infos)} vs EOCD {entries_total}")

        for info in infos:
            name = info.filename
            if name in seen_names:
                raise SystemExit(f"❌ Duplicate ZIP entry: {name}")
            seen_names.add(name)

            if not name.startswith("Payload/") or ".." in name.split("/") or name.startswith("/"):
                raise SystemExit(f"❌ Illegal ZIP path outside Payload/: {name}")

            if any(part in FORBIDDEN_NAMES or part.startswith("._") for part in name.split("/")):
                raise SystemExit(f"❌ Forbidden metadata/signature entry found: {name}")

            # Verify flags & PKZIP 2.0 compatibility for marmelroy/Zip (minizip 1.x)
            if info.flag_bits & 0x01:
                raise SystemExit(f"❌ Encrypted entry flag set on: {name}")
            if info.flag_bits & 0x08:
                raise SystemExit(f"❌ Streaming Data Descriptor flag (bit 3) set on: {name}")
            if info.extract_version > 20:
                raise SystemExit(f"❌ Extract version {info.extract_version} > 20 (ZIP64?) on: {name}")
            if info.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED):
                raise SystemExit(f"❌ Unsupported compression method {info.compress_type} on: {name}")
            if info.extra:
                raise SystemExit(f"❌ Unexpected Central Directory extra field ({len(info.extra)}B) on: {name}")
            if info.date_time[0] < 1980:
                raise SystemExit(f"❌ Invalid DOS timestamp {info.date_time} on: {name}")

            # Reject symlinks (S_IFLNK = 0o120000) and validate POSIX mode bits
            unix_mode = info.external_attr >> 16
            if unix_mode != 0:
                if stat.S_ISLNK(unix_mode):
                    raise SystemExit(f"❌ Symlink entry found (breaks marmelroy/Zip extraction): {name}")
                perms = unix_mode & 0o777
                if perms < 0o400:
                    raise SystemExit(f"❌ Unreadable POSIX permissions {oct(perms)} on: {name}")
                if name == f"Payload/{app_name}/{executable_name}" and not (perms & 0o100):
                    raise SystemExit(f"❌ Main executable missing owner execute bit ({oct(perms)}): {name}")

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
            if method != info.compress_type:
                raise SystemExit(f"❌ Compression method mismatch LFH({method}) vs CD({info.compress_type}) for {name}")
            if crc != info.CRC or csize != info.compress_size or usize != info.file_size:
                raise SystemExit(f"❌ Local vs Central Directory header mismatch for {name}")

            # Raw minizip-equivalent stream decompression test (raw DEFLATE wbits=-15 + CRC32)
            data_start = off + 30 + nlen + elen
            data_end = data_start + csize
            if data_end > cd_offset:
                raise SystemExit(f"❌ Entry payload overflows into Central Directory for {name}")
            compressed_slice = raw[data_start:data_end]
            if method == zipfile.ZIP_STORED:
                plain = compressed_slice
            else:
                try:
                    plain = zlib.decompress(compressed_slice, -15)
                except zlib.error as exc:
                    raise SystemExit(f"❌ Raw DEFLATE (-15) inflate failed on {name}: {exc}") from exc

            if len(plain) != usize:
                raise SystemExit(f"❌ Inflated length {len(plain)} != expected {usize} for {name}")
            calc_crc = zlib.crc32(plain) & 0xFFFFFFFF
            if calc_crc != crc:
                raise SystemExit(f"❌ Inflated CRC32 0x{calc_crc:08x} != header 0x{crc:08x} for {name}")

        # Full extraction test into a temporary directory
        with tempfile.TemporaryDirectory(prefix="auric-ipa-extract-audit-") as tmpdir:
            tmp_path = Path(tmpdir)
            zf.extractall(tmp_path)
            extracted_app = tmp_path / "Payload" / app_name
            for req_rel in ("Info.plist", executable_name, "Assets.car"):
                req_file = extracted_app / req_rel
                if not req_file.is_file() or req_file.stat().st_size == 0:
                    raise SystemExit(f"❌ Extracted IPA missing or empty required file: Payload/{app_name}/{req_rel}")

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
        f"exact EOCD, raw DEFLATE -15 + CRC32 passed, full extraction passed, minizip/Zip.swift safe)"
    )


def main() -> int:
    if len(sys.argv) >= 4 and sys.argv[1] == "--audit-only":
        output_ipa = Path(sys.argv[2])
        app_name = sys.argv[3]
        executable_name = sys.argv[4] if len(sys.argv) >= 5 else Path(app_name).stem
        audit_pkzip20_ipa(output_ipa, app_name, executable_name)
        return 0

    if len(sys.argv) < 3:
        print(
            "Usage:\n"
            "  build_clean_ipa.py <path/to/App.app> <output.ipa> [ExecutableName]\n"
            "  build_clean_ipa.py --audit-only <output.ipa> <AppName.app> [ExecutableName]",
            file=sys.stderr,
        )
        return 2

    app_dir = Path(sys.argv[1])
    output_ipa = Path(sys.argv[2])
    executable_name = sys.argv[3] if len(sys.argv) >= 4 else app_dir.stem

    build_pkzip20_ipa(app_dir, output_ipa, executable_name)
    audit_pkzip20_ipa(output_ipa, app_dir.name, executable_name)
    return 0


if __name__ == "__main__":
    sys.exit(main())
