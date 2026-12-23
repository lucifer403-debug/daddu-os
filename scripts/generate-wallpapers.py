#!/usr/bin/env python3
"""Generate crisp 1920x1080 NeonOS wallpapers using only Python stdlib."""

from __future__ import annotations

import math
import os
import struct
import sys
import time
import zlib
from pathlib import Path

DEFAULT_OUT_DIR = (
    Path(__file__).resolve().parent.parent
    / "live-build"
    / "config"
    / "includes.chroot"
    / "usr"
    / "share"
    / "backgrounds"
    / "neon-os"
)

WIDTH = 1920
HEIGHT = 1080


def _write_png(path: Path, width: int, height: int, raw_scanlines: bytes) -> None:
    """Write an 8-bit RGB PNG file from pre-filtered scanlines."""

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    idat = zlib.compress(raw_scanlines, level=6)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    path.write_bytes(png)


def _clamp_u8(v: float) -> int:
    if v <= 0.0:
        return 0
    if v >= 255.0:
        return 255
    return int(v)


def _make_cyber_neon(width: int = WIDTH, height: int = HEIGHT) -> bytes:
    """Deep obsidian + electric cyan/magenta aurora + subtle perspective cyber grid."""
    # Precompute 1D radial curves at reduced step and interpolate per pixel via fast ints
    buf = bytearray((width * 3 + 1) * height)
    stride = width * 3 + 1

    inv_w = 1.0 / width
    inv_h = 1.0 / height

    # Precompute horizontal arrays for aurora lobes and horizontal glow
    cx1, cy1 = 0.24, 0.34
    cx2, cy2 = 0.78, 0.28
    cx3, cy3 = 0.52, 0.74
    horizon = 0.62

    dx1_sq = [((x * inv_w - cx1) * 1.15) ** 2 for x in range(width)]
    dx2_sq = [((x * inv_w - cx2) * 1.10) ** 2 for x in range(width)]
    dx3_sq = [((x * inv_w - cx3) * 0.90) ** 2 for x in range(width)]
    x_norm = [x * inv_w - 0.5 for x in range(width)]

    for y in range(height):
        yn = y * inv_h
        row_off = y * stride
        buf[row_off] = 0  # filter type None

        # Base vertical obsidian gradient (#0B0E14 -> #07090F)
        br = 11.0 - 4.0 * yn
        bg = 14.0 - 5.0 * yn
        bb = 20.0 + 4.0 * (1.0 - abs(yn - 0.45) * 1.8)

        dy1 = (yn - cy1) * 1.45
        dy2 = (yn - cy2) * 1.35
        dy3 = (yn - cy3) * 1.65
        dy1_sq = dy1 * dy1
        dy2_sq = dy2 * dy2
        dy3_sq = dy3 * dy3

        # Soft horizontal aurora ribbon near middle-upper region
        ribbon = math.exp(-((yn - (0.42 + 0.04 * math.sin(yn * 6.0))) ** 2) * 42.0) * 0.28

        # Perspective grid below horizon
        grid_alpha = 0.0
        h_line = False
        inv_depth = 0.0
        if yn > horizon:
            depth = (yn - horizon) / (1.0 - horizon)
            fade = min(1.0, depth * 2.2) * (1.0 - 0.15 * depth)
            inv_depth = 1.0 / (depth + 0.06)
            # Horizontal perspective grid lines spaced in reciprocal depth
            frac = (inv_depth * 0.42) % 1.0
            if frac < 0.042 or frac > 0.958:
                h_line = True
                grid_alpha = 0.45 * fade
            else:
                grid_alpha = 0.28 * fade

        # Precompute vertical line spacing threshold for this row
        horizon_glow = math.exp(-((yn - horizon) ** 2) * 900.0)

        p = row_off + 1
        # Sample every 2 pixels? No, at 1920x1080 integer/fast math is quick if we avoid pow/exp inside x loop
        for x in range(width):
            # Fast smooth falloff approximations: 1 / (1 + k * d^2)^2
            g1 = 1.0 / (1.0 + 5.2 * (dx1_sq[x] + dy1_sq))
            g1 *= g1
            g2 = 1.0 / (1.0 + 5.5 * (dx2_sq[x] + dy2_sq))
            g2 *= g2
            g3 = 1.0 / (1.0 + 4.8 * (dx3_sq[x] + dy3_sq))
            g3 *= g3

            r = br + 189.0 * g2 * 0.34 + 30.0 * g3 * 0.18 + 20.0 * horizon_glow
            g = bg + 240.0 * g1 * 0.32 + 16.0 * g2 * 0.14 + 210.0 * g3 * 0.14 + 140.0 * horizon_glow * 0.55
            b = bb + 255.0 * g1 * 0.40 + 255.0 * g2 * 0.38 + 240.0 * g3 * 0.22 + 210.0 * horizon_glow * 0.72

            if ribbon > 0.005:
                xn = x_norm[x]
                wave = 1.0 / (1.0 + 9.0 * (xn + 0.12) * (xn + 0.12))
                r += 90.0 * ribbon * wave
                g += 190.0 * ribbon * wave
                b += 245.0 * ribbon * wave

            if grid_alpha > 0.0:
                if h_line:
                    r += 0.0
                    g += 220.0 * grid_alpha
                    b += 255.0 * grid_alpha
                else:
                    v_coord = (x_norm[x] * inv_depth * 1.15) % 1.0
                    if v_coord < 0.025 or v_coord > 0.975:
                        r += 110.0 * grid_alpha * 0.75
                        g += 120.0 * grid_alpha * 0.55
                        b += 255.0 * grid_alpha * 0.85

            buf[p] = 255 if r > 255.0 else (0 if r < 0.0 else int(r))
            buf[p + 1] = 255 if g > 255.0 else (0 if g < 0.0 else int(g))
            buf[p + 2] = 255 if b > 255.0 else (0 if b < 0.0 else int(b))
            p += 3

    return bytes(buf)


