# Arenas — laying out a fight by hand

Each fight can have an **arena scene** that you open in Godot and arrange
with the mouse. The game builds its usual world from code and then applies
your arena on top.

- The arena file: `game/arenas/<beast_id>.tscn`. The Cinder Jackal's is
  `game/arenas/cinder_jackal.tscn`.
- The code that reads it: `game/arenas/arena.gd` and `_apply_arena()` in
  `game/views/combat_3d.gd`.

## Opening it

1. Start Godot (Desktop → *Card Game* → *Godot 4.7.1*) and open the
   `game/` project.
2. In the **FileSystem** dock, double-click `arenas/cinder_jackal.tscn`.

You'll see the whole fight, frozen: the jackal, the climb stones, both
hunters on their rocks, the floor, lava and cliffs. That frozen copy is the
**Ghost**. The floor, cliffs and lava in it are only there so you can see
what you're arranging around: you can't select them, they're never saved
into your scene, and the game never shows them.

**See it the way the game does:** select **`GameView`** (under `FrogStart`)
in the Scene dock and tick **Preview** at the top of the 3D view. You're
looking at the opening shot. Untick Preview to fly around freely again
(hold right-click + WASD).

## Moving the jackal, the stones and the hunters

Click the piece you want in the 3D view, then drag it with the move tool
(**W**). Clicking the jackal, a stone or a hunter selects its **marker**,
and the piece moves with it. What you drag is what the game uses:

| Marker | What it places | Scale (**R**) does |
|---|---|---|
| `BeastSpot` | where the jackal stands | grows or shrinks the jackal |
| `FrogStart` | where the Frog (player 1) starts, on its rock | nothing |
| `GoblinStart` | where the Goblin (player 2) starts | nothing |
| `FrogPath/Stone_1 … 6` | the Frog's climb stones, bottom to top | sizes the stone |
| `GoblinPath/Stone_1 … 6` | the Goblin's | sizes the stone |

The hunters hop onto their own stones wherever you put them, so keep each
path climbable: bottom stone near the start, top stone up by the jackal.

**Ctrl+S** saves, then play the fight to see it. Delete a marker and that
thing goes back to where the code puts it.

The pieces on the markers are previews, not part of your scene. Copying a
marker copies only the cross, and a seventh `Stone_7` marker does nothing
(each path has six climbing stones). For extra stones to look at, drag
`arenas/props/stone.tscn` from FileSystem onto **Props**, then copy it
with **Ctrl+D** as often as you like. Those are real objects: they show in
the game, but hunters don't hop on them.

## The camera

`GameView` is the camera shot. Turn **Keep Built Camera** off (root node)
and the game uses your framing instead of the code's orbiting camera:

- Move or rotate `GameView` with Preview on until the shot looks right.
  Change **Fov** in the Inspector to zoom.
- It is a child of `FrogStart`, so the shot is "this far from the hunter".
  In the game it rides along with whichever hunter the camera follows,
  including up the climb, and is mirrored for the Goblin.
- Dragging with the mouse in the game (the dev free camera) still
  overrides it while you hold it.

## The switches

Click the root node (`Arena_cinder_jackal`). The Inspector shows:

| Switch | Off means |
|---|---|
| **Keep Built Floor** | no ground disc and no generated cracked floor |
| **Keep Built Walls** | no cliff ring and no flank rocks |
| **Keep Built Lava** | no lava ring and no heat haze |
| **Keep Built Embers** | no rising embers |
| **Keep Built Lighting** | the code's sun, fog and sky are off, and this scene's `Lighting` node is used instead |
| **Keep Built Camera** | the code's orbiting camera is off, and `GameView`'s shot is used instead |
| **Show Ghost** | hides the frozen fight while you work (editor only) |

Everything starts **on**, so the arena changes nothing until you flip
something.

## Adding your own pieces

Drag anything into the **`Props`** node: a `.glb` model from
`assets/3d/env/` (or anywhere in the project), or a basic shape for
blocking out (`CSGBox3D`, `CSGCylinder3D`). Move, rotate and scale it with
the usual tools (W / E / R). It stands exactly there in the game.

Good blocking-out habit: build the concept's parts list
(`design/concepts/arena/BRIEF.md`) as rough boxes first, check the shot,
and only then replace boxes with real models.

## The Cinder Jackal's set (`arenas/props/ember/`)

The jackal's environment, built from the arena-05 concept: everything sits
under **`Props/EmberSet`**, one piece per node, so select any piece and drag
it like a prop.

| Piece | What it is |
|---|---|
| `Floor` | cracked basalt plates; lava glows up through the cracks |
| `Lava` | the lava sheet under everything, and a row of glow lights on the shore |
| `CliffsNear/Mid/Far` | stepped walls round the back, fading into the haze |
| `ShardTall/Mid/Small_N`, `Rubble_N` | jagged rocks with glowing veins |

