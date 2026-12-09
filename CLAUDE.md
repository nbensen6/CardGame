# CLAUDE.md — Project Brief & Working Context

> This file is written for an AI coding assistant (Claude Code) and for the developer.
> Place it in the repository root. Claude Code reads `CLAUDE.md` automatically on open.
> Keep it updated as decisions are made — it is the single source of truth for *what* we're
> building and *why*, and the guardrails for *how*.

---

## 0. Read these first, and they outrank this file

- **[design/TASKS.md](design/TASKS.md)** — what to work on. Top unchecked item is next.
- **[design/DECISIONS.md](design/DECISIONS.md)** — why things are the way they are. A
  decision there beats anything older here or in any brief.
- **[design/LEARNINGS.md](design/LEARNINGS.md)** — the traps. Read the entry before changing
  the thing it names.

They live in `design/` so they open in the Obsidian vault; the repo root is
gitignored for new files anyway.

The old §0 made `TARGET.png` override this whole file, because the goal was to
match a picture 1:1. That goal was reached on 2026-10-12 and retired; the art
reference now lives at `design/reference/targets/TARGET.png` and informs the
look without outranking anything. The goal is the fight playing well.

## 1. One-line pitch

A cooperative, roguelike **deckbuilder** where **two players team up against a boss**. Each
player has their own private hand; the boss and the battlefield are shared. Ships **premium on
PC (Steam)**, and only PC: no phone version, no casting mode (Nick, 2026-12-09; see
design/DECISIONS.md).

## 2. The core architectural idea (read this first — it drives everything)

Design the game around a clean split between two kinds of view:

