# Card border redesign — plan (draft, waiting on Nick)

Nick, 2026-12-04: use Meshy credits to help redesign the card border, now that
the art is moving to his Canva style (flat vector, soft, misty, no outlines).

## What's there now
- `game/assets/ui/card_frame_t_base.png` + `_flat` + `_glow` (690×984 source,
  nine-patch margins 130/130/80/80, `card_view.gd` ~line 649). Matched to Nick's
  drawing in TARGET.png: dark slate name band, green cost disc top-left, art in
  the top half, dark olive rules box, thin cream + green beaded rails.
- The 2026-10-05 decision still holds: the frame is a **neutral base + a glow
  layer tinted by seat** (`CardView.SEAT_TINT`), so each hunter's cards glow in
  their colour. Any new border must split the same way.
- Earlier Meshy frame tries: `design/reference/cards/meshy/` (A1 obsidian,
  A2 forged, B1 printed, B2 foil).

## Why change it
The current border is dark, hard-edged and pixel-crisp; the new art is soft,
pale and painterly-flat. Side by side the frame will feel like another game.

## Proposal
Keep the layout (cost top-left, name band, art on top, rules box below), so no
card code or text layout moves. Change only the look, in three directions:

1. **Storybook flat:** thin cream border, rounded corners, soft coloured name
   ribbon and rules panel in the Canva palette. The art leads; the cheapest
   to slice into a nine-patch.
2. **Mossy wood:** a flat-shaded wooden frame with leaf and vine corners and a
   pale parchment rules box. Most "world".
3. **Soft stone tablet:** the grey-green cliff stone from the art, rounded
   and mossy, with a carved cost socket. Closest to today's frame, softened.

Each is made as an empty frame in Meshy, using one new card (e.g. Flick) as
the style reference so the palette matches, then mocked up at hand size with
real art, name, cost and rules text in an HTML sheet. No game changes.

## Cost
3 directions × 2 tries × image-to-image (12) = **72 credits**, at most 96 with
redos. After Nick picks: the chosen frame is split into base + glow layers
and a nine-patch. That step was done in Python before (`tools/cardframe_*.py`),
and this machine has no Python since the C: wipe, so it needs another route
(Godot or Node) and is the main session's work in `game/`.

## Nick, 2026-12-04: likes the Card Lab card look
After the Card Lab redo Nick said he likes "the new card borders" (the Lab's
previews: rounded frame, dark name band with a cost disc, art on top, soft
rules panel below), with **accent colours by hunter**. The Lab now tints the
frame edge, name-band underline, cost disc and rules-panel line by
`CardView.SEAT_TINT`.

**Decided (Nick, "Yes, use this look"):** it is the in-game border, instead of
the three Meshy directions above (no credits spent on borders). Built as frame
style `"L"` in `game/ui/card_view.gd` `FRAME_MOCKS`, shipped by
`const SHIP_LAB := true` (false = the old A1 frame; `cardframe=A|B|C|L` on a
screenshot still overrides). `frame_mock_spec` resolves the accent (frame
plate, keyline, cost ring, rule over the text) from `seat_tint(character)`.
Unit tests pass (the A1 test now checks the Lab frame while SHIP_LAB is on).
Shots: `shots/lab-frame-frog-hover.png` (green) and `shots/lab-frame-slot1.png`
(Goblin, orange).

## Later: 3D / animated cards
Keep the frame as flat layers (base, glow, rules panel, ribbon). Layers can
get parallax, a shine sweep or a 3D tilt later without a redraw.
