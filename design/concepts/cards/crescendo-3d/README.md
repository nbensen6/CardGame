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

## Whole golem and the live window (2026-12-07)

- `raw_2b.png`: the golem redrawn whole (Meshy 12 credits, `layer.sh crescendo 2b`),
  so no edge is faded. `lay.gd key raw_2b.png l2b_full.png`, then
  `lay.gd move l2b_full.png m2b.png 19 25 0.52` → `game/assets/cardart/crescendo_2.png`.
  `stack_b.png` is the check against the flat art.
- The inspected card no longer plays the sheet. `game/ui/live_window.gd` stacks the
  five layers in a SubViewport with rare3d's own depth/throw/span/dim numbers (read
  from the sidecar's `parallax`, `far`, `near`) and slides them from the card's real
  angle: `t = -2.2 sin(yaw)`, `v = 2.2 sin(pitch)`, up to 2.2 (the sheet stops at 1).
  Past the layers' oversize each one mirrors, which only the far forest ever shows.
  Hand cards and the Card Lab still use the sheet. `live-turn.png`: 0, 25, 50, 75,
  -50 degrees and a 22 degree tip.

## The golem rising from the pond (2026-12-07)

Nick: "make the golem bigger... maybe its coming out of the water so you dont see
its legs". `lay.gd move l2b_full.png m2c_big.png 0 5 0.66` (27% bigger than
`m2b`), then `lay.gd cut m2c_big.png m2c.png 532 6` clears everything below the
pond's waterline, softened over 6 rows. `m2c.png` is `crescendo_2.png`; `stack_c.png`
is the check. The golem layer only has to fit between rows ~266 and ~604 (the
window band, divided by the layer's 1.34 enlargement), so it can't be bigger and
still show its head.

Borderless: a 3D window is raised 16% of the card (`CardView.BORDERLESS_LIFT`) so
the frog clears the rules text, and fades to black above where it ends.
`golem-rising.png`: framed (top) and borderless (bottom) at 0, 50 and -70 degrees.

## Back to the original golem; borderless cleaned up (2026-12-07)

Nick: "i liked the original golemn that was behind all the rocks", for the
framed and the borderless card both.

- Framed: the original golem (`raw_2`), keyed with `lay.gd key raw_2.png
  l2o_full.png 1.0 - contain`. `contain` fits it without cropping its sides,
  which is what had cut its right arm at the frame and needed the fade. Then
  `lay.gd move l2o_full.png m2o.png -8 45 0.578` puts it exactly where `m2`
  stood, unfaded. `m2o.png` is `crescendo_2.png`; `stack_o.png` is the check.
- Borderless: the flat painting itself, not the 3D window, as
  `game/assets/cardart/crescendo_full.png`
  (`full_art.gd crescendo.png crescendo_full.png 0.9 0.099`: drawn at 90%, the
  thin sides mirrored). CardView uses `<id>_full.png` for a borderless card
  whenever one exists. At 90%, with the borderless lift, the golem's face clears
  the name and the frog clears the type line.
- `original-golem.png`: framed (top, 3D) and borderless (bottom) at 0 and +-45
  degrees.

## Borderless in 3D, full art to the bottom (2026-12-07)

Nick: "I want borderless to be 3d also i want the full card not a black bottom
for all borderless".

- Every borderless card now shows its painting corner to corner, with a light
  shade under the text. The type line and rules sit in one column pinned to the
  foot, which grows up only as far as the card's text needs.
- Crescendo has its own borderless 3D, `crescendo_full`, in the original
  painting's arrangement: `crescendo_full_1` = `l1` (unraised),
  `_2` = `f2c` (`move l2o_full f2 0 0 1.0524`, then `move f2 f2b 19 -63 0.95`, then
  `cut f2b f2c 590 10`: the golem where the painting has it, behind the bank
  rocks), `_3` = `f3` (`move l3 f3 30 -61 0.75`, the notes shortened to end at
  the frog), `_4` = `f4` (`move l4 f4 25 -105 1.0`, the frog raised clear of the
  text), `_5` = `l5`. `crescendo_full.png` is the flat painting, as the fallback.
  Rendered with `--name crescendo_full --shift 0.25` (less travel than the
  framed card's 0.42, because the whole card shows and the layers' oversize
  would otherwise crop the golem's head). `stack_f.png` is the check;
  `borderless-3d.png` shows 0, +-45, +-75 degrees and a tip.
- CardView picks `<id>_full` for a borderless card when it exists: its painting,
  and its own sheet and live layers if it has them.

## The pond is one layer with the stone (2026-12-07)

Nick: "it looks like the stone is floating when looking at the 3d borderless. as
well as the golem". The cause showed at rest, not only when turning: the stone
had been raised 105 px clear of the text but the pond had not, so it sat on the
far bank's rocks; and the bank was on the far layer, behind the golem, so the
golem's cut base showed in front of it. (A first try, sliding a patch of water
under each, was reverted: it fixed neither.)

Now `crescendo_full_3` is `pond.png`, built by `pond.gd` (`pond
crescendo_full_1.png f4.png pond.png 1.15 0 -75 470 600 310 622 100`): the far
layer's bank and water, raised 75 px (scaled 1.15) so the pond meets the stone,
with the stone and frog laid on it, faint ripples round the stone and its foot
sunk into the water. The mist above the bank is flood-filled away from the top,
so the rocks inside their outlines stay solid (a colour key made their light
tops see-through). The layers are now: forest, golem, pond + stone + frog,
notes (`f3`), front plants. The bank sits in front of the golem as in the
painting, and the stone can't part from its water at any angle.
`pond-turn.png`: the inspector at 0, +-45, tipped +-25, and 30/20.

## Solid grass on the bank; the framed card gets the same scene (2026-12-07)

- Nick: "the grass on the stones in crescendo still has some transparency in
  that layer". The mist flood leaked into the pale grass on the rocks. Mist is
  teal (blue at least red), the grass is yellow-green (red above blue), so the
  flood now stops where red beats blue. Only the cut edge at the top of the bank
  is partly transparent now.
- Nick: "i would like the bordered crescendo match the art of the borderless".
  The framed layers are the borderless ones, fitted to the window's middle band
  (rows ~238-632): `w2` = the golem at 0.62 about its base (380, 590), `w4` = the
  notes at 0.62 about the frog's mouth (327, 505), and every layer up 25 px
  (`w1`, `w3`, `w5`). They are `crescendo_1..5`, rendered at shift 0.42 as before.
  `framed-pond-turn.png`: the framed card at 0, +-45, tipped +-25, and 30/20.

## The bank in front of the golem reads as near (2026-12-07)

Nick: "the art still has some background issues with the grass in the layer
right before the golem". The pond layer's bushes were lifted from the far
painting, so they were painted pale and foggy, and stray far leaves and ferns
came with them; in front of the crisp golem they read as background. Now:
- `pond.gd` also floods away teal far bushes and pale washed leaves, then keeps
  only what is joined to the water, which drops the loose specks.
- `dehaze.gd pond.png pond.png b6d8d9 480 575 0.35` takes the fog back out of
  the bank's top (fully at row 480, none by 575; `b6d8d9` is the forest mist
  sampled from `crescendo_full_1`), so the bushes are as crisp as the rocks.
`w3` is the same layer up 25 px for the framed card.

## The bank cut at Nick's line (2026-12-07)

Nick: "delete anything above the stone line. i outlined the top in black. then
repair the spot i outlined in blue" (`bank-line-mark.png`). `line_from_mark.gd
bank-line-mark.png bank_line.txt 1 6 2.176 440` reads the black line into one
row per layer column; `pond.gd ... line=bank_line.txt` keeps everything below
it solid and nothing above, so the blue spot (a hole the mist flood had left
in the left rock's moss) is filled from the painting too. Then
`dehaze.gd ... b6d8d9 480 575 0.35` as before, and `w3` for the framed card.
