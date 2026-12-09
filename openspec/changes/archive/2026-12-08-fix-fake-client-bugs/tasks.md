## 1. Fake-client fixes

- [x] 1.1 Fix `C_XMLUtil.GetTemplateInfo` `keyValues` extraction in `tests/fake_final.lua`.
- [x] 1.2 Separate `C_QuestLog` selected quest ID (`selectedQuestID`) from classic `S.quests.selected` in `tests/fake_capi_state.lua`.
- [x] 1.3 Match `QUEST_ACCEPTED` payload by client (`era` 2 args, `forever` 1 arg) in `tests/fake_character.lua` and `tests/fake_final.lua`.
- [x] 1.4 Reset `focused`, `pointerGet`, and `pointerSet` in `tests/fake_widgetstate.lua`'s `M.setFrames`.
- [x] 1.5 Add `needs9` check for `spec.state` and guard `replayState(st)` in `pcall` in `tools/entry_runner.lua`.
- [x] 1.6 Fix the stale `FadeOut()` sentence in `docs/contracts.md`.

## 2. Tests & verification

- [x] 2.1 Add automated tests covering all five fixes and verify each with break-and-restore.
- [x] 2.2 Run `openspec validate --strict`, focused tests, reviewer check, and `make test-fast`.
