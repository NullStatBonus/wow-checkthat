## 1. Importer

- [x] 1.1 `ct.py gaps` keeps `name` in S3 and U12 (`GAP_GAME_TEXT_NAMES`); test in `tools/test_ctprobe_gaps.py`.
- [x] 1.2 Re-import both clients' v19 saved variables; check that only S3 and U12 changed and that every new name is game text.

## 2. CTProbe v20

- [x] 2.1 U6: red is hostile, yellow attackable is neutralAttackable, attackable with reaction 5 or more is attackableFriendly; `G.fixStale` moves a v19 yellow "hostile" reading.
- [x] 2.2 I10: start a pick-up only on an item lock or a cursor that leaves the default; the variants are `pickup1` to `pickup3`.
- [x] 2.3 I17: read with Edit Mode open on EventRegistry `EditMode.Enter` (`G.onScenes`); keep the closed reading; wait when Edit Mode is closed.
- [x] 2.4 Version 20, TOC notes, tests (each break checked), manifest step 14, `GapList.lua`.

## 3. Session and docs

- [x] 3.1 `plans/collect-v20.yaml`, replay hooks, `tests/test_replay.lua`, `Makefile` build list.
- [x] 3.3 Opus review of the code and plan; all five findings fixed with a test each.
- [x] 3.2 `tools/ctprobe/README.md`, `docs/maintaining.md`, `docs/contracts.md` (S3, U12).