**The Meshy rocks** (2026-12-04) take over from the code-made rocks
wherever they exist: `rock_spire`, `rock_cluster`, `rock_boulders`,
`rock_cliff` (a ring of them round the back) and `rock_stone`, the climb
stone. The models are in `assets/3d/env/ember/`. Their reference pictures
and Meshy task records are in `design/concepts/arena/meshy/`.
`tools/build_ember_models.gd` turns them into pieces. Their glow comes from
`painted_rock.gdshader`: each `rock_*_mat.tres` has **Rock Brightness**,
**Crack Gain** (crack glow) and **Ember Gain** (the dark crust's warmth).

**Climb stones from Meshy:** with **Keep Built Stones** off (root node,
*Climb stones*) the game's own stones hide and `rock_stone` stands on each
marker, its slab top where the hunter lands. Its column stretches down to
the floor however high you drag the stone.

To add more, drag `rock_spire.tscn`, `shard_tall.tscn` (or any other piece) from
`arenas/props/ember/` onto `EmberSet` and **Ctrl+D** it.

**Detailed versions** (2026-12-04): all five rocks were remade with Meshy's
detailed settings (meshy-t2.5 smart topology, meshy-7 PBR textures at 4K).
The big source files sit in `design/concepts/arena/meshy/<rock>/hd/` and are
not in git (about 60 MB a rock); the builder bakes the mesh plus 2K albedo,
normal and roughness maps into the game. Each `rock_*_mat.tres` gains
**Normal Depth** (surface relief), **Rough Floor** and **Specular Amount**.

**Heat haze and glowing embers** are pieces too, in `EmberSet`:

| Piece | What it does | Tune it with |
|---|---|---|
| `HeatHaze` | a band of shimmering air over the lava, strongest at its foot | move or scale it; **Strength**, **Glow Gain** on its `Band` material |
| `EmberGlow` | small flickering lights drifting up off the lava, lighting the rocks they pass | **Size** (the box they rise through), **Count**, **Energy**, **Reach** |

Drag in more from `arenas/props/ember/heat_haze.tscn` / `ember_glow.tscn`.

**Colours and glow** live in the materials next to them: `rock.tres` (shards,
columns), `floor.tres`, `cliff.tres`, `cliff_far.tres`, `lava.tres`.
Double-click one, then change **Vein Cover** (how much rock has cracks),
**Vein Gain** (how bright), **Top Color** / **Side Color**, or the lava's
**Gain** and **Flow**. Every piece using it changes at once.

**Columns:** each climb stone stands on a twisted column down to the floor.
It follows the stone's marker as you drag it. Set **Stone Column** (root
node, *Climb stones*) to empty for none.

**Rebuilding the pieces** (new shapes) re-runs the generator. It keeps the
`.tres` materials you've tuned:

    G:\Godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game --script res://tools/build_ember_set.gd

Add `-- apply=res://arenas/cinder_jackal.tscn` to also reset `EmberSet` to
the generator's layout and dusk lighting. That throws away your moves
inside `EmberSet`, so it's rarely what you want.

## The beast: drawn or 3D

Root node, **Beast** group: **Beast Model** picks the drawn jackal (the
default) or the rigged 3D model (`cast/cinder_jackal_v3.glb`, the crowned titan, design C), so you can
compare them. **Model Scale** sizes the 3D one (times BeastSpot's scale).
The climb stones stay where they are either way.

## Lighting

`Lighting` holds a copy of the fight's current light: a `WorldEnvironment`
(sky, fog, ambient, colour grade) and three lights (`Sun`, `Fill`, `Rim`).
Turn **Keep Built Lighting** off and these take over in the game. Change the
light colours and angles, the fog and the sky in the Inspector.

Since the PC build moved to Forward+ (2026-12-04) the `WorldEnvironment`
also has **SSAO** (contact shadows in creases), **SSIL** (light bouncing off
nearby surfaces) and **Volumetric Fog** (warm haze with depth, lit by the
lava and ember lights). Each has an on/off box and an intensity.

**One catch:** the drawn jackal's colours are corrected for this light's
**Tonemap** (mode, exposure, white) and **Adjustments** (contrast,
saturation). Change those and the drawing goes off-colour until you
re-measure it (it takes a few seconds, and needs a window, not headless):

    G:\Godot\Godot_v4.7.1-stable_win64_console.exe --path game --script res://tools/drawn_lut3d.gd -- e0=0.0 emax=2.0

Fog, glow, SSAO, SSIL and the lights themselves don't need it.

## Refreshing the Ghost

The Ghost is a snapshot. The easy way to keep it current is to open the
arena with `tools\edit_arena.cmd` (the desktop "Jackal Arena_Edit"
shortcut runs it). It re-bakes the Ghost first whenever the views code,
the arena scenes or the 3D models are newer than it, then opens the
editor. If the editor is already open, reopen the scene after a bake.

To bake by hand after the fight's code changes (new stones, a bigger
beast), run this and then reopen the scene:

    tools\bake_arena.cmd                 (the Cinder Jackal)
    tools\bake_arena.cmd bog_leech       (any other beast)

The same command creates a brand-new arena for a beast that has none. For
an arena that exists it only adds markers that are missing (where the code
puts those things today). It never moves or removes anything you placed,
so your work is safe. The Ghost files (`*_ghost.scn`) are not in git; bake
to get them.

## Not editable yet

- **How many stones**: the count comes from the beast's climb (six). You
  can move and size each one, not add a seventh.
- **Separate climb and strike shots**: one GameView shot is used for the
  whole fight.
