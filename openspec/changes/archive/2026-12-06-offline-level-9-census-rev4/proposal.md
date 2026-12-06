## Why

Offline level 8 loads many addons, but a re-test of the installed addons at level 8 still gave 53 load failures and 14 event failures: documented functions answered nothing, the fake client kept no character or widget state, Blizzard's own Lua helpers were partial ports, and static game data (items, atlases, talents, item classes, widget readings) was missing (#385 to #393, #396, #399, #406, #408 to #410, #415). Census rev 3 recorded `Frame` for `ChatFrame1`, while its metatable names `ScrollingMessageFrame` (#393).

## What Changes

- **Offline level 9 (opt-in, the newest):** typed default answers for documented functions that nothing models, marked `(typed default)` in the answered-nothing report; character and `C_*` state models (`ctx.character`, `ctx.state`, `ctx.moveCursor`, the `ct.test` option `state`); widget state (setters keep, getters answer); about 1,300 more of Blizzard's templates; Blizzard's UI Lua from a local source (`CT_UI_SOURCE_ERA`, `CT_UI_SOURCE_FOREVER` in `~/.checkthat.env` or `.ct.env`); recorded and measured data consumers. Levels 1 to 8 keep their answers (`tests/test_level8_golden.lua`).
- `Runner.LEVEL` 9; `ct test` runs level 9 and a test keeps 7 or 8 with `{ level = n }`; `ct.API` 3. The plan format's `offline.level` accepts 9.
- **Census rev 4:** `objTypes`, the type a named frame's metatable names where it differs from its kind. `ct census` and the client slice carry it.
- **CTProbe v17 and v18:** `/ctp collect` in parts (at most 10 on Forever, 5 on Era) with atlas, spell flag, trait, item class and widget harvests, values and shapes; tighter privacy filters. `ct recordings` writes the new harvest kinds; `ct values` and `ct shapes` import measured values and shapes.
- **Release bar:** `tools/corpus_scan.py` and `tools/coverage.py` report the names used by 3 or more addon families that answer modeled or measured.
- Contract: doc 7, offline 9, ctx 3. Release 1.3.0.

## Capabilities

### Modified Capabilities

- `offline-entry-runner`: the level requirement and the `ct test` level requirement; five added requirements for level 9.
- `client-census`: a rev 4 requirement.
- `test-plan-format`: the offline block's `level` is 1 to 9.

## Impact

`tests/harness.lua`, new `tests/fake_*.lua` (typed, character, capi, capi_state, widgetstate, secure, uisource, recorded, measured, final), `tools/entry_runner.lua`, `tools/addon_test.lua`, `tools/ct.py`, `tools/ctprobe/`, the data in `tools/clients/` and `tools/recordings/`, `schema/test-plan.schema.json`, docs. `CheckThat/Core/Adapter.lua` and `CheckThat/Model/Census.lua` for census rev 4. Additive: a plan without `level: 9` keeps its result; a rev 3 census and slice read as before.
