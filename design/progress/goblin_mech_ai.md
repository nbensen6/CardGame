# goblin_mech_ai — redesign 2026-12-06

ANCHOR: the goblin from the Goblin Jetpack card: lime-green, big pink-lined ears,
leaf-sprout tuft, goggles with orange lenses, brown harness and pouches, navy
shorts, navy jetpack with copper nozzles, a steel wrench in the right hand.

Brief (Nick, 2026-12-06): match the card art; the old one was faceted and messy
with a generic silhouette; jetpack + wrench; colours as on the cards.

## Pipeline (Meshy, 88 credits for both hunters)
1. Concept: image-to-image from `game/assets/cardart/goblin_jetpack.png` (gpt-image-2-5-flare, 12 cr),
   task 01a24d97-6a7d-7561-8b6d-3f98d56d82c8. Came back as a turnaround sheet
   (`design/files/meshy/hunters/goblin_c1/image_0.png`); front/side/back cropped from it.
2. Model: multi-image-to-3d (meshy-7.1 + meshy-n1 texture, 30 cr) 01a24d99-1001-75d3-8ec9-7675d87802d2, 1.79M faces.
3. Remesh to 15k triangles (5 cr) 01a24d9a-8e85-737e-9e14-b59cc46772d3 → 15,593 faces.
4. Rig, height 1 m (5 cr) 01a24d9c-097b-7408-9e25-169e278510d0.
5. Animate actions 0 Idle, 128 Heavy Hammer Swing, 178 Hit Reaction (9 cr)
   01a24d9c-6f3a-77e3-8599-50b6dfad433c → `game/assets/3d/cast/goblin_mech_ai.glb`.
   combat_3d.HUNTER_CLIPS maps them to idle/attack/hit.

## Passes
| Pass | Sil | Prop | Hygiene | Colour | Style | Total | Notes |
|---|---|---|---|---|---|---|---|
| 1 | – | – | – | – | – | – | Meshy thumbnail only so far: reads as the card goblin. In-arena capture pending (Nick was playing; no windowed Godot). |
