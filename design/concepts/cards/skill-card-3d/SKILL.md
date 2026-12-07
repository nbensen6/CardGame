---
name: card-3d
description: Make a rare card's art 3D - split its painting into depth layers with Meshy, line them up, render the turning sheet in Blender, and check it in the game's inspector. Use when Nick asks for a 3D version of a card's art, or to fix one (faded or cut-off layers, grey sides, depth too flat).
---

# Making a 3D card

Crescendo was the first (2026-12-07); `design/concepts/cards/crescendo-3d/` holds
every file, and its README the exact numbers. Follow the same steps for the next one.

## How it works

- The flat painting is `game/assets/cardart/<id>.png` (620 x 870). The 3D version is
  the same picture split into layers `<id>_1.png` (farthest) .. `<id>_N.png`
  (nearest), each 620 x 870 RGBA, next to it.
- **The hand and the Card Lab** play a pre-rendered sheet: `tools/blender/rare3d.py`
  shears the layers into 24 views, `game/assets/cardart3d/<id>.png` + `.json`, and an
  HD copy in `cardart3d/hd/`. CardView looks up a view by angle (`_window_art`,
  `_turn_window`). A card in the hand shows the head-on view and does not move with
  the pointer (Nick asked for that).
- **The inspected card** (`game/ui/card_inspect.gd`, a real 3D card you can drag and
  flip) draws its window live: `game/ui/live_window.gd` stacks the layers in a
  SubViewport with rare3d's own numbers, read from the sidecar's `parallax`, `far`
  and `near`. It slides them from the card's angle with
  `t = -2.2 sin(yaw)` and `v = 2.2 sin(pitch)`, up to +-2.2, so the depth keeps going
  all the way to edge-on (the sheet stops at 1). A card with layers gets the live window
  for free once its sidecar exists.
- **What the art must allow:** the window is about 1.38:1, so it shows only the
  middle ~52% of the painting's height. Each layer is also enlarged by its depth:
  `span = 1 + 2|throw| + 0.04`, with `throw = shift/2 * depth/0.38`. So any subject
  near the top or bottom of the painting falls out of the window. Plan to scale and
  move the layers inward.

## Steps

1. **The flat art.** Use `design/concepts/cards/gen.sh` (Meshy image-to-image with the
   deck's style references), then `fetch.sh`. Nick picks one. Install it at 620 x 870.
2. **The layers, 12 credits each.** Name the cost and get Nick's OK in chat first;
   a peer session cannot relay the approval. Then run:
   `sh design/concepts/cards/layer.sh <id> <n> <painting.png> "<prompt>"`.
   The painting is the only reference. Usually five layers: background (the scene
   with the subjects removed and filled in), the big far subject, effects, the hero,
   and the near foreground.
   - Every layer except the background goes **on flat solid magenta**. White
     backgrounds eat white highlights.
   - Ask for the **WHOLE** subject, "a little smaller, nothing touching or cut off by
     any edge". A subject cut by the frame needs a faded edge, and Nick sees the fade.
     The golem had to be redrawn for that reason.
   - The queue holds at most 10 tasks; layer.sh retries on rate_limit. Never cancel
     Meshy tasks you didn't start. Don't paste signed URLs. Never run
     `meshy auth login`.
   - Download each task:
     `meshy image-to-image wait <task>`, then
     `meshy download --resource image-to-image --task-id <task> --kind image --output-dir design/concepts/cards/<id>-3d/_raw/<task> --workspace "G:\Co Op Game"`.
     The shell needs `PATH="/c/Program Files/nodejs:$APPDATA/npm:$PATH"`. Keep every
     raw image (`raw_N.png`).
3. **Key and place the layers.** Use `design/concepts/cards/crescendo-3d/lay.gd`
   (copy it to the new card's folder), run headless with the Godot console exe:
   - `key <raw> <out> [cut]`: unmixes the magenta, adds alpha and fits to 620 x 870.
   - `move <in> <out> dx dy scale`: scales about the centre, then offsets in
     620 x 870 pixels. To match a feature, solve
     `new = 310 - 310s + dx + x*s` (and the same with 435 for y).
   - `stack <out> <flat> <l1> .. <lN>` writes flat | stack | ghost. Look at it: the
     subjects should line up with the flat art and sit inside the middle band.
   - Background: raise it if the window would show its bottom edge.
   - Copy the results to `game/assets/cardart/<id>_1..N.png`.
4. **Render the sheets.** Use `G:/Blender/Blender Foundation/Blender 4.1/blender.exe`:
   `--background --python tools/blender/rare3d.py -- --art game/assets/cardart/<id>.png --name <id> --shift 0.42 --far 0.38 --near -0.06 --out game/assets/cardart3d`,
   then the same with `--scale 2 --out game/assets/cardart3d/hd`. Add `--wall` only
   if Nick wants the box walls back; he did not want the grey sides. Then reimport:
   `Godot --headless --path game --import`.
5. **Check it.**
   - Run `Godot --headless --path game --script res://tools/run_tests.gd` and look
     for "ALL TESTS PASSED". The "Parse JSON failed" line comes from a save test that
     is expected to fail parsing.
   - Capture the inspected card at 2560x1440 at several angles (0, 25, 50, 75, -50,
     and a tip). Launch windowed with `--position 10000,10000`. `game/override.cfg`
     must exist before and after; never delete it.
   - **Open the images.** Look for grey or empty edges, cut-off or faded subjects,
     halos left from the magenta, and depth that feels flat.
6. **Write it up and commit.**
   - Write a README in the card's `-3d/` folder: the layer table, the exact move
     commands, the credits spent, and a montage.
   - Commit per CLAUDE.md §13: stage by path, then `git commit -- <paths>`, then push.
     If you changed `rare3d.py` or `run_tests.gd`, tell the main session.

## Tuning

- **More pop:** raise `--shift`, deepen `--far`, or push `--near` below 0 so the
  front layer comes forward out of the glass. Re-render both sheets; the live window
  follows the sidecar.
- **How fast depth builds while turning:** the 2.2 gain in
  `card_inspect.gd _apply_turn`.
- **Sharpness:** LiveWindow `RES` and the inspector's physical-pixel viewport
  (`_fit`).

## Things that touch the ground

Anything that stands on the far layer's ground or water (a stone in a pond, a
golem on a bank) floats as the card turns: it slides over the far layer and its
cut-off bottom shows. Give it a patch of that ground at its own depth:
`lay.gd pool <object layer> <far layer> <out> x0 y0 x1 y1 n` copies a soft-edged
patch of the far layer's water under the object (water only, so bank rocks are
not doubled). Check it tipped up and down, not only turned side to side: tipping
is where a floating base shows most.
