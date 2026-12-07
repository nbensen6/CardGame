# Lava drips on the pillars — 2026-12-06

Nick: "build some assets for the lava dripping from the pillars".

Before: drops spawned at random heights all over each column and fell a short
way, so they read as white blobs floating beside the rock. Nothing formed on
the rock and nothing landed.

Now each pillar (`game/arenas/props/ember/lava_drips.tscn`, under rock_pillar.tscn) has:

- **Strands** — `lava_strands_mesh.res`, built by `game/tools/build_lava_strands.gd`
  from the pillar mesh: 7 molten flows that start on the cap's top, spill over
  the lip and hug the rock down the drapes (rays at the real surface every 6 cm),
  ending where the rock steps in under them. One mesh, one draw call.
  `lava_strand.gdshader`: melt running down, crust plates thickening toward the
  tip, hot middle, skin at the edges; takes the rock's stretch on tall stones.
- **Beads** — a small sphere on each tip that swells, sags into a teardrop and
  lets go on its own cycle (same shader).
- **Drops** — the old falling drops, now leaving from the beads, each living
  just long enough to reach the lake under its pillar (`lava_drips.gd`).
- **Splash and spray** — a broken ring spreading on the lake and a few sparks
  where the drops land (`lava_splash.gdshader`).

`game/tools/prop_look.gd` shoots one prop scene standing in a lake, close and
whole, at a few moments, for judging it without the fight in the way.

| Pass | Notes |
|---|---|
| 1 | Strands stopped on top of the cap: the trace started above the bumpy top. |
| 2 | Strands jumped across the pillar: the ray took the far side's hit. |
| 3 | Strands pour over the lip and down the drapes; read as neon wire, beads as light bulbs. |
| 4 | Wider flows with crust, small skinned beads, thin broken splash ring. |
| 5 | 7 strands spaced unevenly instead of 11 (the caps read as stripes); more drops. |
