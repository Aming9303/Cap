#!/usr/bin/env python3
# pix.py cursor <png> <x> <y>: counts non-background pixels in the 32x32 box whose top-left is the
#   hotspot (x, y), and in a control box 60 px up-left; background = colour at (x-40, y-40).
# pix.py size <png>: prints WxH.
import sys
from PIL import Image

cmd = sys.argv[1]
im = Image.open(sys.argv[2]).convert("RGB")
if cmd == "size":
    print(f"{im.width}x{im.height}")
elif cmd == "crop":
    # crop <out.png> <fixture.png> <x> <y>: out vs the fixture region at (x, y) of out's size; also the
    # best offset within +-8 px. Prints size, exact mismatching pixels, and the best offset found.
    fx = Image.open(sys.argv[3]).convert("RGB")
    x, y = int(sys.argv[4]), int(sys.argv[5])
    w, h = im.size
    def mism(dx, dy, step=1):
        a = im.tobytes()
        b = fx.crop((x + dx, y + dy, x + dx + w, y + dy + h)).tobytes()
        if step == 1:
            return sum(1 for i in range(0, len(a), 3) if a[i:i + 3] != b[i:i + 3])
        return sum(1 for i in range(0, len(a), 3 * step) if a[i:i + 3] != b[i:i + 3])
    exact = mism(0, 0)
    best = (exact, 0, 0)
    if exact:
        for dy in range(-8, 9):
            for dx in range(-8, 9):
                m = mism(dx, dy, 7)
                if m < best[0]:
                    best = (m, dx, dy)
    print(f"size={w}x{h} mismatch={exact} best_offset=({best[1]},{best[2]}) best_sampled_mismatch={best[0]}")
elif cmd == "cropsub":
    # cropsub <out.png> <fixture.png> <x> <y> <sx> <sy> <sw> <sh>: like crop, over out's sub-rectangle only
    # (to leave out windows that are legitimately on screen, like the taskbar).
    fx = Image.open(sys.argv[3]).convert("RGB")
    x, y, sx, sy, sw, sh = (int(v) for v in sys.argv[4:10])
    a = im.crop((sx, sy, sx + sw, sy + sh)).tobytes()
    b = fx.crop((x + sx, y + sy, x + sx + sw, y + sy + sh)).tobytes()
    m = sum(1 for i in range(0, len(a), 3) if a[i:i + 3] != b[i:i + 3])
    print(f"size={im.size[0]}x{im.size[1]} sub={sw}x{sh}@{sx},{sy} mismatch={m} ")
elif cmd == "edges":
    # Luminance drop vs the field 60 px left of the pin, just outside each edge (2 px out), past the
    # margin (27 px below), and inside the pin (vs pure white).
    x, y, w, h = (int(v) for v in sys.argv[3:7])
    scale = float(sys.argv[7]) if len(sys.argv) > 7 else 1.0
    lum = lambda p: round(0.299 * p[0] + 0.587 * p[1] + 0.114 * p[2])
    cx, cy = x + w // 2, y + h // 2
    # The field's level: the most common of four points well clear of the pin (a stray dialog may cover one).
    far_off = round(60 * scale)
    probes = [lum(im.getpixel(p)) for p in ((x - far_off, cy), (x + w + far_off, cy), (cx, y - far_off), (cx, y + h + far_off))]
    bg = max(set(probes), key=probes.count)
    drop = lambda px, py: bg - lum(im.getpixel((px, py)))
    print(f"bg={bg} below2={drop(cx, y + h + 1)} below8={drop(cx, y + h + 7)} above2={drop(cx, y - 2)} "
          f"right2={drop(x + w + 1, cy)} left2={drop(x - 2, cy)} far={drop(cx, y + h + round(27 * scale))} "
          f"inside={255 - lum(im.getpixel((cx, cy)))}")
elif cmd == "cursor":
    x, y = int(sys.argv[3]), int(sys.argv[4])
    bg = im.getpixel((x - 40, y - 40))

    def count(x0, y0):
        n, dark, light = 0, 0, 0
        for yy in range(y0, y0 + 32):
            for xx in range(x0, x0 + 32):
                p = im.getpixel((xx, yy))
                if sum(abs(a - b) for a, b in zip(p, bg)) > 60:
                    n += 1
                    dark += sum(p) < 150
                    light += sum(p) > 600
        return n, dark, light

    n, dark, light = count(x, y)
    cn, _, _ = count(x - 60, y - 60)
    tip = im.getpixel((x, y))
    print(f"bg={bg} cursor_px={n} dark={dark} light={light} control_px={cn} tip={tip}")
