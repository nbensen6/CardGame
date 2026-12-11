# Card art — starter deck plan (Frog + Goblin)

Style: **B′, matched to Nick's Canva cards** (approved 2026-12-04, see
`style-test/README.md`). Image-to-image, `gpt-image-2-5-flare`, 3:4, refs
`game/assets/cardart/lily_pad.png` + `tongue_snap.png`, same style prefix as
round 2. 12 credits per image.

## Rules from Nick
- **Mix the bosses.** No single beast dominates; each beast at most once or
  twice across the two decks, and some cards have no beast at all (camp, sky,
  forest). The bosses are described in words. The game's boss portraits are
  rough low-poly stand-ins and would drag the style toward blocky 3D if used as
  references.
- **Later these cards become 3D / animated.** So that this art can be built
  on rather than thrown away:
  - Every card shows the hunter whole: no cropped limbs, not hidden behind
    grass. The subject has a clear silhouette against a calmer background, so
    the character and background can later be cut into layers (parallax, or a
    rigged 2D/3D hunter on a painted plate).
  - One fixed design per hunter, the same on every card, so one rig or one 3D
    model fits them all. The Goblin's design is approved before its cards.
  - Keep every source image and task id here. Meshy tasks expire after ~3
    days, so everything is downloaded at once, never left only on Meshy.
- Frog follows the Canva frog: no gear (unchanged unless Nick says otherwise).

## Frog — 6 images (72 credits)

`tongue_snap` keeps Nick's Canva art. `pounce` and `hop` are done (round 2).

| Card | Does | Scene | Beast |
|---|---|---|---|
| leap | Climb 3 | frog springs high up the carved shell of a giant tortoise, glowing glyphs | Glyph Tortoise |
| scramble | Climb 1 | frog scrambles up the shaggy mossy flank of a huge bear | Grove Bear |
| flick | Deal 2 | night forest, frog flicks its tongue at a big pale moth's wing | Gloom Moth |
| leapfrog | All climb 2 | frog crouches as a boost; the Goblin vaults off its back up an icy cliff | Frost Sentinel (behind) |
| take_aim | Draw 2 | frog on a high branch, eyes narrowed, watching a serpent coil in the clouds | Gale Serpent |
| brace (redo) | Gain 5 Block | frog dug in, leaning into the hit as a thorny boar charges | Bramble Hog |

## Goblin — 9 images (108 credits)

First **one design image** of the Goblin in the Canva style (green, big ears,
brass goggles, leather harness, blue tank jetpack, blue shorts, from the 3D
model `game/assets/portraits/goblin_mech.png`). Nick approves it; it becomes
the third reference for every Goblin card and for Leapfrog.

| Card | Does | Scene | Beast |
|---|---|---|---|
| goblin_jetpack | Primed next turn | goblin's jetpack sputters to life on a windy ledge, a big hawk circling | Eyrie Hawk |
| satchel_charge | Deal 6 | goblin tosses a fizzing satchel at a charging ram, boom | Boulder Ram |
| grappling_arm | Pull ally up | goblin's mechanical arm hauls the frog up a dripping, weed-hung cliff | Drowned Colossus |
| meld | Fuse two cards | camp workbench at night, goblin welding two gadgets into one, sparks | none |
| burn_coal | Burn to cheapen | goblin stokes a little furnace on its back, embers, volcanic slope | Cinder Jackal (far) |
| build_grapple | Build a tool | goblin tinkering a grappling hook on a swamp log | Mire Snapper (eyes in the water) |
| build_mech | Gain Block | goblin in a stubby little mech suit blocking a lashing tail | Thrasher |
| catapult | Ally climbs 2 | goblin's catapult flings the frog up the side of a giant ox | Yoke Ox |

Beasts used across both decks: Stone Warden (pounce), Glyph Tortoise, Grove
Bear, Gloom Moth, Frost Sentinel, Gale Serpent, Bramble Hog, Eyrie Hawk,
Boulder Ram, Drowned Colossus, Cinder Jackal, Mire Snapper, Thrasher, Yoke Ox.

## Cost

15 images × 12 = **180 credits**, plus up to **36** for redoing a broken one
(wrong subject, text, off-model hunter): **at most 216**. Balance 2,264 on
2026-12-04. Order: Frog cards that don't need the Goblin → Goblin design
(stop for Nick's OK) → Goblin cards + Leapfrog. Nothing goes into
`game/assets/cardart/` until Nick picks; he can upload approved ones through
the Card Lab, or tell me to place them.

## Log

- 2026-12-04, deck round 1: 5 Frog cards (leap, scramble, flick, take_aim,
  brace v2) + goblin_design, all first try, no redos. 6 × 12 = **72 credits**
  of the 216. Images in `deck/<id>.png`, raw downloads in `deck/_raw/<task>/`,
  task ids in `deck/tasks.txt`. Made with `gen.sh` / `fetch.sh` (this folder).
  Waiting on Nick's OK of the Goblin design before his 8 cards + Leapfrog.
- 2026-12-04, deck round 2: Nick approved `deck/goblin_design.png`; it was the
  third reference for 8 Goblin cards + Leapfrog. All 9 first try, no redos.
  9 × 12 = 108. **Total 180 of the 216**; nothing spent on redos.
  Small notes for a later polish pass (not redone): Catapult's frog is tiny
  and flies away from the ox; Build Mech hides most of the Goblin in the suit;
  Leap's tortoise reads as a big turtle, not a colossal beast.
- 2026-12-04, full pools (Nick: "go for it" on all 76): every remaining Frog
  and Goblin card, scenes in `deck/jobs.tsv` (id, who, scene), run by
  `batch.sh` 9 at a time. 76 × 12 = 912, plus 2 redos (Dig In: disembodied
  feet; Long Jump: frog too small) = 24. **Round total 936**; balance 1,148.
  Shared cards (used by other hunters too) show the action or object with no
  hunter in it. Bosses now spread across all 28, a few uses each.
  Notes, not redone: some Goblin-only cards have a small Frog in the corner
  (the Canva references are frog paintings), which reads as co-op.
- 2026-12-06: `grapple` (Grappling Hook, the tool Build Grapple creates) was
  missed because it is in no deck list. One image, first try: **12 credits**.
- 2026-12-06, painted frames (Nick: "use meshy, go for it ... one for frog
  and one for goblin"): 4 image-to-image tries from the Lab cards, 2 per
  hunter, **48 credits**. v1 of each is in the game (`frame/`, cut by
  `tools/cardlab/cut_frame.gd`); the v2s are kept as alternatives.

## 2026-12-11: Canva cards remade with Meshy

Nick: "remake using meshy any cards that i originally made in canva. IE tongue
snap". Tongue Snap and Lily Pad (Crescendo kept: its 3D window is built on
it). Style refs were Meshy's pounce + flick; Lily Pad also had
`goblin_design.png`. 2 tries each, 48 credits; ids in `deck/tasks.txt`.
Picked: `deck/tongue_snap_v2.png`, `deck/lily_pad_v1.png`. Nick's originals
are kept in `canva-originals/`, which `gen.sh` now uses as its style refs.
Side by side: `canva-remake-sheet.png`.