def _make_stealth_macos(width: int = WIDTH, height: int = HEIGHT) -> bytes:
    """Midnight slate #0E1117 + smooth frosted titanium/ice-blue #4DA3FF layered waves."""
    buf = bytearray((width * 3 + 1) * height)
    stride = width * 3 + 1
    inv_w = 1.0 / width
    inv_h = 1.0 / height

    # Precompute smooth wave curves across X
    x_norm = [x * inv_w for x in range(width)]
    w1 = [0.46 + 0.08 * math.sin(xn * math.pi * 1.6 + 0.4) + 0.03 * math.sin(xn * math.pi * 3.1) for xn in x_norm]
    w2 = [0.60 + 0.07 * math.sin(xn * math.pi * 1.3 + 2.0) - 0.025 * math.cos(xn * math.pi * 2.8) for xn in x_norm]
    w3 = [0.76 + 0.06 * math.sin(xn * math.pi * 1.8 + 4.1) + 0.02 * math.sin(xn * math.pi * 3.5) for xn in x_norm]
    dx_top = [((xn - 0.50) * 1.1) ** 2 for xn in x_norm]

    for y in range(height):
        yn = y * inv_h
        row_off = y * stride
        buf[row_off] = 0

        # Subtle slate gradient
        base_r = 14.0 + 10.0 * (1.0 - yn)
        base_g = 17.0 + 13.0 * (1.0 - yn)
        base_b = 23.0 + 22.0 * (1.0 - yn)
        dy_top = (yn - 0.18) ** 2 * 2.2

        p = row_off + 1
        for x in range(width):
            glow = 1.0 / (1.0 + 3.8 * (dx_top[x] + dy_top))
            glow *= glow

            r = base_r + 45.0 * glow
            g = base_g + 85.0 * glow
            b = base_b + 150.0 * glow

            # Layered translucent frosted waves
            if yn >= w1[x]:
                t = (yn - w1[x])
                edge = 1.0 / (1.0 + t * 28.0)
                r = r * 0.72 + (24.0 + 55.0 * edge) * 0.28
                g = g * 0.72 + (36.0 + 115.0 * edge) * 0.28
                b = b * 0.72 + (62.0 + 190.0 * edge) * 0.28
            if yn >= w2[x]:
                t = (yn - w2[x])
                edge = 1.0 / (1.0 + t * 32.0)
                r = r * 0.65 + (18.0 + 48.0 * edge) * 0.35
                g = g * 0.65 + (28.0 + 105.0 * edge) * 0.35
                b = b * 0.65 + (48.0 + 175.0 * edge) * 0.35
            if yn >= w3[x]:
                t = (yn - w3[x])
                edge = 1.0 / (1.0 + t * 38.0)
                r = r * 0.55 + (12.0 + 32.0 * edge) * 0.45
                g = g * 0.55 + (18.0 + 70.0 * edge) * 0.45
                b = b * 0.55 + (30.0 + 125.0 * edge) * 0.45

            buf[p] = 255 if r > 255.0 else (0 if r < 0.0 else int(r))
            buf[p + 1] = 255 if g > 255.0 else (0 if g < 0.0 else int(g))
            buf[p + 2] = 255 if b > 255.0 else (0 if b < 0.0 else int(b))
            p += 3

    return bytes(buf)


