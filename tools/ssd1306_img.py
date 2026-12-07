#!/usr/bin/env python3
"""
ssd1306_img.py - Convert drawings into Nim code for the ssd1306 library (v1.0.0)

Turns an ASCII-art text file or a picture (PNG, BMP, GIF, JPG ...) into a line
of Nim code ready to paste into your program:

  python3 ssd1306_img.py heart.txt                -> const heart = makeImg([...], rows = 7)
  python3 ssd1306_img.py logo.png --name logo     -> const logo = makeImg([...], rows = 16)
  python3 ssd1306_img.py degree.txt --char '`'    -> myFont.setChar('`', [...])

Text files: one line per pixel row. '#', 'X', 'x', '*', '1', 'O' = pixel ON;
anything else ('.', ' ', '0', '-') = pixel OFF. Lines may have different lengths.

Pictures (need Pillow: pip install pillow): dark pixels are ON (use --invert for
light-on-dark pictures), --threshold chooses the limit (0..255, default 128).
Pictures taller than 32 rows are cut into horizontal stripes of 32 rows: one
makeImg for each stripe, to draw one under the other (y, y+32, y+64 ...).

Author: Martin Andrea (Martinix75) - MIT License
"""
import argparse
import os
import sys

ON_CHARS = set("#Xx*1O@")


def read_text(path):
    with open(path, encoding="utf-8") as f:
        lines = [l.rstrip("\n\r") for l in f]
    while lines and not lines[-1].strip():  # drop empty lines at the end
        lines.pop()
    width = max((len(l) for l in lines), default=0)
    return [[1 if (x < len(l) and l[x] in ON_CHARS) else 0 for x in range(width)] for l in lines]


def read_picture(path, threshold, invert):
    try:
        from PIL import Image
    except ImportError:
        sys.exit("Pillow is needed for pictures: pip install pillow")
    img = Image.open(path).convert("L")
    w, h = img.size
    px = img.load()
    rows = []
    for y in range(h):
        row = []
        for x in range(w):
            dark = px[x, y] < threshold
            row.append(1 if dark != invert else 0)
        rows.append(row)
    return rows


def columns(rows):
    """rows of 0/1 -> one number per column, bit 0 = top row"""
    width = max((len(r) for r in rows), default=0)
    cols = []
    for x in range(width):
        v = 0
        for y, r in enumerate(rows):
            if x < len(r) and r[x]:
                v |= 1 << y
        cols.append(v)
    return cols


def preview(rows):
    return "\n".join("  # " + "".join("#" if p else "." for p in r) for r in rows)


def main():
    ap = argparse.ArgumentParser(description="Convert drawings into Nim code for the ssd1306 library")
    ap.add_argument("file", help="text file (ASCII art) or picture")
    ap.add_argument("--name", help="name of the Nim constant (default: file name)")
    ap.add_argument("--char", help="make a setChar line for this character (5 columns x 8 rows max)")
    ap.add_argument("--font", default="myFont", help="font variable for --char (default myFont)")
    ap.add_argument("--threshold", type=int, default=128, help="pictures: dark limit 0..255 (default 128)")
    ap.add_argument("--invert", action="store_true", help="pictures: light pixels are ON")
    a = ap.parse_args()

    ext = os.path.splitext(a.file)[1].lower()
    rows = read_text(a.file) if ext in (".txt", ".art", "") else read_picture(a.file, a.threshold, a.invert)
    if not rows or not any(any(r) for r in rows):
        sys.exit("the drawing is empty")

    if a.char:
        if len(a.char) != 1 or not (32 <= ord(a.char) <= 127):
            sys.exit("--char needs one ASCII character (codes 32..127)")
        if len(rows) > 8:
            sys.exit("a character has at most 8 rows (this drawing has %d)" % len(rows))
        cols = (columns(rows) + [0] * 5)[:5]
        if max(len(r) for r in rows) > 5:
            print("# warning: only the first 5 columns are used", file=sys.stderr)
        ch = a.char.replace("\\", "\\\\").replace("'", "\\'")
        print(preview(rows))
        print("%s.setChar('%s', [%s])" % (a.font, ch, ", ".join("0x%02X" % c for c in cols)))
        return

    name = a.name or os.path.splitext(os.path.basename(a.file))[0]
    for n, top in enumerate(range(0, len(rows), 32)):
        stripe = rows[top:top + 32]
        cols = columns(stripe)
        cname = name if len(rows) <= 32 else "%s%d" % (name, n)
        # the first value is marked 'u (the list becomes uint); values >= 0x80000000
        # need 'u too, otherwise on the 32-bit Pico they are int64 and do not compile
        values = ["0x%X'u" % c if (i == 0 or c > 0x7FFFFFFF) else "0x%X" % c for i, c in enumerate(cols)]
        lines, line = [], ""
        for v in values:  # wrap long lists
            if len(line) + len(v) > 70:
                lines.append(line.rstrip())
                line = ""
            line += v + ", "
        lines.append(line.rstrip(", "))
        body = ("\n" + " " * (len(cname) + 17)).join(lines)
        if len(rows) > 32:
            print("# stripe %d: draw it at y + %d" % (n, top))
        print("const %s = makeImg([%s], rows = %d)" % (cname, body, len(stripe)))


if __name__ == "__main__":
    main()
