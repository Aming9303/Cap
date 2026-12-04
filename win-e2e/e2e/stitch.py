#!/usr/bin/env python3
# stitch.py make <out.png> <w> <h>: tall deterministic texture (8x8 noise cells + row bands) for scrolling.
# stitch.py check <stitched.png> <source.png> <x0>: the stitched image's columns are source columns
#   x0..x0+w; finds where its first rows sit in the source and counts rows that equal the source at one
#   constant offset (exact pixels). Prints height, offset, matching rows, mismatching rows.
import random
import sys

from PIL import Image

if sys.argv[1] == "make":
    out, w, h = sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
    rnd = random.Random(4822)
    im = Image.new("RGB", (w, h))
    px = im.load()
    cells = [[(rnd.randrange(256), rnd.randrange(256), rnd.randrange(256)) for _ in range(w // 8 + 1)] for _ in range(h // 8 + 1)]
    for y in range(h):
        row = cells[y // 8]
        tweak = (y % 8) * 31
        for x in range(w):
            r, g, b = row[x // 8]
            px[x, y] = ((r + tweak) % 256, g, b)
    im.save(out)
else:
    st = Image.open(sys.argv[2]).convert("RGB")
    src = Image.open(sys.argv[3]).convert("RGB")
    x0 = int(sys.argv[4])
    w, h = st.size
    sw, sh = src.size
    w = min(w, sw - x0)
    src_rows = [bytes(src.crop((x0, y, x0 + w, y + 1)).tobytes()) for y in range(sh)]
    index = {}
    for y, r in enumerate(src_rows):
        index.setdefault(r, y)
    st_rows = [bytes(st.crop((0, y, w, y + 1)).tobytes()) for y in range(h)]
    offsets = {}
    for y, r in enumerate(st_rows[: min(h, 400)]):
        if r in index:
            off = index[r] - y
            offsets[off] = offsets.get(off, 0) + 1
    if not offsets:
        print(f"height={h} offset=none match=0 mismatch={h}")
        sys.exit(0)
    off = max(offsets, key=offsets.get)
    match = sum(1 for y, r in enumerate(st_rows) if 0 <= y + off < sh and src_rows[y + off] == r)
    print(f"height={h} width={st.size[0]} offset={off} match={match} mismatch={h - match}")