- **Private view (a player's hand):** the cards, energy, and choices only that one player sees.
- **Shared view (the board):** the boss, the battlefield, both players' health/status, the log.

Each player's hand is private to their own PC; the board is the same shared state on both.
The split is what lets two players play online without seeing each other's hands, and keeps
game rules testable apart from what draws them. **Do not couple game logic to the display.**

## 3. Platform & release strategy

- **Phase 1 target: PC (Steam), premium (buy-once).** This is where the paying deckbuilder
  audience already is (Balatro, Slay the Spire).
- **No mobile version** (Nick, 2026-12-09: "lets remove the phone idea"). Graphics are built
  for a PC graphics card; nothing is held back for phones.
- **No casting / second-screen mode** (Nick, 2026-12-09: "Drop it all").

## 4. Open decisions (confirm with the human before locking in)

These are assumptions this document currently makes. Flag them; don't silently change them.

1. **Engine: Godot 4.x (GDScript)** is the assumed default — free/open-source (no engine
   revenue fee, which matters for a small budget), text-based scenes/scripts that are easy for
   an AI agent and version control, strong built-in high-level multiplayer, exports to
   Win/Mac/Linux + iOS/Android, 2D-first (ideal for a card game). **Alternative:** Unity (C#)
   if a larger asset store and hiring pool matter more. *Pick one before writing gameplay code.*
2. **Monetization: premium (buy-once) on PC.**
3. **Theme/setting/art style: decided** (Nick, 2026-10-07/08). The look is
   `design/reference/targets/TARGET.png`, the whole picture (scene, HUD and cards), and
   the goal is to match it 1:1, by any means, including Meshy. This is final art,
   not placeholder; invest in it.
4. **Netcode hosting model:** start with a Godot **authoritative host/server** (one player hosts,
   or a headless server build). Confirm whether launch is online co-op, LAN, or both.

## 5. Design constraints

The phone-era rules (single-pointer input, no hover-only information, a phone performance
budget, cross-device saves, a phone/cast client) are gone (Nick, 2026-12-09). Mouse, hover,
right-click and keyboard are all fair game; graphics target a PC graphics card. What stays:

- **Scalable UI.** Anchor and scale it for PC monitors of different sizes and aspect ratios
  (16:9, 16:10, ultrawide); never hard-code pixel positions for one resolution.
- **`/core` isolation** (§8).

## 6. Game design (the actual game)

Core loop (co-op roguelike deckbuilder vs boss):

- Each player controls a character with a **starting deck**; players progress through a run of
  encounters, earning/buying **cards**, relics/upgrades, and building **complementary decks**.
- **Combat is turn-based** against a boss/enemies on a **shared battlefield**. The design goal
  that separates good co-op deckbuilders from bad ones: players should **combo with each other**,
  not just play two solo games side by side. Build in shared resources, hand-offs, buffs that
  target the ally, or shared threat — mechanics that reward coordination.
- **Roguelike structure:** runs are the unit of play; permadeath/restart with meta-progression
  between runs. Reference points: Slay the Spire (combat/deck feel), Across the Obelisk and
  HELLCARD (co-op-vs-boss structure).

Design non-goals for the MVP: no PvP, no real-time combat, no procedural art, no live-ops
economy.

## 7. Build order (do these in sequence — validate fun before scaling tech)

1. **Single-player core loop first.** One character, a starter deck, one boss, turn-based combat,
   win/lose. **Prove it's fun with one player before adding networking.** If it isn't fun solo,
   co-op won't save it.
2. **The client/server split (the private-hand / shared-board architecture).** Refactor the
   single-player game so state is authoritative on a host and views are clients. Still testable
   on one machine (e.g. two windows).
3. **Two-player online co-op on PC.** Two clients, each with a private hand, sharing one board.
   Focus on co-op *combo* mechanics here.
4. **Content & balance pass.** More cards, more bosses, meta-progression. This is where the game
   lives or dies; budget the most iteration time here.
5. **Steam page + demo early** (can start in parallel with 3–4) to collect wishlists.
6. ~~Mobile port~~ and 7. ~~Casting mode~~ — dropped (Nick, 2026-12-09).

## 8. Suggested repo structure (adjust to engine)

```
/                   # CLAUDE.md, README, license, .gitignore
/game               # engine project (Godot project.godot lives here)
  /core             # game rules & state — NO rendering, NO input, NO networking deps
  /net              # transport-agnostic networking layer (interfaces + impl)
  /views            # private (hand) view and shared (board) view — presentation only
  /input            # input handling
  /data             # cards, bosses, relics as data files (JSON/resources), not hard-coded
  /ui               # anchor-based, scalable UI components
/design             # game design docs, card lists, balance spreadsheets
/tools              # build scripts, content pipeline
```

Key rule: **`/core` must not depend on `/views`, `/input`, or `/net`.** Game rules take inputs
and produce state; views render state; the network moves state.

## 9. Costs & fees (for planning)

- **Steam (Steamworks):** ~$100 one-time per app (Steam Direct fee, recoupable).
- **Store commission:** Steam takes 30% up to $10M.
- **Engine:** Godot is free with no revenue share. (Unity has a free tier with revenue caps.)
- So the literal cost to *release* is roughly **$100** before commissions.

## 10. Market context (why this is worth building)

The deckbuilder genre is currently one of the strongest in games: Balatro sold 5M+ copies and
won Best Mobile at The Game Awards; Slay the Spire 2 made ~$92M in its first two weeks; Pokémon
TCG Pocket passed 150M downloads. Co-op is a proven way to *expand* that audience. The gap: the
best co-op-vs-boss deckbuilders (Across the Obelisk, HELLCARD, Aeon's End) are almost all
PC/Steam, where the paying audience already is. That is where this game goes.

## 11. Working agreement for the AI assistant

- Prefer the simplest thing that proves the current phase's goal. Don't build Phase 3 tech in
  Phase 1.
- Never violate the constraints in §5 (scalable UI, `/core` isolation) without flagging it to
  the human first.
- When adding cards/bosses/relics, add them as **data** in `/data`, not hard-coded logic.
- Keep game rules deterministic and testable; write unit tests for `/core` combat resolution.
- If a decision from §4 is still open and blocks progress, ask rather than guess.

## 12. 3D assets

Every 3D asset goes through the scored refinement loop in
**`design/guide/asset-loop.md`** — build, capture, look, score, fix the two worst
things, repeat (for anything in TARGET.png, no pass cap: repeat until it
matches TARGET 1:1, Nick 2026-10-08). Do not generate an asset in one pass and call
it done.

The step that matters is *look*: render it and open the images. Eleven assets in
this repo passed every automated check and were still wrong, because a check can
prove a model meets its contract and cannot tell you it reads as a lamp.

- `tools\blender\look.cmd <asset> <pass>` — capture six views to `design/files/renders/`
- `design/progress/<asset>.md` — the score history for one asset
- `design/art/ART-REVIEW.md` — superseded; nothing in it waits on Nick
- `tools\blender\palette.py` — the shared colour atlas. Derives from
  `colormap_base.png`, so it is safe to re-run and the numbers in it always mean
  what they say. **Every model embeds the atlas**, so changing it means
  `build.cmd all` — cast, grounds, tiles, portraits and icons — or the game keeps
  drawing the old colours.
- Light lives in `combat_3d.BIOME`, not in the models. It is the cheapest
  identity this project can buy: a biome's key colour, ambient, fog and sky cost
  no rebuild and change every screenshot. Reach for it before reaching for
  geometry.

## 13. Several agents share this folder

More than one Claude session often works in this checkout at once, on the same
branch, with one git index. Sessions have committed each other's half-finished
work (Nick, 2026-12-06: "the subagents are picking up code and committing from
each other"). So, every session, every commit:

- **Stage by path, only files you changed.** Never `git add -A`, `git add .`,
  `git commit -a`, or `git add` on a directory.
- **Check before committing:** `git diff --cached --stat` must list only your
  files. If something else is staged, it is another session's: leave it staged
  and commit with `git commit -- <your paths>`, which ignores the rest of the index.
- **Never leave files staged** without committing them in the same step.
- **A shared file holding someone else's edits** (`git diff <file>` shows hunks
  you didn't write; common in `combat_3d.gd` and `run_tests.gd`): commit only
  your part. Build the file from `git show HEAD:<file>` plus your edits, write
  it with `git hash-object -w`, stage it with `git update-index --cacheinfo`,
  and leave the other hunks on disk for their owner.
- **Stay in your lane.** A session started with a list of files it owns edits
  only those. If you need a change elsewhere, ask the session that owns it, or Nick.