def _make_matrix_phosphor(width: int = WIDTH, height: int = HEIGHT) -> bytes:
    """Carbon black #070C09 + crisp emerald/phosphor #00FF88 vertical light streams."""
    buf = bytearray((width * 3 + 1) * height)
    stride = width * 3 + 1
    inv_w = 1.0 / width
    inv_h = 1.0 / height

    # Precompute deterministic pseudo-random vertical phosphor columns (16px wide cells)
    cell_w = 16
    num_cols = (width + cell_w - 1) // cell_w
    col_head = [0.0] * num_cols
    col_len = [0.2] * num_cols
    col_int = [0.0] * num_cols
    for i in range(num_cols):
        seed = (i * 1103515245 + 12345) & 0x7FFFFFFF
        r1 = (seed % 1000) / 1000.0
        seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
        r2 = (seed % 1000) / 1000.0
        seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
        r3 = (seed % 1000) / 1000.0
        col_head[i] = 0.08 + r1 * 0.88
        col_len[i] = 0.14 + r2 * 0.42
        col_int[i] = 0.10 + r3 * 0.55 if (i % 2 == 0 or r3 > 0.35) else 0.04

    col_idx = [x // cell_w for x in range(width)]
    in_glyph = [1 if 4 <= (x % cell_w) <= 11 else 0 for x in range(width)]
    dx_center = [((x * inv_w - 0.5) * 1.15) ** 2 for x in range(width)]

    for y in range(height):
        yn = y * inv_h
        row_off = y * stride
        buf[row_off] = 0

        # Subtle scanline texture
        scan = 0.90 if (y % 4 == 0) else 1.0
        y_cell = y % 18
        glyph_row = 1 if 3 <= y_cell <= 13 else 0
        dy_c = (yn - 0.45) ** 2 * 1.8

        # Precompute intensity for each column on this scanline
        c_g = [0.0] * num_cols
        c_b = [0.0] * num_cols
        c_r = [0.0] * num_cols
        for i in range(num_cols):
            dist = col_head[i] - yn
            if 0.0 <= dist <= col_len[i]:
                t = 1.0 - dist / col_len[i]
                strength = col_int[i] * t * t
                if dist < 0.020:
                    c_r[i] = 140.0 * strength
                    c_g[i] = 255.0 * strength
                    c_b[i] = 210.0 * strength
                else:
                    c_r[i] = 10.0 * strength
                    c_g[i] = 235.0 * strength
                    c_b[i] = 128.0 * strength

        p = row_off + 1
        for x in range(width):
            glow = 1.0 / (1.0 + 3.2 * (dx_center[x] + dy_c))
            glow *= glow
            ci = col_idx[x]
            r = 7.0 + 6.0 * glow
            g = 12.0 + 48.0 * glow
            b = 9.0 + 26.0 * glow

            if glyph_row and in_glyph[x]:
                r += c_r[ci] * 0.72
                g += c_g[ci] * 0.72
                b += c_b[ci] * 0.72
            else:
                r += c_r[ci] * 0.14
                g += c_g[ci] * 0.14
                b += c_b[ci] * 0.14

            r *= scan
            g *= scan
            b *= scan

            buf[p] = 255 if r > 255.0 else (0 if r < 0.0 else int(r))
            buf[p + 1] = 255 if g > 255.0 else (0 if g < 0.0 else int(g))
            buf[p + 2] = 255 if b > 255.0 else (0 if b < 0.0 else int(b))
            p += 3

    return bytes(buf)


def generate_all(out_dir: Path, width: int = WIDTH, height: int = HEIGHT) -> list[Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    specs = [
        ("cyber-neon.png", _make_cyber_neon),
        ("stealth-macos.png", _make_stealth_macos),
        ("matrix-phosphor.png", _make_matrix_phosphor),
    ]
    created: list[Path] = []
    for filename, fn in specs:
        t0 = time.monotonic()
        raw = fn(width, height)
        out_path = out_dir / filename
        _write_png(out_path, width, height, raw)
        dt = time.monotonic() - t0
        print(f"Generated {out_path} ({width}x{height}, {out_path.stat().st_size} bytes) in {dt:.2f}s")
        created.append(out_path)
    return created


def main(argv: list[str] | None = None) -> int:
    args = argv if argv is not None else sys.argv[1:]
    out_dir = Path(args[0]) if args else DEFAULT_OUT_DIR
    generate_all(out_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
