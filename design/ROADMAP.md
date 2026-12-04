# Roadmap — to a finished demo fight

Written 2026-12-03, after the C drive reset. Replaces the old
`design/plan/ROADMAP.md` (that file was not in the repo when this was
written). [[TASKS]] stays the live to-do list. This file is the order the
work goes in and why.

**The goal:** one fight, the **Cinder Jackal**, finished enough to show
strangers. It should look intentional, play well for its whole length, and
start from the menu and end on a reward screen that doesn't look like a
placeholder.

**The change in how we work:** Nick places and frames things himself in the
Godot editor. The agent writes systems and code, not layout numbers. Concept
art sets the mood and the parts list. It is **not** a picture to match 1:1
(see [[LOOK-DEBT]] for what that cost last time).

---

## Phase 0 — Reset the workflow  *(short)*

- [ ] Commit the stray changes left from before the reset (`sync.log`,
      `stair_stone_0.jpg`).
- [ ] Retire the automated builder/grader loop (`tools/builder`, the
      "matches TARGET" grading). Archive it; don't delete it.
- [ ] Note the new rule in [[DECISIONS]]: *layout is Nick's, in the editor;
      the agent never hard-codes a position Nick could drag.*

## Phase 1 — Make the fight editable in Godot  *(the revamp)*

Today `combat_3d.tscn` is an empty stage, and `combat_3d.gd` (10,600 lines)
builds and positions everything with formulas. The revamp moves **what
things look like and where they sit** into scenes you can open and drag. It
leaves **how the fight plays** in code.

1. **An arena scene per fight.** `game/arenas/cinder_jackal.tscn` holds the
   ground, lava, cliffs, rocks, sky, lights and fog, all placed by hand. The
   fight loads it instead of building them. New fights start as a copy.
   - [x] **Slice 1 (2026-12-03):** the arena scene, with switches for each
     code-built layer, a `Props` node, its own `Lighting`, and an editor-only
     Ghost of the real fight. `tools\bake_arena.cmd` makes it. How to use it:
     [[guide/arenas]].
   - [x] **Slice 2 (2026-12-03):** markers. `BeastSpot` (scale = size),
     `FrogStart` / `GoblinStart`, `FrogPath` / `GoblinPath` with
     `Stone_1…6` (scale = stone size). Each carries its real piece in the
     editor. The bake adds missing ones and never moves Nick's.
   - [x] **Slice 3 (2026-12-03):** one camera shot. `GameView` under
     `FrogStart`, used when **Keep Built Camera** is off; it rides with the
     followed hunter and is mirrored for the Goblin.
2. ~~**Placement markers.**~~ Done in slice 2. Missing marker = today's
   formula.
3. **Camera shots you frame yourself.** One shot done (slice 3). Still to
   do: separate `Shot_Climb` and `Shot_Strike` that the game blends
   between, if one shot turns out not to be enough.
4. **Beast and hunters as scenes.** `jackal.tscn`, `frog.tscn`,
   `goblin.tscn`, each with its scale, offset and effects (embers, glow)
   editable there.
5. **Feel numbers in one Inspector file.** Grow `core/feel.gd` into a
   `fight_tuning.tres` resource: timers, damage feel, camera lag and hit-stop
   are all sliders in the Inspector.
6. **Split `combat_3d.gd`** into camera, climb route, hand and effects. This
   was already in [[TASKS]], and the revamp makes it unavoidable.
7. *(Optional, later)* An in-game **edit mode** key: pause the fight, drag a
   stone, save.

**Done when:** you can move the jackal, re-route the stones and re-frame
the climb shot without asking an agent, and the fight still plays.

## Phase 2 — Concept art, used the right way

Concept art answers **"what should this feel like and what's in it"**, not
"where exactly does each pixel go".

The loop for each piece:
1. **Brief.** The agent writes a short prompt sheet: subject, mood,
   palette, **16:9 framing** (the game's real shape, not a square), and what
   it is for.
2. **Generate.** Nick makes 4–8 variations in his image tool.
3. **Pick and mark up.** Nick chooses one and notes what he likes ("this
   sky", "these rocks", "not the stones").
4. **Break it down.** The agent turns the pick into a parts list: models,
   textures, palette, lighting values.
5. **Build parts.** Meshy, Blender or hand-made, each through
   `guide/asset-loop.md`.
6. **Nick places them** in the arena scene from Phase 1.

Concept boards live in `design/concepts/<piece>/`. Pieces for the demo, in
this order:

| # | Piece | Why first |
|---|-------|-----------|
| 1 | **Arena, wide 16:9**: what's behind and beside the jackal, how deep the space is, what holds the stones | Fixes the "boxed in" problem in [[LOOK-DEBT]] at the source |
| 2 | **Climb route / stones**: what they are and what holds them up | They currently read as "stickers on the glass" |
| 3 | **Jackal turnaround + attack poses** | It is the star; its moves need readable silhouettes |
| 4 | **Hunters (Frog, Goblin) at fight scale** | Readability next to a colossus |
| 5 | **Reward screen + menu** | Currently a placeholder blue sky |
| 6 | **Hit / climb / sigil effects** | Feel, last |

## Phase 3 — Make the minute play well

Work through [[PLAYABLE-MINUTE]] with Nick judging. Its 2026-10-19 findings
are the starting list:
- The climb and the fight barely touch: only 10 of 187 cards and 1 of 9
  jackal moves care about height.
- The grip timer has no decision attached to it.
- The timed sweep rewards the wrong thing.
- The Goblin's first minute is "wait".

## Phase 4 — Demo wrap

- [ ] Menu → fight → reward → "thanks for playing", with no dead ends
- [ ] Audio pass (music + hits) per `guide/audio-guide.md`
- [ ] Windows export that runs on a clean machine
- [ ] Short capture (30–60s) for showing people / a Steam page later

---

## Decided

- **Demo is solo** (you hold both hunters). Online co-op comes after the demo
  (Nick, 2026-12-03).
- **Phase 1 and Phase 2 run in parallel.** Nick generates concept art while
  the agent builds the editable arena (Nick, 2026-12-03).

## Open questions for Nick

- **Image tool:** Meshy is the 3D tool. Its key still works: balance 1,600
  credits (1,500 permanent + 100 monthly) on 2026-12-03. **But the plan has
  lapsed to free, and Meshy refuses every new task on the free plan** (tried
  2026-12-03), even with credits on hand. Renewing at
  meshy.ai/settings/subscription unlocks both the 3D models and Meshy's
  image generator. Which tool makes the 2D concept pictures is still open.
- **Edit mode in-game (Phase 1.7):** wanted, or is the Godot editor enough?
