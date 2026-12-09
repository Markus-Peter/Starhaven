#!/usr/bin/env python3
"""Starhaven placeholder marks: a pixel wordmark and a four-point star.

Writes build_files/branding/:
  wordmark.path  SVG path of the wordmark, 1215x285 units (81x19 pixels of 15),
                 the same grid as Omarchy's wordmark so the login screen keeps its layout
  logo.svg       the wordmark as an SVG file
  logo.txt       the wordmark in block characters (screensaver)
  icon.txt       the star in block characters (About / fastfetch)
  icon-mask.txt  the star as a 15x15 mask (shutdown icon)
  plymouth-logo.png  boot splash placeholder: a big white X, 360x360, transparent
                 background (75-boot.sh makes it the Plymouth theme's logo)

Standard library only:  python3 tools/branding.py
"""
import struct
import zlib
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "build_files" / "branding"
PIXEL = 15
GRID_W, GRID_H = 81, 19

GLYPHS = {
    "S": [".######", "#######", "##.....", "##.....", "##.....", "##.....", "######.",
          ".######", ".....##", ".....##", ".....##", ".....##", ".....##", "#######", "######."],
    "T": ["######", "######"] + ["..##.."] * 13,
    "A": [".#####.", "#######"] + ["##...##"] * 5 + ["#######"] * 2 + ["##...##"] * 6,
    "R": ["######.", "#######", "##...##", "##...##", "##...##", "##...##", "#######",
          "######.", "##.##..", "##..##.", "##...##", "##...##", "##...##", "##...##", "##...##"],
    "H": ["##...##"] * 6 + ["#######"] * 2 + ["##...##"] * 7,
    "V": ["##...##"] * 11 + [".##.##."] * 2 + ["..###.."] * 2,
    "E": ["#######", "#######"] + ["##....."] * 4 + ["######."] * 2 + ["##....."] * 5 + ["#######"] * 2,
    "N": ["##...##", "###..##", "###..##", "####.##", "####.##", "####.##", "##.####",
          "##.####", "##.####", "##..###", "##..###", "##...##", "##...##", "##...##", "##...##"],
}

STAR = [
    ".......#.......",
    ".......#.......",
    "......###......",
    "......###......",
    ".....#####.....",
    "...#########...",
    ".#############.",
    "###############",
    ".#############.",
    "...#########...",
    ".....#####.....",
    "......###......",
    "......###......",
    ".......#.......",
    ".......#.......",
]


def wordmark(text="STARHAVEN", gap=2):
    glyphs = [GLYPHS[c] for c in text]
    for g in glyphs:
        assert len(g) == 15 and len({len(r) for r in g}) == 1, g
    width = sum(len(g[0]) for g in glyphs) + gap * (len(glyphs) - 1)
    assert width <= GRID_W
    x0, y0 = (GRID_W - width) // 2, (GRID_H - 15) // 2
    grid = [["."] * GRID_W for _ in range(GRID_H)]
    x = x0
    for g in glyphs:
        for r, row in enumerate(g):
            for c, ch in enumerate(row):
                if ch == "#":
                    grid[y0 + r][x + c] = "#"
        x += len(g[0]) + gap
    return ["".join(r) for r in grid]


def path_of(grid):
    parts = []
    for y, row in enumerate(grid):
        x = 0
        while x < len(row):
            if row[x] == "#":
                start = x
                while x < len(row) and row[x] == "#":
                    x += 1
                w = (x - start) * PIXEL
                parts.append(f"M{start * PIXEL} {y * PIXEL}h{w}v{PIXEL}h-{w}z")
            else:
                x += 1
    return " ".join(parts)


def blocks(grid, trim=True):
    rows = list(grid)
    if trim:
        while rows and "#" not in rows[0]:
            rows.pop(0)
        while rows and "#" not in rows[-1]:
            rows.pop()
        left = min(r.index("#") for r in rows if "#" in r)
        right = max(len(r) - 1 - r[::-1].index("#") for r in rows if "#" in r)
        rows = [r[left:right + 1] for r in rows]
    return "\n".join("".join("██" if ch == "#" else "  " for ch in r).rstrip() for r in rows) + "\n"


def png(width, height, alpha):
    """A white RGBA PNG whose transparency is alpha(x, y) in 0..255."""
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        for x in range(width):
            raw += bytes((255, 255, 255, alpha(x, y)))

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))

    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
            + chunk(b"IEND", b""))


def big_x(size=360, margin=36, thickness=46, samples=4):
    """Two diagonal bars with round ends, anti-aliased by supersampling."""
    lo, hi, half = margin, size - margin, thickness / 2
    bars = [((lo, lo), (hi, hi)), ((lo, hi), (hi, lo))]

    def inside(px, py):
        for (ax, ay), (bx, by) in bars:
            dx, dy = bx - ax, by - ay
            t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
            cx, cy = ax + t * dx, ay + t * dy
            if (px - cx) ** 2 + (py - cy) ** 2 <= half * half:
                return True
        return False

    def alpha(x, y):
        hits = sum(inside(x + (i + 0.5) / samples, y + (j + 0.5) / samples)
                   for i in range(samples) for j in range(samples))
        return round(255 * hits / (samples * samples))

    return png(size, size, alpha)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    grid = wordmark()
    path = path_of(grid)
    (OUT / "wordmark.path").write_text(path + "\n")
    (OUT / "logo.svg").write_text(
        f'<svg fill="none" height="{GRID_H * PIXEL}" viewBox="0 0 {GRID_W * PIXEL} {GRID_H * PIXEL}" '
        f'width="{GRID_W * PIXEL}" xmlns="http://www.w3.org/2000/svg">'
        f'<path fill="#000" d="{path}"/></svg>\n')
    (OUT / "logo.txt").write_text(blocks(grid))
    (OUT / "icon.txt").write_text(blocks(STAR))
    (OUT / "icon-mask.txt").write_text("\n".join(STAR) + "\n")
    (OUT / "plymouth-logo.png").write_bytes(big_x())
    print("\n".join(grid))
    print("\n".join(STAR))


if __name__ == "__main__":
    main()
