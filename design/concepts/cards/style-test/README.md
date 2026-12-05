# Card art style test — Frog (2026-12-04)

Three styles × three Frog starter cards that had no art yet, all from Meshy
`text-to-image`, `gpt-image-2-5-flare`, 3:4. Art only: no text or frames.

- **Sheet:** open `sheet.html` (big + in-hand size). `sheet.png` / `sheet-small.png`
  are built by `make-sheet.ps1` (`powershell -NoProfile -File make-sheet.ps1`
  in this folder); not built yet — script runs were blocked in the agent session.
- Images: `<style>/<card_id>.png`, 1152×1536 (crop/scale to 620×870 when placed).
- `_unsorted/<task id>/` are the raw downloads; `rejected/` the one broken result.

## Cards

| Card | Kind | What it shows |
|---|---|---|
| `pounce` | attack — Deal 4, Climb 1 | Frog strikes the Cinder Jackal's lava-cracked head |
| `hop` | skill — Climb 1 (+Rhythm) | Frog leaps between crumbling lava-rock ledges |
| `brace` | skill — Gain 5 Block | Frog crouched, shielding itself from falling embers |

## Styles

**A · Painterly** — like `design/concepts/arena/arena-05-combined.png`: purple
dusk sky, lava, soft painted light, detailed frog in a leather harness.
**B · Bold flat colour + ink** — cel-shaded, thick black outlines, graphic shapes.
**C · Dark dramatic close-up** — near-black, lit only by lava, orange rim light,
macro-photo realism.

Prompt wording. The first round was made by an earlier agent that was stopped
before it wrote notes; Meshy's task list does not return prompts, so its exact
wording is lost. The three images made in this session used:

- Subject: *"A small green spotted frog hunter with big dark eyes, a leather
  harness, a backpack and a short stone-tipped spear on its back"* + the action.
- C suffix: *"Dark dramatic cinematic close-up, low-key lighting, near-black
  background lit only by molten lava glow, strong orange rim light, deep shadows,
  shallow depth of field, rich realistic textures. No text, no border, no frame,
  full-bleed portrait illustration."*
- B suffix: *"Bold flat-colour game card illustration, thick clean black ink
  outlines, cel-shaded flat colour fills, simple graphic shapes, warm palette of
  ember orange, dusky purple and charcoal rock. Fully painted opaque background,
  no transparency, no text, no border, no frame, full-bleed portrait illustration."*

## Meshy tasks and credits

| Image | Task id | Credits | By |
|---|---|---|---|
| painterly/pounce | 01a242de-62ad-7635-ad70-f7fca1653bf8 | 9 | earlier agent |
| painterly/hop | 01a242de-6638-7220-971d-707ed92f636d | 9 | earlier agent |
| painterly/brace | 01a242de-69f5-76ab-8c6a-c6b3dff7ab9d | 9 | earlier agent |
| rejected/flat_pounce_v1 (grey half-transparent background) | 01a242de-6d5b-7595-9c75-62b1883a1af2 | 9 | earlier agent |
| flat/hop | 01a242de-714a-7464-8b84-2db64855d8f4 | 9 | earlier agent |
| flat/brace | 01a242de-74d2-715d-9eba-29d2536245da | 9 | earlier agent |
| dark/pounce | 01a242de-7819-748a-960f-c394a1f2c284 | 9 | earlier agent |
| dark/hop | 01a242e0-bfee-7406-8d6e-37163fcd40fc | 9 | this session |
| dark/brace | 01a242e0-c3e4-74f2-851a-47b9d3524477 | 9 | this session |
| flat/pounce (redo) | 01a242e0-c7b7-70ff-b95e-45a2a6c34647 | 9 | this session |

**Total: 90 of the 150-credit budget.** Balance 2,357 at the start of this
session, 2,330 after (the main session spends from the same pool, so the
balance alone doesn't isolate this test).

## Read at card size

- **A · Painterly** — closest to the arena and the 3D scene, so cards would
  feel like the same world. The green frog pops against purple and orange even
  small; Pounce, with the Jackal in it, is the strongest of the nine. Weakness:
  busy backgrounds, and the frog's outfit drifts card to card (hood, cloak,
  harness) — needs a fixed frog reference (image-to-image) for a full set.
