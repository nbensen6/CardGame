# Asset style sheet: one way of making things, a new place each level

Nick, 2026-12-07: "can you build a style sheet using the jackal as a
reference? keep in mind each level will be different so i want the art style
to change per level, but the asset generation style to match."

![[art/style-sheet/style-sheet.png]]

**The anchor** is the Cinder Jackal *as it looks in the fight*:
`cinder_jackal_v3.glb` wearing its SURFACE_FINISH (`beast_painted`, orange
outline, facets). Judge new assets against
`design/art/style-sheet/anchor-jackal.webp`. Don't judge them against the raw
model in a grey turnaround, because without the finish it looks like a
different game. Don't use the October concept or TARGET.png either; both are
older than the jackal you fight now.

Rebuild the sheet with `game/tools/style_sheet.gd` (the command is in its
header). The per-level palette lives at the top of that file.

## What never changes: the generation style

Every beast, and every prop at a lower intensity, is made like this in every
level:

1. **Chunky, heroic build.** Oversized shoulders, forearms, hands and feet; a
   small head; simplified anatomy. It should read as one shape at fight
   distance.
2. **Big, smooth plates.** A few large stone-like masses with soft bevels. No
   fine detail and no surface noise; nothing smaller than a fist should read.
3. **Matte and hand-painted.** Soft painted value gradients inside each plate.
   No photo texture, no grit, no gloss on the body.
4. **One base, one energy.** The body is muted and mid-dark: value 25–45 %,
   saturation under 20 %. A single glowing energy colour is the brightest
   thing in frame.
5. **Energy runs in a crack network.** Branching fissures, never stripes or
   spots. They gather in a hub on the chest, fill one charged limb, and light
   the eyes. Most of the body stays dark.
6. **One silhouette breaker.** A crest of dark shards along the back or head:
   spikes, horns, fins or crystals.
7. **The same finish in engine.** Every beast gets `"painted": true` in
   SURFACE_FINISH, with `outline_color` and `glow_color` set to the level's
   energy colour. Props share the plates and cracks at about a third of the
   beast's glow, so the beast stays the hottest thing.
8. **Hunters never recolour.** The frog and the goblin keep their own bright
   colours in every level, so they always stand out against it.

## What changes per level

| Level | BIOME | Base material | Energy | Shards | Particles |
|---|---|---|---|---|---|
| Ember | `quarry_ember` | basalt | lava orange | obsidian | embers |
| Crag | `crag` | slate | storm pale blue | slate flakes | grit, wind streaks |
| Quarry | `quarry` | sandstone | amber gold | quartz | dust |
| Forest | `forest` | mossy bark-stone | spore green | thorn and bark | spores, leaves |
| Marsh | `marsh` | peat and mud-stone | toxic yellow-green | reeds and bone | bubbles, midges |
| Ice | `ice` | glacier stone | frost cyan | ice crystal | snow |
| Ruin | `ruin` | carved sandstone | glyph gold | broken masonry | motes of light |
| Drowned | `drowned` | barnacled sea-stone | aqua teal | coral | bubbles |
| Rift | `rift` | void obsidian | rift violet | floating crystal | void motes |

Light, sky and fog for each level are already in `combat_3d.BIOME`, and
changing them costs no rebuild (CLAUDE.md §12). The exact swatches are in
`LEVELS` at the top of `game/tools/style_sheet.gd`.

## The recipe: the same prompt every time, with only the slots changing

Fill the `[slots]` from the level's row. Leave everything else word for word;
the fixed words are what keep the levels consistent with each other.

**1. Concept image** (Meshy text-to-image, or any image model):

> stylized hand-painted 3D game creature, [CREATURE], chunky heroic
> proportions, oversized shoulders and forearms, big hands and feet, small
> head, simplified anatomy built from a few large smooth [BASE] plates with
> soft bevels, matte painted surface with soft value gradients, no fine
> detail, no surface noise, muted mid-dark body, glowing [ENERGY] fissures
> branching from the chest and down one arm, glowing [ENERGY] eyes, a crest of
> dark [SHARDS] along the back, three-quarter view, full body, plain light
> grey background, soft studio light

Generate three or four, and keep the one that would sit next to the anchor
without looking out of place.

**2. Image to 3D** from that concept (not text to 3D), as in
`design/guide/ai-beast-recipe.md`. Texture prompt:

> hand-painted stylized, matte [BASE] plates, soft painted shading, glowing
> [ENERGY] crack network on the chest and one forearm, glowing eyes, no
> photographic detail, no noise

**3. In engine.** Add a SURFACE_FINISH entry copied from `cinder_jackal_v3`,
with `outline_color` and `glow_color` set to the level's energy colour. Set
the beast's BEAST_BIOME to the level.

**4. Judge it in the fight, next to the anchor.** Use `tools\shot.cmd
state=3d beast=<id> closeup=beast`, then put that shot side by side with
`anchor-jackal.webp`. Go through the eight rules above one by one, and fix
the two worst failures first (`design/guide/asset-loop.md`).

## What doesn't fit yet

- **The hunters** (frog, goblin) are glossier and smoother than the jackal.
  They're exempt from the recolour (rule 8), but they should still get the
  same matte, big-plate finish.
- **Arena props** like the lava pillars and floating stones mostly follow the
  rules already. The ground and backdrop rocks are lower-poly and flatter than
  the jackal; they're the next thing to bring in line.
