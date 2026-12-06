## 1. Level 9 fake client

- [x] 1.1 `Runner.LEVEL = 9`; schema `offline.level` 1 to 9; `tests/test_level8_golden.lua` pins level 8.
- [x] 1.2 Typed defaults from `tools/clients/function-returns.json` and `undocumented-returns.json`, marked `(typed default)` in the report (`tests/fake_typed.lua`).
- [x] 1.3 Character and `C_*` state models (`ctx.character`, `ctx.state`, the `state` option), one binding state, one cursor (`ctx.moveCursor`).
- [x] 1.4 Widget state, scaled anchors, mouse focus, census child frames, virtual fonts, more templates.
- [x] 1.5 Blizzard UI Lua from `CT_UI_SOURCE_ERA` and `CT_UI_SOURCE_FOREVER` (`tests/fake_uisource.lua`).
- [x] 1.6 Recorded and measured data consumers (`tests/fake_recorded.lua`, `tests/fake_measured.lua`); `tests/test_level9.lua`.
- [x] 1.7 `ct test` level 9 default, `ct.API` 3; `tools/test_ct.py`.

## 2. Census rev 4

- [x] 2.1 `Adapter.CensusFrame` reads the metatable's `GetObjectType`; `Census` stores `objTypes`, rev 4; `tests/test_census.lua`.
- [x] 2.2 `ct census` and `tools/client_slice.py` carry `objType` on the frame entry; old records read as before.

## 3. CTProbe and tools

- [x] 3.1 CTProbe v17 and v18: harvests, `/ctp collect` in parts, privacy filters; `tests/test_ctprobe.lua`.
- [x] 3.2 `ct recordings` writes the new harvest kinds; `ct values` and `ct shapes`; the Era and Forever recordings.
- [x] 3.3 `tools/corpus_scan.py`, `tools/coverage.py` and the release bar (Era and Forever 100%).

## 4. Release

- [x] 4.1 Docs: contracts, offline-and-recordings, addon-tests, troubleshooting, test-plan, agent-integration (doc 7, offline 9, ctx 3).
- [x] 4.2 Version 1.3.0 in both TOCs and `docs/agent-integration.md`; `CHANGELOG.md`.
