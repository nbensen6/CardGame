# HUD: Ember Glass, match the mockup 1:1

Nick, 2026-12-06: "build a plan to get the hud to look exactly like the
mockup ... work until you get it right." He picked mockup **A · Ember Glass**
with energy design **1 · Glass card + pips** in
`design/concepts/hud/hud-mockups.html`.

Pass 1 is in the game (commit `40c352e7`). This file is the plan to close the
rest of the gap and the score history while doing it.

## Ground rules

- **The reference is the mockup, at 1280x720.** The page has a bare mode
  (`hud-mockups.html?bare=A&e=1`) that draws just the stage, unscaled.
- **Same fight state in both.** First turn against the Cinder Jackal: energy
  3/3, piles 5/0/0, jackal 70/70 attacking for 7, Frog 42/42.
- **Real data, not placeholders.** Anywhere the mockup made up a value, the
  mockup changes to the real one, so the two can match:
  - "Burning aura" becomes the jackal's real passive: it enrages below 40% of
    its health (28 HP).
  - The Goblin's "38/40" becomes its real health.
  - The emoji (🐸 👺 📜 ☰ 🂠 ♻ 🔥 ⚔ ⛰) become the hunters' real portraits
    and SVG icons drawn for this project. Both the mockup and the game use the
    same files.
- **One font in both:** Barlow and Barlow Semi Condensed (SIL Open Font
  License, `game/assets/fonts/barlow/`). They replace Bahnschrift and Segoe
  UI, which can't ship in a game.
- **The old HUD stays one switch away** (`HUD_LOOK = "target"` in
  `combat_3d.gd`).
- **Mobile rules still hold** (CLAUDE.md §5): every number and button can be
  read or tapped without hover, and the layout scales by edges.

## The loop

1. Capture the mockup: Edge headless renders the bare page to PNG.
2. Capture the game: `tools\shot.cmd ... state=3d beast=cinder_jackal`.
3. Compare: `game/tools/hud_compare.gd` writes the two side by side, plus a
   strip of zoomed crops, one per region below.
4. Score each region 0–10, write the scores here, and fix the two worst.
   Repeat.
5. Done when every region scores 9 or more, and every difference left is one
   the engine can't draw, written down here with the reason.

## Regions and the known gaps

| # | Region | Gap after pass 1 |
|---|--------|------------------|
| 1 | Boss banner | Name above the bar, HP number right; even quarter notches; status chips row |
| 2 | Attack chip | Square glass tile: "⚔ 7" big over "NEXT", right of the banner |
| 3 | Party strip | Missing: top left, portrait tiles, name and HP, green bars, ally dimmed |
| 4 | Log / Menu | 44x44 glass icon tiles (scroll, three bars), not words |
| 5 | Climb gauge | Glass, a thin track with a green-to-ember fill, portrait dots, "SIGIL" and "5 UP" |
| 6 | Hunter HP tag | Small glass pill "❤ 42" under the frog, not the red bar |
| 7 | Energy card | Barlow; size and spacing; pip glow |
| 8 | Piles | Icon before each name; Barlow; sizes |
| 9 | Switch | "Switch to Goblin" with the Goblin's face, glass |
| 10 | End Turn | Ember gradient, light top edge, glow, slow pulse |
| 11 | Glass itself | The mockup blurs what is behind each panel (needs a blur shader) |
| 12 | Type | Barlow throughout, the mockup's sizes and weights |

## Score history

(Filled in as passes land.)
