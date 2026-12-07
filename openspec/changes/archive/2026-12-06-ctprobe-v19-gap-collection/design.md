## Context

Issue #424 holds the gap inventory (115 gaps on 2026-12-06; 126 after the marker sweep found 11 more). CTProbe v18 already saves harvests, values, shapes and measurements; its `/ctp collect` runs in parts with a `/reload` between parts, because the game writes saved variables only at a reload or logout.

## Goals / Non-Goals

**Goals:** one session per client collects every A, B and C gap; the tests prove the probe covers the manifest; nothing private is saved.

**Non-Goals:** per-class logins for Era talents (decided 2026-12-06: the idle stage reads `GetSpecializationInfoForClassID` for all classes, and the talents inside other classes' tabs stay unmodeled); the X gaps; regenerating `frame-fields.json` from wow-ui-source (#415, #417, #420).

## Decisions

- **One key per gap.** A reader writes `CTProbeDB.gaps[build][character][id]`; the character key is `CLASS-Race-level` (tokens, never a name). A C gap counts as collected only from a level 1 character. One generic importer reads every key, so "a key no importer reads" is "a key that is not a gap of the manifest", and both the Lua dry run and `ct.py gaps` reject it.
- **Markers in the text.** A line that says chosen, guessed, unmeasured, "not measured" or "pending measurement" names its gap as `(gap U1)`. "Pending" alone does not count, so a pending timer is not a gap.
- **Privacy by construction.** Values go through the v16 value filter (`G.keep`); game text is kept only through `G.text`, which refuses a string that holds a unit name, the realm, the guild or the BattleTag; GUIDs and cast ids are masked (`G.mask`). The dry run plants invented names and fails when a saved string holds one, and stubs the functions that act or read money or a loadout and fails when a reader calls one. `ct.py gaps` drops private field names and masks ids again.
- **Crash search without a search session.** An addon cannot keep anything across a crash: the saved state after a crash is the state of the last clean reload, the same as before the part started. So the tester signals the crash with `/ctp collect crashed`, and the probe splits the part that was running. A part of one name is skipped and named in the report. With parts of 60 values, a bad function costs at most six restarts.
- **Crash search starts from the stage.** `/ctp collect crashed` assumes the crash happened in the part that starts at the saved stage. A list stage whose first part crashed has no saved list, so the probe builds the list then and splits its first part. A stage that is not a list is skipped whole and named in the report.
- **Risky readers apart.** H4 (loads Blizzard add-ons) and S4 (Forever trait trees) run in a part of their own, and `/ctp gaps fresh` leaves S4 out (`/ctp gaps read S4` reads it in its own step). The readers that call Blizzard menus, popups, settings or panels from addon code (W15, W16, W21, W24, I17) share the last gap part, so the /reload that ends it clears any taint. V1, V2 and M14 describe the run, so they read in a last stage after the values.
- **A gap counts only when it measured something.** A reader returns `G.WAIT` when what it reads is not there yet (a missing companion, no budget run, a reload that did not happen), so the gap stays open. The dry-run check fails a reading of only `missing`, `loaded = false` or an error.
- **A harvest is skipped only when it ended.** `CTProbeDB.harvestDone` marks a finished harvest; a v18 run counts as finished past the harvest's stage; with no run before, saved rows count.
- **Census rev 5 is not needed.** W13 (frame parents and own keys) is read by the probe, so no addon release is needed for the collection.

## Risks / Trade-offs

- A reader the fake client cannot exercise fully may still raise in game. Every call is in `pcall`, and a reader that raises writes `{ err = text }`, which the report lists.
- Forever may crash on more names than the bisect can find in one session. The report names what was skipped, and the session can go on later.

## Follow-up

The gaps that stay chosen after the sessions and have no issue of their own are in #425 (Non-Goals of this change).

## Classic Era session 1 (2026-12-06)

75 of 86 gaps were collected. Three faults came out of it:

- **M5 lost its readings.** On Classic Era, `string.format("%d", 2 ^ 31)` raises "integer overflow", and that call was not guarded, so the reader saved only the error. The call now runs inside `try`. The fresh character plan reads M5 again on Era.
- **H10 read nothing.** `!CTEarly` was turned off in the AddOns list during the collection, so `CTEarlyDB` was nil and the reader returned `G.WAIT`. The session plan now checks that each companion is on before the collection starts (`s1.addons`). H10 and M10 read saved state, so they join H3 and H5 in `G.AFTER_RELOAD` and read again after each login until they are collected.
- **The budget run (M10) stopped after the 11 s stage.** The next stage logged `n=%d` with n = 3276800000, and Classic Era's `string.format` raised "integer overflow", so the run died outside its `pcall`. The budget lines now write n with `%.0f`. The M10 reader also looked for "budget: start" and matched the last "budget: starting" line, so it never found the cap and returned `G.WAIT`. It now looks for "budget: start,". Era ran an 11.2 s script without stopping it.
- **Two readers send errors to the error handler on purpose or by Blizzard code:** M7 calls `securecall` with a function that raises, and `securecall` reports it to the handler. On Era, W21's `GetQualifiedName` of a child category indexes the nil `SETTINGS_SUBCATEGORY_FMT` in Blizzard_Category.lua and reports the error to the handler. Both are readings, not faults.

## WoW Forever session 1 (2026-12-06)

- **A stale copy read U4 and I14 the old way.** The last two fixes did not reach the game before the fresh and checks plans, so U4 failed again and I14 was not read. `CTProbeDB.fix` (now 2) names the fix level, and `plans/collect-retry.yaml` checks it in its first step, then reads U4 and I14 again.

- **U4 raised on Forever:** `UnitHealth` and the other unit calls returned a secret number, and the value encoder compared it ("attempt to compare local 'v' (a secret number value, while execution tainted by 'CTProbe')"). The encoder now asks `issecretvalue` first and keeps `{ secret = true }`. The fresh character plan reads U4 again.

- **Forever has no scrapping machine in the world.** I14 is now an idle reader of the bag items (both calls take only an ItemLocation). It is in `G.AFTER_RELOAD`, so a login during the session reads it; the plan step and gap step 13 are gone, and the budget step is now step 13.

- **The second shapes part crashed the client twice** (ACCESS_VIOLATION reading memory, in `pcall` at the same job of the frame each time). The crash dump lists the locals of the Lua frame but showed only `job=<table>`, so it did not name the call. The shapes and values loops now keep the function name in a local (`crashName`), so the next dump names it. The third crash named the call: `GetCombatRatingBonus(0)`. Forever crashes on a lone index 0, so on Forever (TOC 16000 and later) shapes and values make no lone 0 call, except for bag functions, where 0 is the backpack. Era keeps the 0 call; its run finished without a crash. If another call crashes, the dump names it and `/ctp collect crashed` splits the part.
