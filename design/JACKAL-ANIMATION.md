# The jackal's animation — what is wrong with it (2026-12-06)

Nick: "look into the animation of the jackal. it has plenty of issues". The list is below; the fixes came the same day.

## Fixed (2026-12-06, later)

Everything in `BEAST_CLIPS` and `graft_beast_clips` (`combat_3d.gd`); measured with `anim_lab.gd`, then shot in the real arena with `shot.cmd ... turnat=` / `strikeat=`.

| Issue | Fix | Measured |
|---|---|---|
| 1. Swivels side-on | `front_clip` turns each clip once so frame 0 faces the hunters; `counter_clip` twists the spine against the hips' turn | Every clip starts at 0° yaw; feet slide no more than raw |
| 2. Short blends | `BEAST_BLENDS`: 0.5–0.7 s into and out of moves; the walk home starts where the stagger ends and ends on the idle's frame 0 | hit→recover 0 m, recover→idle 0 m |
| 3. Skating on quick hits | A small hit plays `flinch`: 0.75 s, made from the idle pose, a 40% lean toward the stagger, and back. Only a weak-point hit plays the full stagger. Nothing interrupts a stagger in progress | flinch in/out 0 m |
| 4. Punches for Block | `BEAST_MOVE_CLIP`: attack/leech → punch; claw sweep/attack-all → **slam**; enrage/frail/curse → **taunt**; block/regen → **guard** (Punch_Combo's high guard, held) | All four seen in the arena |
| 5. Three punches, one blow | The attack is trimmed to the haymaker (`trim [0.46, 1.0]`) | The blow lands at ~1.0 s |
| 7. Shrinks when hit | Recoil keeps the push-back, drops the scale | — |
| 10. Hand deals mid-swing | The hand waits for the clip, less 0.3 s; the lunge reads its strength from the clip | — |

Fixed later the same day (Nick: "start there"):

| Issue | Fix | Measured |
|---|---|---|
| 6. Left foot floats | No frame of Idle sets it down (always 2.1 cm up, toe 2.9; the right 0.5). An offline solve re-bent both legs on the held pose; `JACKAL_PLANTED_LEGS`, applied by `pin_clip` | idle and flinch: both feet within 0.1 cm of rest, no slide |
| 9. Death falls flat into the lava | `death` stops at the forward sag onto its knees (`trim` [0, 0.47]), holds it (`hold` 3.4 s), and sinks the whole titan under the lava (`sink`, `death_sink`) | seen in the arena with `shot.cmd state=3dreward deathat=` |
| Static pieces | The smoke ribbons, the forearm's smoke curl and the shoulder's flame hook are gone from `cinder_jackal_v3.glb` itself (`tools/clean_glb.gd` rewrites only its index list from `files/meshy/jackal/cinder_jackal_v3_raw.glb`) | same 26042 triangles the old load-time cut left; bones and all six clips identical |
| Flame curls on the right forearm | They were the arm's own skin bent outward, so cutting them left holes. `clean_glb.gd radial=` presses those vertices back onto the forearm's curve (2516 vertices, paint kept, no triangle removed) | from every side, nothing past the forearm's surface (`_test_jackal_forearm_has_nothing_sticking_out`) |

Blender (4.1.1, now on G:) was tried for the model and NOT used: its glTF round trip keeps every pose but flips some bones' rest orientation 180 degrees (Spine02), and the fight's clip fixes work in bone-local axes.

Still not touched: foot slide (8, back to the raw clips' numbers). The guard is a held pose, not a real block; a Meshy Block clip would beat it, but every move now reads differently, so no credits were spent.

**How it is built.** `cinder_jackal_v3.glb` is a Meshy model on a 24-bone humanoid rig, carrying six Meshy library clips. The fight uses four of them, reworked at load by `graft_beast_clips` in `combat_3d.gd` (`BEAST_CLIPS`):

| Fight clip | From | What the game does to it |
|---|---|---|
| idle | Idle | Every bone held at frame 0, then a fake 4 s breath in the spine. 8 s, loops. |
| attack | Punch_Combo | Slowed 1.35×, snout held rigid. 3.33 s. |
| hit | Hit_Reaction | Slowed 1.3×. 2.12 s. |
| recover | made by the game | The legs from hit, played in reverse; the upper body in the idle pose. 3.4 s. |
| death | dying_backwards | Slowed 1.4×. 3.08 s. |

The fight's own code also moves the whole body on top of the clips:
- **Lunge:** the body slides toward the hunters and tips 0.15 rad during its turn.
- **Recoil:** each hit the hunters land shrinks the whole beast and shoves it back.

Measured with **`game/tools/anim_lab.gd`** (new). It poses every clip at 60 fps and measures root drift, foot slide, floor contact, loop seams, hand-offs and jitter, and renders front and side contact sheets. Sheets and numbers are in `files/renders/anim/`.

## The issues, worst first

### 1. It swivels side-on for every attack and every hit, then snaps back

The idle had its body-turn stripped so it faces the camera (`face_front`). **The attack, hit and walk-home clips were not.** They play in Meshy's own facing, about 60–90° off.

![[files/renders/anim/attack_front.png]]

- **Every enemy turn**, the jackal turns its shoulder to the hunters in the 0.3 s blend.
- **Mid-punch it shows them its back.** In the side sheet, frames 7–11, the haymaker swings away from the camera.
- **After a hit** it stays side-on for the whole 5.5 s stagger and walk home, then snaps square to the camera.

### 2. The blends are far too short for the pose gaps

The jump between the last pose of one clip and the first pose of the next, crossfaded over 0.3 s:

| Hand-off | Biggest bone jump |
|---|---|
| idle → attack | 1.24 m |
| attack → idle | 1.24 m |
| idle → hit | 1.10 m |
| hit → recover | **1.28 m** |
| recover → idle | 0.91 m |

The rig is 3.1 m tall, so each hand-off moves an arm or the whole body a third of its height in 18 frames. That reads as a lurch.

- **Idle → attack:** the idle hangs the arms at the hips, while Punch_Combo starts in a high boxing guard.
- **Hit → recover:** the upper body snaps from the stagger pose to the idle pose. "recover" takes the upper body from idle, not from where the stagger left it.
- **Recover → idle:** a 0.9 m snap. The walk home ends on Hit_Reaction's first frame, which is not the idle's first frame, so the hips are in a different place when the idle takes over.

### 3. The stagger slides the beast 1.16 m sideways, and quick hits make it skate

Hit_Reaction carries its steps in the hips: 1.16 m to the side, ×2.6 model scale in the fight. That is real root motion played as a bone, so:

- **Every hit** steps the beast sideways on its spot in the lava, then "recover" walks it back over 3.4 s.
- **Two quick hits** (a normal turn) replay "hit" from its first frame mid-walk. The 0.3 s blend drags the hips from wherever they were back to the start of the stagger: **the beast skates home, then staggers again.** A three-card turn means it is almost never standing still.
- **Even a 1-damage chip** (or anything that drops its HP) plays the full stagger (`_strike` → `_beast_play("hit")`).

### 4. It punches for every move, even Block

The beast's turn (`_begin_enemy_turn`) always plays "attack", whatever the intent says.

- **Block 5** throws a three-punch combo at nobody.
- **The claw sweep, attack-all, enrage, frail and curse** all look like the same punch.
- The two clips that would fit, **Charged_Ground_Slam** (a sweep or attack-all) and **Chest_Pound_Taunt** (enrage), are already in the file, unused.

The telegraph is half of checks 6 and 8 in [[PLAYABLE-MINUTE]]: you cannot read "get down" from the same punch every time.

### 5. Three punches, one blow

Punch_Combo is a combo: a jab, a jab, then a haymaker. Damage lands once, at 0.65 of the clip, the haymaker. The first two jabs connect with the air while the hunter's HP doesn't move. The last 1.2 s of the clip is the jackal recovering after the number has already landed.

### 6. A frozen statue that "breathes", then a jolt on any hit

The idle has every bone pinned to one frame, with a 0.8° nod in the spine. That is what was asked for (Nick, 2026-12-06: "minimal movement"). But:
- **Next to the busy clips the contrast is extreme.** Dead still, then a 1.2 m lurch into a side-on boxing guard.
- **The left foot floats 2 cm** above its rest height for the whole fight. Idle's frame 0 has it lifted.

### 7. The whole beast shrinks when you hit it

The recoil (`_beast.scale *= 1 - punch × 0.10`) shrinks the titan **10% on a weak-point hit**, 4.5% on a normal one, and 6% at death, all at once, then grows it back. This is the "it gets bigger and smaller" effect Nick removed from the breathing on 2026-09-08. It came back through the hit.

### 8. Feet slide and sink

| Clip | Foot slides while planted | Lowest point vs. rest |
|---|---|---|
| attack | right foot 16 cm | 1.7 cm under |
| hit / recover | 8–13 cm | 3 cm under |
| death | 4–5 cm | 9 cm under |

Raw Punch_Combo's right toe also shakes: it reverses direction 8 times between frames.

### 9. Death falls backwards into the lava and lies flat

dying_backwards drops the hips 0.9 m and moves them 0.94 m away from the camera. With the beast sunk to its feet in the lava, it ends lying flat at the lava line, probably half under it. That needs a look in the real arena.

### 10. The game's own turn timing fights the clip

- The beast's turn is 0.4 s hold + 2.17 s to the blow + 0.5 s, then the hand comes back. **The clip runs 0.7 s past that**, so the new hand deals while the jackal is still finishing its swing.
- The body lunge (`beast_lunge`) rears back during the hold while the clip is already throwing its first jab. The two motions disagree on the beat.

## Tools we could use

| Tool | What it gives | State |
|---|---|---|
| **anim_lab.gd** (new) | Numbers and contact sheets per clip, raw or as the fight builds them. Re-run after any change. | In `game/tools/` |
| **Meshy animate** | 805 library actions for this rig, incl. Block 1–10, Angry Stomp, Angry Ground Stomp, Heavy Hammer Swing, Zombie Scream, Hit Reaction 1 / to Waist, Leopard Roar. Also **text-to-motion** for a custom clip ("a stone titan slams both fists into the ground"). Up to 10 actions merged into one file. | CLI 0.8.9, signed in. Costs credits — propose before spending. |
| **Godot 4.7 built-ins** | Root motion (AnimationTree `root_motion_track`: the stagger moves the node instead of sliding the bones), AnimationTree state machine with per-transition blend times, **LookAtModifier3D** (the head tracks the hunter it is about to hit), SkeletonIK / TwoBoneIK modifiers to pin the feet. | Free, already here. |
| **Blender** (headless Python) | Re-key clips: strip the hip yaw from every clip, bake root motion out, add hold frames, author a custom Block. | **Not installed.** `build.cmd` points at `C:\Program Files\Blender Foundation\Blender 4.1`, which went with the C: wipe. Reinstalling is a download — ask first. |
| **Mixamo** | Free humanoid library, retargetable onto this rig through Godot's SkeletonProfileHumanoid. | Needs Nick's Adobe sign-in. Meshy's catalog likely covers it. |
| **Cascadeur** | Physics-assisted keyframing by hand; good for a heavy titan. | A desktop app Nick would drive; free tier. |
