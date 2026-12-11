# SOUND — what plays when

Owned by the sound agent (started 2026-12-11). Nick sends sound requests there.

## How sound works

- **Effects:** `game/ui/sfx.gd` (`class_name Sfx`, static, not an autoload).
  `Sfx.play("event")` loads `res://audio/<event>` (.ogg, then .wav, then .mp3).
  Events in `DEFS` fall back to a code beep if the file is missing; events in
  `FILE_ONLY` stay silent instead. Four players, round robin.
- **Volume:** `VOLUME_DB` per event, plus three sliders in Settings > Audio:
  Battle, Card (`CARD_EVENTS`), Menus (`MENU_EVENTS`). Everything else is Battle.
- **One sound per card** (Nick, 2026-12-09): for 1.5 s after `card_play`, the
  card's own effects (`attack`, `strike_weakpoint`, `climb`, `reach_sigil`,
  `block`) are muted.
- **Music:** `game/ui/music.gd`, looping `res://assets/music/<track>.ogg`.
  The folder is **empty**: the Kenney tracks were removed (Nick, 2026-12-10),
  so there is no music, and Settings hides the Music switch.
- **Synth sounds feel arcadey** (Nick, 2026-12-11). gen_sfx.gd now has growl
  tremolo (`am_*`), two-pole filters (`poles`) and a stone-room echo (`room`).
  Real CC0 recordings would beat it; ask Nick before downloading any.
- **Making sounds:** `game/tools/gen_sfx.gd` synthesizes .wav files. Bake only
  what you name, or the .wav twins shadow the .mp3s:
  `Godot --headless --path game --script res://tools/gen_sfx.gd -- stagger felled click`
  then `Godot --headless --path game --import`.

## What plays when

| Moment | Event | File | Notes |
|---|---|---|---|
| Card dealt into hand | `card_select` | mp3 | -12 dB |
| Card hover (rises out of fan) | `card_select` | mp3 | -12 dB |
| Card played (tap, timed circle, ally target) | `card_play` | mp3 | every play, same sound |
| Timed hit missed | `slip` | ogg | on top of `card_play` |
| Timed hit landed | — | — | no extra sound; `nail` exists but is never played (one sound per card) |
| Pick a card for a choice (scry, select) | `card` | mp3 | -9 dB |
| Switch hunter / take back End Turn | `card` | mp3 | |
| End Turn | `end_turn` | ogg | |
| Hunter climbs a foothold | `climb` | mp3 | muted if a card just played it |
| Hunter reaches the weak point | `reach_sigil` | ogg | muted if a card just played it |
| Hunter falls / beast bucks | `shake` | ogg | also on a lost grip |
| Hit on the beast (flinch) | `attack` / `strike_weakpoint` | ogg | usually muted: a card just played |
| **Knockback (20+ damage)** | `stagger` | wav | **new 2026-12-11**; not muted by the card rule |
| Beast wind-up: fire breath | `beast_inhale` | wav | low throaty growl, heat hiss at the end; one sound per move (`Sfx.BEAST_MOVE_SOUND`) |
| Beast wind-up: claw sweep | `beast_snarl` | wav | snarl + claw swish |
| Beast block (guard) | `beast_guard`, then `beast_guard_fall` | wav | matches the lava-rock shield: bursts out of the lava (0-0.25 s), grinding rise, hissing circle; `Sfx.play_at` drops the fall + splash at hand - 0.65 s |
| Beast wind-up: enrage / curse / weaken | `beast_howl` | wav | |
| Beast wind-up: regen | `beast_mend` | wav | |
| Beast wind-up: meteor slam, anything unlisted | `roar` | mp3 | -14 dB (Nick: too loud) |
| Fireball launched | `fireball` | mp3 | -3 dB |
| Fireball lands | `fire_hit` | mp3 | -4 dB |
| Hunter hurt | `hurt_frog` / `hurt_goblin_mech` | mp3 | falls back to `hurt` |
| **Beast felled** | `felled` | wav | **new 2026-12-11**; 2.1 s slump + ground slam + hiss |
| Run won / lost screen | `win` / `lose` | ogg | |
| Rewards, map | `reward`, `lock`, `card` | ogg | |
| **Main menu buttons** | `click` | wav | **new 2026-12-11**; -10 dB, Menus slider |
| Main menu | music `menu` | none | no file: silent |
| Combat | music `combat` | none | no file: silent |

## Still missing

1. **Music.** None at all. Menu and combat are silent underneath.
2. **Arena ambience.** No lava bubbling or fire crackle in a lava arena.
3. **No bite.** The jackal has no bite animation: every single attack is the
   fire breath (since d1860ff6), the claw sweep plays the punch. Nick hasn't
   seen a bite in 10 turns (2026-12-11) — needs an animation owner, not sound.
4. **Block.** `block` exists but nothing plays it: gaining block and a hit
   soaked by block are both silent.
5. **Buttons outside the main menu** (settings, pause, rewards' own buttons,
   lobby) have no click.
6. **Beast footsteps / landing** after a lunge: silent.
7. `nail` (a good timed hit) is baked but unused, by Nick's one-sound rule.

## Loud and quiet

- Not measured: no ffmpeg here, and agent runs use the Dummy audio driver.
  Levels below are from the code and Nick's past notes.
- Two sources sit side by side: old synthesized .ogg (Jul) and ElevenLabs .mp3
  (Dec). They were never levelled against each other. Expect the .ogg blips
  (`end_turn`, `lock`, `reward`) to feel thin next to the .mp3s.
- `roar` was cut to -14 dB (Nick: too loud). `card`, `card_select` cut 9-12 dB.
- `fireball` and `fire_hit` sit at -3/-4 dB with nothing quieting them: likely
  the loudest moment in a fight, with two at once when both hunters are hit.
- Only four players: a fire volley at both hunters plus cries can cut a sound
  short.
- `growl.ogg.import` has no `growl.ogg`; nothing plays `growl`. Leftover.
