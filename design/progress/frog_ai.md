# frog_ai — redesign 2026-12-06

ANCHOR: the frog from the Leapfrog card: round bright green frog, pale yellow
belly and chin, big glossy black eyes on top of the head, darker back spots,
yellow toe pads, crouched to leap. No gear.

Brief (Nick, 2026-12-06): match the card art; the old one was faceted and messy
with a generic silhouette; colours as on the cards.

## Pipeline
1. Concept: image-to-image from `game/assets/cardart/leapfrog.png` (12 cr),
   task 01a24d97-718c-75aa-9ce3-6ac2a7f73496.
2. Model: image-to-3d from that task, smart topology meshy-t2.5 at 10k + meshy-n1
   texture (15 cr) 01a24d99-1ba8-760d-9e9d-50fac0a79a6e → 10,344 faces.
3. `game/tools/glb_ground.gd` stood it on y = 0 (Meshy centres it on its box).
4. No rig: Meshy auto-rig is humanoid-only. Idle is combat_3d._give_breath (a
   looping throat swell on the mesh); attack is the existing rigless lunge with
   the short tongue flick toward the beast; hit is the knock-back + white flash.

## Passes
| Pass | Sil | Prop | Hygiene | Colour | Style | Total | Notes |
|---|---|---|---|---|---|---|---|
| 1 | – | – | – | – | – | – | Meshy thumbnail only so far. In-arena capture pending (Nick was playing). |

## v3 rebuild — 2026-12-06 (Nick: "redo the frog all together")

The v2 frog didn't read as the card frog (nose, back spots). Rebuilt from the
Tongue Snap / Tongue Flick / Hop card art:

1. Concept: three views (side, back, front) from the card art,
   `design/files/meshy/hunters/frog_c3/`.
2. Model: multi-image-to-3d, meshy-7 texture, PBR off, 4k
   (01a24e5a-1396-75b4-965f-06d1401cf29a), remeshed
   (01a24e5b-6050-75e2-8e58-6e5134f3e4c8), `frog_m3r/`.
3. Rig: `tools/blender/ai/frog_rig.py` — Meshy's auto-rig is humanoid-only, so
   a 14-bone frog skeleton is made in Blender with distance weights (the
   remesh is loose pieces; bone heat can't solve it). The head owns all above
   0.70 H and blends over 0.56–0.70 H, so a nod bends the throat instead of
   tearing it. Clips: Idle (one held frame — no idle animation, Nick), Attack
   (crouch, rise and lean in, back), Hit (rocks back, head snaps up).
4. Game: HUNTER_CLIPS["frog"] aliases them; the tongue leaves from
   HUNTER_MOUTH_FORWARD (0.33 of drawn height in front of the centre line),
   not the middle of the head, where it poked out the back.

| Pass | Notes |
|---|---|
| v3-1 | Toe smear at the strike, throat tear, hit pitched the face down. |
| v3-2 | Gentler arm keys, head blend zone, hit signs flipped. Tongue from the back of the head. |
| v3-3 | Mouth moved forward toward the beast. Arena lunge clean; tests pass. |
