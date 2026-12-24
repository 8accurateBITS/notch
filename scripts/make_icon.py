#!/usr/bin/env python3
"""Erzeugt ein einfaches AppIcon.iconset (nur Standardbibliothek).

Motiv: dunkler Bildschirm mit schwarzer Notch oben in der Mitte.
Aufruf: python3 scripts/make_icon.py <Zielordner.iconset>
"""
import math
import os
import struct
import sys
import zlib


def png(width, height, rows):
    """rows: Liste von bytes pro Zeile (RGBA), ohne Filter-Byte."""
    raw = b"".join(b"\x00" + row for row in rows)

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
            + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


def render(size):
    rows = []
    margin = size * 0.08
    radius = size * 0.18
    notch_w = size * 0.42
    notch_h = size * 0.16
    notch_r = size * 0.05
    cx = size / 2
    for y in range(size):
        row = bytearray()
        for x in range(size):
            # Abgerundetes Rechteck als App-Hintergrund (dunkles Grau-Blau)
            dx = max(margin + radius - x, 0, x - (size - margin - radius))
            dy = max(margin + radius - y, 0, y - (size - margin - radius))
            inside = (margin <= x <= size - margin and margin <= y <= size - margin
                      and math.hypot(dx, dy) <= radius)
            if not inside:
                row += bytes((0, 0, 0, 0))
                continue
            r, g, b, a = 38, 44, 58, 255
            # Notch: schwarz, oben buendig, untere Ecken abgerundet
            nx0, nx1 = cx - notch_w / 2, cx + notch_w / 2
            ny1 = margin + notch_h
            if nx0 <= x <= nx1 and y <= ny1:
                corner = False
                if y > ny1 - notch_r:
                    if x < nx0 + notch_r:
                        corner = math.hypot(x - (nx0 + notch_r), y - (ny1 - notch_r)) > notch_r
                    elif x > nx1 - notch_r:
                        corner = math.hypot(x - (nx1 - notch_r), y - (ny1 - notch_r)) > notch_r
                if not corner:
                    r, g, b = 0, 0, 0
                    # Kamera-Punkt
                    if math.hypot(x - cx, y - (margin + notch_h / 2)) < size * 0.022:
                        r, g, b = 60, 60, 66
            row += bytes((r, g, b, a))
        rows.append(bytes(row))
    return png(size, size, rows)


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for size in (16, 32, 128, 256, 512):
        with open(os.path.join(out, f"icon_{size}x{size}.png"), "wb") as f:
            f.write(render(size))
        with open(os.path.join(out, f"icon_{size}x{size}@2x.png"), "wb") as f:
            f.write(render(size * 2))


if __name__ == "__main__":
    main()
