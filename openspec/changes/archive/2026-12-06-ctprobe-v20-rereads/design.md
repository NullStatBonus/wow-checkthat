## Context

After the v19 sessions, #425 and #416 list gaps that stayed chosen. A local check of the saved variables (counts only) showed the following:
- S3: the Era talent and spec names are saved. `GAP_PRIVATE_KEYS` in `ct.py` dropped every `name` key.
- U12: the Era skill line names are saved, and the importer dropped them the same way.
- U1: the race is in the character key (`HUNTER-Dwarf-10`), so it was never missing.
- T1: the reading is already in `measured-gaps.json`.
- U6: the v19 "hostile" reading had reaction 4, so it was a yellow creature.
- I10: v19 recorded only default-cursor `CURSOR_CHANGED` bursts.
- I17: `AddEditModeEvents` returned 0 with Edit Mode closed.

## Goals / Non-Goals

**Goals:** import what is already collected; fix the three readers; keep the session short (about 5 minutes per client).

**Non-Goals:**
- Making the fake client use the new names. That is fake-client work under #416 and #425.
- Talent trees for the other seven Era classes. As decided in v19, that needs one login per class.
- I18 EXHAUSTION and FEIGNDEATH timers, which need deep water or Feign Death.
- U5, H8 and P5: they come from imports, not from the probe, and stay in #425.
- AuraUtil on Era (#402): that is a source reading, not a game reading.

## Decisions

- **An allow list by gap, not by path.** `GAP_GAME_TEXT_NAMES = {"S3", "U12"}` keeps a `name` with a scalar value in those gaps only. The probe already passed these strings through `G.text`, which refuses unit, realm, guild and BattleTag names. A bank tab name (I7) is typed by the player and stays dropped.
- **Fix stale readings at login.** A scene reader skips a case it has already read. Without the fix, the v19 yellow "hostile" would block the red one. `G.fixStale` runs in `G.rebuildStatus` before the status flags are rebuilt.
- **I17 reads on Edit Mode open.** The player cannot type a command while Edit Mode is open, so a callback on EventRegistry `EditMode.Enter` runs the reader. `G.onScenes` registers it when the scenes turn on, like a scene's setup. With Edit Mode closed and the closed reading saved, the reader waits (`G.WAIT`), and the async runner no longer writes `G.WAIT`.

## Risks / Trade-offs

- Forever may not add timeline events in Edit Mode if the Encounter Timeline system is turned off. The reading then saves a count of 0 together with the visibility CVars, which explains the result.
- The I17 value changes shape from the v19 reading to `{ closed, open }`. Only `measured-gaps.json` reads it, and the merge replaces the reading of each character.
