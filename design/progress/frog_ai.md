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
