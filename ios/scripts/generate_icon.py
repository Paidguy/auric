#!/usr/bin/env python3
"""
Zero-dependency 1024x1024 PNG generator for Auric AppIcon.
Uses only Python 3 standard library (zlib + struct + math) - NO Pillow, NO pip, NO external packages.
Guaranteed to run in any Python 3 environment without PEP 668 or Homebrew restriction issues.
"""

import math
import struct
import zlib
from pathlib import Path


def create_png(width: int, height: int, rgb_bytes: bytearray) -> bytes:
    """Encode raw RGB scanlines into a valid 24-bit PNG file with standard library zlib & struct."""
    raw_scanlines = bytearray()
    row_pitch = width * 3
    for y in range(height):
        raw_scanlines.append(0)  # Filter byte: 0 (None)
        start = y * row_pitch
        raw_scanlines.extend(rgb_bytes[start : start + row_pitch])

    compressed = zlib.compress(bytes(raw_scanlines), level=9)

    def png_chunk(chunk_type: bytes, data: bytes) -> bytes:
        length = struct.pack(">I", len(data))
        crc = struct.pack(">I", zlib.crc32(chunk_type + data) & 0xFFFFFFFF)
        return length + chunk_type + data + crc

    header = b"\x89PNG\r\n\x1a\n"
    ihdr = png_chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
    idat = png_chunk(b"IDAT", compressed)
    iend = png_chunk(b"IEND", b"")
    return header + ihdr + idat + iend


def blend_pixel(buf: bytearray, size: int, x: int, y: int, color: tuple[int, int, int], alpha: float) -> None:
    if x < 0 or x >= size or y < 0 or y >= size or alpha <= 0.0:
        return
    idx = (y * size + x) * 3
    if alpha >= 1.0:
        buf[idx] = color[0]
        buf[idx + 1] = color[1]
        buf[idx + 2] = color[2]
    else:
        inv = 1.0 - alpha
        buf[idx] = min(255, int(buf[idx] * inv + color[0] * alpha))
        buf[idx + 1] = min(255, int(buf[idx + 1] * inv + color[1] * alpha))
        buf[idx + 2] = min(255, int(buf[idx + 2] * inv + color[2] * alpha))


def fill_aa_circle(buf: bytearray, size: int, cx: float, cy: float, radius: float, color: tuple[int, int, int], alpha_mul: float = 1.0) -> None:
    min_x = max(0, int(cx - radius - 2))
    max_x = min(size - 1, int(cx + radius + 2))
    min_y = max(0, int(cy - radius - 2))
    max_y = min(size - 1, int(cy + radius + 2))
    for py in range(min_y, max_y + 1):
        dy = py - cy
        for px in range(min_x, max_x + 1):
            dx = px - cx
            dist = math.sqrt(dx * dx + dy * dy)
            edge = radius - dist
            if edge >= 0.75:
                blend_pixel(buf, size, px, py, color, alpha_mul)
            elif edge > -0.75:
                aa = (edge + 0.75) / 1.5
                blend_pixel(buf, size, px, py, color, aa * alpha_mul)


def stroke_aa_ring(buf: bytearray, size: int, cx: float, cy: float, radius: float, thickness: float, color: tuple[int, int, int], alpha_mul: float = 1.0) -> None:
    half_t = thickness * 0.5
    min_x = max(0, int(cx - radius - half_t - 2))
    max_x = min(size - 1, int(cx + radius + half_t + 2))
    min_y = max(0, int(cy - radius - half_t - 2))
    max_y = min(size - 1, int(cy + radius + half_t + 2))
    for py in range(min_y, max_y + 1):
        dy = py - cy
        for px in range(min_x, max_x + 1):
            dx = px - cx
            dist = math.sqrt(dx * dx + dy * dy)
            delta = abs(dist - radius)
            edge = half_t - delta
            if edge >= 0.75:
                blend_pixel(buf, size, px, py, color, alpha_mul)
            elif edge > -0.75:
                aa = (edge + 0.75) / 1.5
                blend_pixel(buf, size, px, py, color, aa * alpha_mul)


def fill_aa_capsule_vertical(buf: bytearray, size: int, cx: float, y_top: float, y_bot: float, radius: float, top_color: tuple[int, int, int], bot_color: tuple[int, int, int]) -> None:
    min_x = max(0, int(cx - radius - 2))
    max_x = min(size - 1, int(cx + radius + 2))
    min_y = max(0, int(y_top - radius - 2))
    max_y = min(size - 1, int(y_bot + radius + 2))
    span = max(1.0, (y_bot + radius) - (y_top - radius))
    for py in range(min_y, max_y + 1):
        t = max(0.0, min(1.0, (py - (y_top - radius)) / span))
        col = (
            int(top_color[0] * (1.0 - t) + bot_color[0] * t),
            int(top_color[1] * (1.0 - t) + bot_color[1] * t),
            int(top_color[2] * (1.0 - t) + bot_color[2] * t),
        )
        cy_clamped = max(y_top, min(y_bot, float(py)))
        dy = py - cy_clamped
        for px in range(min_x, max_x + 1):
            dx = px - cx
            dist = math.sqrt(dx * dx + dy * dy)
            edge = radius - dist
            if edge >= 0.75:
                blend_pixel(buf, size, px, py, col, 1.0)
            elif edge > -0.75:
                aa = (edge + 0.75) / 1.5
                blend_pixel(buf, size, px, py, col, aa)


