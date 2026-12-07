# Crescendo 3D (built 2026-12-07)

The art is v5 (`../deck/crescendo_v5.png`), Nick's pick. The flat painting is
`game/assets/cardart/crescendo.png` and the 3D window is built from five layers,
`game/assets/cardart/crescendo_1.png` (farthest) to `_5.png` (nearest), rendered by
`tools/blender/rare3d.py` into `game/assets/cardart3d/crescendo.png`.

| # | Layer | Meshy task (tasks.txt) | Made from |
|---|-------|------------------------|-----------|
| 1 | forest, sky, pond | crescendo_1 | `raw_1` fitted -> `l1`, raised 100 px -> `m1` |
| 2 | golem | crescendo_2 | `raw_2` keyed -> `l2_full`, moved/faded -> `l2`, -> `m2` |
| 3 | notes | crescendo_3 | `raw_3` keyed (frog cut off, yellow clean-up) -> `l3` -> `m3` |
| 4 | frog on its stone | crescendo_4 | `raw_4` keyed -> `l4` -> `m4` |
| 5 | near reeds and bank | crescendo_5 | `raw_5` keyed -> `l5` |

Meshy drew layers 2-5 on flat magenta; `lay.gd key` unmixes it (alpha from how
far a pixel is toward magenta, then the magenta taken back out of its colour).

**Why the layers are moved.** The card's art window is about 1.38:1, so it shows
only the middle half of the painting's height, and the renderer enlarges each layer
by its depth (1.34x at the back to 1.12x at the front). In the flat picture the
golem's face sits near the top and the frog near the bottom; both fall outside
that band. So in the 3D version the golem is smaller and its base sits in the pond,
the frog is a little higher, and the notes are rescaled to run from the frog's
mouth to the golem's cheek. `in-game.png` is the card; `turn-check.png` shows
the window band at both ends of the turn.

Rebuild (Godot console exe as G):

    G --headless --script lay.gd -- move l2.png m2.png -1 93 0.624
    G --headless --script lay.gd -- move l3.png m3.png -9 20 0.35
    G --headless --script lay.gd -- move l4.png m4.png 2 -68 0.9
    G --headless --script lay.gd -- move l1.png m1.png 0 -100 1.0
    copy m1, m2, m3, m4, l5 to game/assets/cardart/crescendo_1..5.png
    tools\blender\rare3d.cmd crescendo

Credits: 24 (v1, v2) + 24 (v3, v4) + 24 (v5, v6) + 60 (layers) = 132.
`old/` keeps the previous Crescendo (Canva art, four layers, its sheet).

**Render settings (2026-12-07, "it doesnt really pop yet").** Rendered with
`--shift 0.42 --far 0.38 --near -0.06` (the front reeds sit just in front of the
card's surface and slide the opposite way), once at normal size into
`game/assets/cardart3d/` and once with `--scale 2` into `game/assets/cardart3d/hd/`
for the inspector. The window's wall is off (no `--wall`).
