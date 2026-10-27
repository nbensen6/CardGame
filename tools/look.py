"""Shoot the fight in every state that matters and tile them into one sheet.

Why this exists (2026-10-27). The loop was: Nick plays, screenshots a problem,
I guess, I change something, I check ONE camera, I say "fixed", he plays, it
is not fixed. The step that kept failing is the second-to-last: I verified at
the rest camera while he played the climb. The slabs were solid at rest and
hollow on the climb for a week, and both of us were looking at the truth.

So there is one command now, and looking at its sheet is the gate on the word
"fixed":

    tools\\look.cmd                      before a change -> design/shots/look-before.png
    tools\\look.cmd after                after it        -> design/shots/look-after.png
    tools\\look.cmd mine beast=bog_leech any state list / beast

Every tile is labelled. Nick can point at one by name ("climb, the stones")
instead of launching the game, and I can see what I broke somewhere I was not
looking.
"""

import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join("design", "shots")
FONT = os.path.join("game", "assets", "fonts", "KenneyBold.ttf")

# The fight, start to finish, in the states a player actually sees. Not every
# harness state -- the ones where a visual bug has ever hidden.
STATES = ["3d", "3dclimb", "3dstrike", "3dgrip", "3dsel", "3dreward"]
SHOT_W, SHOT_H = 1280, 720
TILE_W = 620


def shoot(state, beast, path):
    cmd = os.path.join(ROOT, "tools", "shot.cmd")
    r = subprocess.run(["cmd", "/c", cmd, "out=" + path, "state=" + state,
                        "beast=" + beast, "size=%dx%d" % (SHOT_W, SHOT_H)],
                       capture_output=True, text=True, encoding="utf-8",
                       errors="replace", timeout=240)
    return os.path.exists(path), (r.stdout or "").strip().splitlines()[-1:]


def sheet(tiles, title):
    th = int(TILE_W * SHOT_H / SHOT_W)
    cols = 2
    rows = (len(tiles) + cols - 1) // cols
    gap, head, cap = 10, 34, 22
    im = Image.new("RGB", (cols * TILE_W + gap * (cols + 1),
                           head + rows * (th + cap + gap) + gap), (18, 17, 20))
    d = ImageDraw.Draw(im)
    try:
        f = ImageFont.truetype(os.path.join(ROOT, FONT), 15)
        fb = ImageFont.truetype(os.path.join(ROOT, FONT), 19)
    except OSError:
        f = fb = ImageFont.load_default(15)
    d.text((gap, 8), title, font=fb, fill=(236, 230, 220))
    for i, (name, path) in enumerate(tiles):
        x = gap + (i % cols) * (TILE_W + gap)
        y = head + (i // cols) * (th + cap + gap)
        if path and os.path.exists(path):
            im.paste(Image.open(path).convert("RGB").resize((TILE_W, th), Image.LANCZOS), (x, y))
            d.text((x + 4, y + th + 3), name, font=f, fill=(150, 226, 160))
        else:
            d.rectangle([x, y, x + TILE_W, y + th], fill=(40, 20, 20))
            d.text((x + 8, y + th // 2), "%s -- no shot" % name, font=f, fill=(255, 120, 120))
    return im


def main():
    os.chdir(ROOT)
    args = sys.argv[1:]
    beast = "cinder_jackal"
    tag = "now"
    states = list(STATES)
    for a in args:
        if a.startswith("beast="):
            beast = a.split("=", 1)[1]
        elif a.startswith("states="):
            states = a.split("=", 1)[1].split(",")
        else:
            tag = a
    tmp = os.path.join(os.environ.get("TEMP", "."), "look")
    if not os.path.isdir(tmp):
        os.makedirs(tmp)
    tiles = []
    for st in states:
        p = os.path.join(tmp, "%s.png" % st)
        if os.path.exists(p):
            os.remove(p)
        ok, _ = shoot(st, beast, p)
        print("  %-10s %s" % (st, "ok" if ok else "NO SHOT"))
        tiles.append((st, p if ok else None))
    if not os.path.isdir(OUT):
        os.makedirs(OUT)
    out = os.path.join(OUT, "look-%s.png" % tag)
    sheet(tiles, "%s  -  %s" % (beast, tag)).save(out)
    print(out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
