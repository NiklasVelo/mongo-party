#!/usr/bin/env python3
"""Baut aus den beiden SVG-Dateien die fertigen Icon-Dateien (nur nötig, wenn sich das Icon ändert).

    pip install resvg-py pillow
    python3 tools/icon_erzeugen.py

Quellen:  icon.svg (ab 48 px) und assets/icon/icon_klein.svg (16 bis 32 px, nur Kopf und Hut)
Ergebnis: icon.ico (alle Windows-Größen), assets/icon/icon_<Größe>.png, assets/icon/vorschau.png

Der Launcher (devjosh8/mongo-party-launcher) benutzt dieselben icon.svg und icon.ico.
"""
import io
import os
import struct

import resvg_py
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR = os.path.join(ROOT, "assets", "icon")
SIZES = (16, 24, 32, 48, 64, 128, 256)


def render(size):
    svg = os.path.join(DIR, "icon_klein.svg") if size <= 32 else os.path.join(ROOT, "icon.svg")
    png = bytes(resvg_py.svg_to_bytes(svg_path=svg, width=size, height=size))
    return Image.open(io.BytesIO(png)).convert("RGBA")


def ico_entry(img):
    """256 px als PNG, alles darunter als 32-Bit-Bitmap (das versteht jedes Windows)."""
    if img.width >= 256:
        out = io.BytesIO()
        img.save(out, "PNG", optimize=True)
        return out.getvalue()
    w, h = img.size
    flipped = img.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    pixels = flipped.tobytes("raw", "BGRA")
    alpha = flipped.getchannel("A").tobytes()
    row = (w + 31) // 32 * 4
    mask = bytearray(row * h)  # 1 = durchsichtig
    for i, a in enumerate(alpha):
        if a == 0:
            mask[i // w * row + i % w // 8] |= 0x80 >> (i % w % 8)
    return struct.pack("<IiiHHIIiiII", 40, w, h * 2, 1, 32, 0, len(pixels) + len(mask), 0, 0, 0, 0) + pixels + bytes(mask)


def main():
    images = {s: render(s) for s in SIZES}
    entries = [ico_entry(images[s]) for s in SIZES]
    offset = 6 + 16 * len(SIZES)
    head = struct.pack("<HHH", 0, 1, len(SIZES))
    for s, data in zip(SIZES, entries):
        head += struct.pack("<BBBBHHII", s % 256, s % 256, 0, 0, 1, 32, len(data), offset)
        offset += len(data)
    with open(os.path.join(ROOT, "icon.ico"), "wb") as f:
        f.write(head + b"".join(entries))

    for s in (*SIZES, 512):
        (images.get(s) or render(s)).save(os.path.join(DIR, "icon_%d.png" % s), optimize=True)

    # Vorschau: jede Größe in echt auf heller und dunkler Taskleiste, die kleinen darunter vergrößert
    sheet = Image.new("RGB", (1160, 760), "#e8e8e8")
    sheet.paste("#202020", (0, 380, 1160, 760))
    for top in (0, 380):
        x = 20
        for s in reversed(SIZES):
            sheet.paste(images[s], (x, top + 20), images[s])
            x += s + 16
        x = 680
        for s in (32, 24, 16):
            big = images[s].resize((144, 144), Image.Resampling.NEAREST)
            sheet.paste(big, (x, top + 200), big)
            x += 156
    sheet.save(os.path.join(DIR, "vorschau.png"), optimize=True)


main()
