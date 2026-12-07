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

## Round 2 — variation, and the old lava restyled (2026-12-06)

Nick: "add variation on how the lava looks per pillar", then "make the drips
look like the new lava you added in".

- The rock's painted seams and orange drapes (the old dripping lava) are now
  drawn like the strands: `painted_rock.gdshader` `molten` (on for the pillar
  material only) runs melt down the seams' bright cores with crust plates over
  it, and turns the rest of a painted patch to crust that only glints.
- The falling drops crust along their tails like the strands.
- Each pillar picks its own look from where it stands (`lava_drips.gd _look`):
  one of four strand layouts (`lava_strands_0..3.res`: the first cut, a few
  thick pours, many thin trickles, short runs crusting over), and its own heat
  and colour (deep red to yellow-white), flow speed, crust, drip timing and
  drop rate, shared by its strands, seams and drops.

## Round 3 — the falling drops redesigned (2026-12-06)

Nick, with a screenshot of the old drops: thin orange lines hanging in the air
by the pillars, "i would like to redesign it". They were additive quads
stretched to 2.6x their length as they fell: streaks, not drops.

Now a drop is a blob (`lava_blob.gdshader` on a small sphere): a round hot
head leading the fall, the trailing half drawn into a short tail, crust skin
sliding back over it, lit by the scene, glowing from its melt, in its pillar's
colour and cooling as it falls. It draws out to at most 1.35x, so never a line
(and not the opaque "orange bars" of the first version either: those were
long, flat-coloured capsules). `tools/build_lava_drips.gd` is retired: it would
regenerate lava_drips.tscn and wipe all of this.

## Round 4 — slow drip (2026-12-06)

Nick: "make them all slow drip and way less often". A pillar now lets go of
one drop every 1.6–4.5 s (was 4–12 a second); its beads take 4.5–9 s to swell
and part (was 1.6–3.6); drops fall under 4 m/s² gravity, not 7.5. Rarer than one drop per
fall needs a longer life than the fall (a CPUParticles3D emitter lets go of
`amount` per lifetime), so a drop lives until the next is due and simply sinks
out of sight under the lake; the splash and spray run on the same cycle with
their look squeezed into its first 0.7 s (`lava_drips.gd _squeeze_*`).

## Round 5 — higher quality (2026-12-06)

Nick: "work on making the lava look higher quality". All the pillar lava now
shares one look, `lava_melt.gdshaderinc`:
- melt that streaks along the flow (domain-warped noise, stretched);
- crust plates (Voronoi cells) riding down on it, more and smaller as it
  cools, with the melt glowing hottest through the cracks between them;
- one temperature ramp, black crust to red, the pillar's hot and core
  colours, near white; glow rises faster than linearly so hot cracks bloom;
- glossy crust bumped up from the cracks so it catches the light;
- a distance fade: once a plate is a few pixels, the pattern blends to its
  average instead of turning to speckle.
Strands are five vertices across with a rounded profile (a rope of melt, not a
ribbon). On the rock, only the seams' cores are melt; their surroundings are
set crust whose cracks glow dim red, and only near a seam, so the stone
blocks stay stone. The drops use the same look.

| Pass | Notes |
|---|---|
| 5a | The whole painted column turned to bright plate mosaic, blown to white. |
| 5b | Crust everywhere off the seams: the column lost its stone blocks. |
| 5c | Cracks only near seams; strands still a white band (plates as wide as the strand). |
| 5d | Plates scaled to the strand, cooler base melt: reads as lava up close. |
| 5e | Far speckle faded out by screen size. |

## Round 6 — black lines up close (2026-12-06)

Nick: "from far away the lava looks good but when you zoom in it gets black
lines in it". Three causes, found by a debug render of the strands' UVs:
- the crust plates were black with hard edges: now dull-red skin, hotter at
  the rim, melting softly into the crack round it;
- the surface bump from screen-space slopes broke along triangle edges into
  hairlines: removed, plates show in colour alone;
- the plate size followed `cool`, which changes across a strand, so toward
  its edges the cells were squeezed to specks (a band of dashes): one size.
The traced paths are also smoothed and pushed clear of the rock now
(`_smooth`, `_clear`), so a strand can't fold or let the rock through.
