# Crescendo — new art and its 3D version (plan)

Nick, 2026-12-07: "redo the art for crescendo using the same techniques as we
did before and start planning for a 3d version."

## The new flat art

Made with `gen.sh` (Meshy image-to-image, gpt-image-2-5-flare, 3:4, Nick's
Lily Pad and Tongue Snap art as the style references), the same way as the
rest of the new deck art. Two variants were made, 12 credits each:

- `deck/crescendo.png`: the frog on a mossy stone mid-pond, notes spiralling up
  and growing until they crack a rock golem.
- `deck/crescendo_v2.png`: a low angle, the frog on a lily pad belting one rising
  column of notes up to the golem's head.

Both prompts keep the subject inside the middle of the frame. The 3D window
hangs the painting behind the card and slides it, so the outer ~10% on each
side is off-screen by construction (see `tools/blender/rare3d.py`, "WHAT THE
ART HAS TO BE").

Nick picks one in the Card Lab; it then goes in through the Lab's art upload
(`game/assets/cardart/crescendo.png`, 620 x 870).

## The 3D version

The renderer already exists and Crescendo is the card it was built on:
`tools/blender/rare3d.py` renders a 24-view sheet into
`game/assets/cardart3d/crescendo.png` + `.json`, and CardView plays it as an
angle lookup (pointer on desktop, tilt on phone). What it needs is the art
**split into planes**: `game/assets/cardart/crescendo_1.png` (farthest) to
`crescendo_N.png` (nearest), each 620 x 870 with real transparency.

The old Crescendo had four Canva layers (forest, water, rock, frog). The new art
is one flat Meshy picture, so the layers have to be made from it.

### Planned layers (near to far)

| # | Plane                         | How                                                   |
|---|-------------------------------|-------------------------------------------------------|
| 5 | Foreground reeds and pond rim | image-to-image: "only the near reeds and bank, on plain white" |
| 4 | The frog                      | image-to-image: "only the frog, on plain white"       |
| 3 | The music notes               | image-to-image: "only the notes, on plain white"      |
| 2 | The golem                     | image-to-image: "only the golem, on plain white"      |
| 1 | Forest, sky and water         | image-to-image: "the same scene with no frog, notes, golem or near reeds" (fills in behind them) |

Every call uses the chosen art as its reference, so the pieces line up with it.
`tools/artprep.py` then turns each white background into transparency. It uses
a flood fill from the border, so white inside the art (the frog's belly, water
highlights) stays. Python 3.13 is now installed, so it runs.

### Steps

1. Nick picks a variant (or asks for another round).
2. Make the five layers: 5 x 12 = **60 credits**, plus one redo each if a piece
   drifts from the picture (up to 120 in all).
3. `artprep.py` on layers 2 to 5; check each over a checkerboard.
4. Line them up against the flat art. Meshy will not put each piece back in
   exactly the same spot, so any offset gets fixed by hand before stacking.
5. `tools\blender` → `rare3d.py --art game/assets/cardart/crescendo.png --out
   game/assets/cardart3d --name crescendo`, which picks up the numbered layers.
6. Look at it in the Card Lab's 3D view, and in game with
   `Godot.exe --path game -- foil hand=crescendo`.
7. Asset loop (`design/guide/asset-loop.md`): score it, fix the two worst
   things, repeat.

### Risks

- **Alignment is the hard part.** Image-to-image does not keep exact
  positions. If the pieces drift, the fallback is to cut layers out of the flat
  picture directly (masks drawn by hand, or a segmentation step) and fill in only
  the background with Meshy.
- The old sheet keeps working until a new one is rendered, so nothing breaks in
  the meantime.

Spending past the two art variants waits for Nick's OK.
