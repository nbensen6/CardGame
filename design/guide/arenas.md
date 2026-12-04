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
**Ghost**. It's there only so you can see what you're arranging around. You
can't select it, it's never saved into your scene, and the game never
shows it.

**See it the way the game does:** select **`GameView`** in the Scene dock
and tick **Preview** at the top of the 3D view. GameView sits where the
fight's camera starts, so you're looking at the opening shot. Untick
Preview to fly around freely again (hold right-click + WASD). GameView is
for the editor only; moving it doesn't move the game's camera yet (that's
slice 3).

## The switches

Click the root node (`Arena_cinder_jackal`). The Inspector shows:

| Switch | Off means |
|---|---|
| **Keep Built Floor** | no ground disc and no generated cracked floor |
| **Keep Built Walls** | no cliff ring and no flank rocks |
| **Keep Built Lava** | no lava ring and no heat haze |
| **Keep Built Embers** | no rising embers |
| **Keep Built Lighting** | the code's sun, fog and sky are off, and this scene's `Lighting` node is used instead |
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

## Lighting

`Lighting` holds a copy of the fight's current light: a `WorldEnvironment`
(sky, fog, ambient, colour grade) and three lights (`Sun`, `Fill`, `Rim`).
Turn **Keep Built Lighting** off and these take over in the game. Change the
light colours and angles, the fog and the sky in the Inspector.

## Refreshing the Ghost

The Ghost is a snapshot. After the fight's code changes (new stones, a
bigger beast), run this and then reopen the scene:

    tools\bake_arena.cmd                 (the Cinder Jackal)
    tools\bake_arena.cmd bog_leech       (any other beast)

The same command creates a brand-new arena for a beast that has none. It
never overwrites an arena that already exists, so your work is safe. The
Ghost files (`*_ghost.scn`) are not in git; bake to get them.

## Not editable yet (next slices — see design/ROADMAP.md, Phase 1)

- **The climb stones**: where they are and how many. Still placed by code
  around the beast.
- **Where the jackal stands.**
- **Camera shots**: rest, climb and strike framing.

Moving one of these today means a code change. Each will get a marker you
drag in this same scene.
