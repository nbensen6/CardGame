---
tags:
  - home
---

# Titan-Slayers

**The goal:** the Cinder Jackal fight, playing well — [[PLAYABLE-MINUTE]] says
what that means. The art target was reached on 2026-10-12 and retired.

This vault is the picture half of the project. The working state is in three notes beside this one, which
`CLAUDE.md` points the agents at:

| | |
|---|---|
| **[[TASKS]]** | what is next; top unchecked line |
| **[[DECISIONS]]** | why things are as they are; outranks any older brief |
| **[[LEARNINGS]]** | the traps, before you touch what they name |
| **[[PLAYABLE-MINUTE]]** | what the fight has to do; the target that replaced the picture |
| **[[LOOK-DEBT]]** | what chasing the concept art cost the look, and why |
| **[[PLAYTEST-2026-12-06]]** | 35 things to do next, from a 15-minute automated playtest |
| **[[JACKAL-ANIMATION]]** | ten things wrong with the jackal's animation, measured, and the tools to fix them |

> [!tip] ▶ **[Play the minute](obsidian://shell-commands/?vault=design&execute=fight-uri-beast&_beast=cinder_jackal)**
> Straight into the Cinder Jackal. Score it against [[PLAYABLE-MINUTE]].

## The folders

- **reference/** — `targets/` the north star and concept art, `previews/` each
  beast's turnaround and in-game shots, `cards/` the frame mockups.
- **shots/** — screenshots of the build over time, newest last.
- **match-log/** — the side-by-side pairs from the matching rounds and the log
  of what each pass changed.
- **beasts/** — one note per beast: stats, previews, what is next for it.
- **guide/** — how-to: the Blender pipeline, the asset loop, the 3D pivot,
  audio, mobile setup.
- **files/** — machine output and history, kept and searchable, out of the way:
  `frames/` every before/after an agent shot, `renders/` the Blender renders,
  `archive/` the 2026-10 cut (queues, boards, agent status, the old backlog).

## The latest shot

![[shots/2026-10-12-wide.png|800]]

## How work happens now

Interactively, with Nick in the loop, because feel cannot be judged from a
still frame — that is the lesson in [[LEARNINGS]]. The cloud
builder and checker routines are **paused**; they come back only for work a
test can verify. Pause and resume them from the desktop app's Routines panel.