def generate_auric_app_icon(output_path: Path) -> None:
    size = 1024
    buffer = bytearray(size * size * 3)

    # 1. Studio Obsidian & Crimson-Gold Radial Atmosphere
    cx, cy = 512.0, 512.0
    for y in range(size):
        ny = y / size
        row_offset = y * size * 3
        for x in range(size):
            nx = x / size
            dx = (x - 460.0) / 680.0
            dy = (y - 390.0) / 680.0
            glow_primary = max(0.0, 1.0 - (dx * dx + dy * dy))

            dx2 = (x - 620.0) / 560.0
            dy2 = (y - 660.0) / 560.0
            glow_gold = max(0.0, 1.0 - (dx2 * dx2 + dy2 * dy2))

            r_base = 10 + int(16 * (1.0 - ny))
            g_base = 9 + int(8 * (1.0 - ny))
            b_base = 16 + int(20 * nx)

            r = min(255, int(r_base + 115 * (glow_primary ** 1.8) + 48 * (glow_gold ** 2.2)))
            g = min(255, int(g_base + 14 * (glow_primary ** 1.8) + 34 * (glow_gold ** 2.2)))
            b = min(255, int(b_base + 38 * (glow_primary ** 1.8) + 10 * (glow_gold ** 2.2)))

            idx = row_offset + x * 3
            buffer[idx] = r
            buffer[idx + 1] = g
            buffer[idx + 2] = b

    # 2. Vinyl / Reference Platter Outer Disc & Acoustic Grooves
    fill_aa_circle(buffer, size, cx, cy, 386.0, (16, 14, 22), 0.92)
    stroke_aa_ring(buffer, size, cx, cy, 386.0, 6.0, (250, 45, 85), 0.72)
    stroke_aa_ring(buffer, size, cx, cy, 352.0, 2.5, (245, 183, 49), 0.35)
    stroke_aa_ring(buffer, size, cx, cy, 316.0, 2.0, (255, 255, 255), 0.14)
    stroke_aa_ring(buffer, size, cx, cy, 280.0, 2.0, (250, 45, 85), 0.22)
    stroke_aa_ring(buffer, size, cx, cy, 244.0, 1.8, (255, 255, 255), 0.10)

    # 3. Center Hi-Res Acoustic Waveform Bars (Symmetric 7-Bar Master Emblem)
    # Represents bit-perfect PCM waveform inside the vinyl platter
    bars = [
        (-168.0, 72.0, (250, 45, 85), (195, 28, 75)),
        (-112.0, 134.0, (252, 78, 92), (225, 35, 82)),
        (-56.0, 208.0, (255, 165, 68), (250, 45, 85)),
        (0.0, 268.0, (255, 246, 230), (245, 183, 49)),
        (56.0, 208.0, (255, 165, 68), (250, 45, 85)),
        (112.0, 134.0, (252, 78, 92), (225, 35, 82)),
        (168.0, 72.0, (250, 45, 85), (195, 28, 75)),
    ]

    for x_off, half_h, col_top, col_bot in bars:
        bar_x = cx + x_off
        # Subtle glow halo
        fill_aa_capsule_vertical(
            buffer,
            size,
            bar_x,
            cy - half_h,
            cy + half_h,
            18.5,
            col_top,
            col_bot,
        )

    # 4. Precision Golden-Rose Accent Dots at Top & Bottom of Outer Ring
    fill_aa_circle(buffer, size, cx, cy - 386.0, 11.0, (245, 183, 49), 1.0)
    fill_aa_circle(buffer, size, cx, cy + 386.0, 11.0, (250, 45, 85), 1.0)

    output_path.parent.mkdir(parents=True, exist_ok=True)
    png_data = create_png(size, size, buffer)
    output_path.write_bytes(png_data)
    print(f"✓ Generated zero-dependency 1024x1024 AppIcon at {output_path} ({len(png_data)} bytes)")


if __name__ == "__main__":
    repo_root = Path(__file__).resolve().parents[2]
    icon_file = (
        repo_root
        / "ios"
        / "Auric"
        / "Resources"
        / "Assets.xcassets"
        / "AppIcon.appiconset"
        / "AppIcon.png"
    )
    generate_auric_app_icon(icon_file)
