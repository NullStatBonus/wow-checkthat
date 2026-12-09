## Why

A review of the fake-client test harness found five correctness and isolation bugs plus one stale doc sentence:

1. `C_XMLUtil.GetTemplateInfo` (`tests/fake_final.lua`) reads `kv.key`/`kv.value`/`kv.type` on 4-element array `keyValues` entries, returning empty `{}` tables.
2. `SelectQuestLogEntry` (`tests/fake_character.lua`) and `C_QuestLog.SetSelectedQuest` (`tests/fake_capi_state.lua`) both write to `S.quests.selected` with incompatible types (1-based log index vs questID).
3. `AcceptQuest` (`tests/fake_character.lua`) always fires 2-arg `QUEST_ACCEPTED` while `ConfirmAcceptQuest` (`tests/fake_final.lua`) always fires 1-arg `QUEST_ACCEPTED`, ignoring the client (`era` = 2 args, `forever` = 1 arg).
4. `M.setFrames` (`tests/fake_widgetstate.lua`) never resets `focused` or clears stale `pointerGet`/`pointerSet` closures across reloads/clients.
5. `tools/entry_runner.lua` leaves `spec.state` silently ignored below level 9 (no `needs9` check) and lets an error in `replayState(st)` escape `load()`, skipping `stopLoad()` and `restoreGlobals()`.
6. `docs/contracts.md` still says `FadeOut()` hides the tooltip at once, contradicting the measured gap T1 no-op behavior.

## What Changes

- Fix `C_XMLUtil.GetTemplateInfo` to read array `keyValues` entries (`kv[1]`, `kv[2]`, `kv[3]`) with named-field fallback.
- Separate `C_QuestLog`'s selected quest ID (`qs.selectedQuestID`) from classic `S.quests.selected` (log index).
- Fire `QUEST_ACCEPTED` with `(index, questId)` on `era` and `(questId)` on `forever` in both `AcceptQuest` and `ConfirmAcceptQuest`.
- Reset `focused`, `pointerGet`, and `pointerSet` in `fake_widgetstate.lua`'s `M.setFrames`.
- Add `needs9` validation for `spec.state` and guard `replayState(st)` in `pcall` inside `entry_runner.lua`'s `load()`.
- Update `docs/contracts.md` to match the measured `FadeOut()` no-op behavior.
- Add unit tests covering each fix.

## Capabilities

### Modified Capabilities

None (bug fixes to existing fake-client behaviors and docs).

## Impact

- Test harness (`tests/fake_*.lua`), `tools/entry_runner.lua`, tests, and `docs/contracts.md` only; no files under `CheckThat/` change (no addon version bump).