- **B · Flat + ink** — reads best when tiny: clear silhouettes, big eyes,
  simple shapes. Closest to the six existing cards (`tongue_snap` etc., a
  flat storybook look). But it drifts: Hop came out on a bright blue sky that
  belongs to no biome, Brace is anime-ish, Pounce is half painted. Would need
  a tighter prompt or a reference image per card.
- **C · Dark close-up** — most dramatic at full size, worst small: everything
  is black and orange, so the three cards blur into one another and the card
  type is hard to tell at a glance. The realistic frog skin (muddy, wet) is
  less likeable than A or B.

**Recommendation: A**, made with image-to-image off one approved frog so he
stays the same character on every card, and with slightly simpler backgrounds
so the action reads in hand. Note that choosing A (or C) means the six existing
art cards no longer match and should be redone in the same pass.

## Nick's choice

**B · flat colour** (Nick, 2026-12-04), with two notes from him:

- **Not every card is the Jackal fight.** The Cinder Jackal is one of many
  bosses (`game/data/bosses.json`: Stone Warden, Gale Serpent, Drowned Colossus,
  Mire Snapper, Frost Sentinel, Grove Bear...). Card art shows the hunter and
  the action in a range of settings — forest, pond, cliffs, swamp, snow — and
  only occasionally a specific beast. All nine test images sit in lava; that
  was the test's framing, not the style.
- **Nick's own Canva cards are the reference.** `game/assets/cardart/`
  `tongue_snap.png`, `lily_pad.png`, `crescendo*.png` (620×870). What defines
  them: flat vector shapes with **no outlines**, soft limited palette, depth from
  pale misty background to dark foreground, a forest/pond world, and a small,
  simple, cute frog (bright green, yellow belly, big round eyes). The test's B
  has thick ink outlines and a busier, cel-shaded frog, so it must be pulled
  toward the Canva look. (`leap.png`, `scramble.png`, `flick.png` are 192×140
  thumbnails, not Canva paintings.)
- Nick adds and replaces card art through the **Card Lab**
  (`tools/cardlab/`, `Card Lab.bat` → `node serve.js`); its upload writes to
  `game/assets/cardart/<id>.png`, runs the Godot import and commits it.

## Round 2 — B matched to the Canva cards (2026-12-04)

`canva/<card_id>.png`, image-to-image, `gpt-image-2-5-flare`, 3:4, with
references `game/assets/cardart/lily_pad.png` + `tongue_snap.png`. Shown at
the top of `sheet.html`, beside Nick's two cards.

Style prompt (prefix, then the scene):

> Make a new illustration in exactly the style of the reference images: flat
> vector shapes with no outlines, no texture noise, soft muted natural palette,
> pale misty background fading to darker foreground shapes, layered depth. The
> same frog as the references: simple cute bright-green frog with a pale yellow
> belly and big round black eyes, no clothes or gear. The frog is clearly
> readable, about a quarter of the frame. Portrait composition, full-bleed, no
> text, no border, no frame. New scene: …

| Card | Scene | Task id | Credits |
|---|---|---|---|
| pounce | misty pine forest, frog kicks the mossy brow of a huge stone beast | 01a242e8-cd8c-7531-87c3-38223602e0e8 | 12 |
| hop | waterfall cliff, frog hops between mossy stepping stones | 01a242e8-d76c-7187-a68d-ae0df3222c63 | 12 |
| brace | rainy swamp at dusk, frog braced on a log under a lily-leaf shield | 01a242e8-ddae-7329-808e-37d0e54f6750 | 12 |

**Running total: 126 of 150 credits.** Balance 2,264 after (the main
session also spent from the pool meanwhile).

Read: all three match the Canva look closely — same frog, no outlines, misty
depth — and still read at hand size because the frog is bigger in frame than
in Nick's own cards. Pounce reads best (clear impact). Hop's direction is a
little ambiguous (up or down). Brace is charming but reads more "sheltering"
than "bracing for a hit"; a firmer, wind-leaning pose would sell Block better.
The frog wears no harness or spear, matching Canva; the 3D hunter does wear
gear, so that's Nick's call for the set.

**Nick, after round 2: approved** ("the cards look really nice"). Two rules for
the full set: use a mix of the game's bosses, not the Stone Warden everywhere;
and the cards will later be made to look 3D or animated, so the art has to
allow for that. Plan: `../DECK-PLAN.md`.
