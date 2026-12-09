## Context

These five bugs were surfaced by an architectural review of the fake-client test harness prior to starting group-2 work (#412). Each affects test fidelity or cross-run isolation in offline level 9.

## Goals

- Return real `keyValues` from `C_XMLUtil.GetTemplateInfo`.
- Keep classic quest log index selection and `C_QuestLog` quest ID selection independent.
- Match each client's `QUEST_ACCEPTED` payload shape in `AcceptQuest` and `ConfirmAcceptQuest`.
- Prevent keyboard focus and pointer closures from leaking across fake-client instances in `fake_widgetstate.lua`.
- Reject `spec.state` below offline level 9 and keep `entry_runner.lua` cleanup intact if `replayState` throws.
- Reconcile the stale `FadeOut()` sentence in `docs/contracts.md`.

## Non-Goals

- Bank slots and Forever bank tabs stay in #412.
- Blizzard load-on-demand addons stay in #404.

## Decisions

- `C_XMLUtil.GetTemplateInfo` checks `kv.key or kv[1]`, `kv.value or kv[2]`, `kv.type or kv[3]` so both `fake_xml.lua`/`templates.json` 4-element arrays and named tables work.
- Classic `SelectQuestLogEntry` / `GetQuestLogSelection` keep `S.quests.selected` (1-based index), while `C_QuestLog.SetSelectedQuest` / `GetSelectedQuest` / `AbandonQuest` use `qs.selectedQuestID`.
- Both `AcceptQuest` and `ConfirmAcceptQuest` branch on `client == "era"` (2 args: `logIndex, questId`) vs `forever` (1 arg: `questId`), matching `tools/events/{era,forever}.json`.
- `tests/harness.lua` clears `H.state9.pointerGet` and `H.state9.pointerSet` before loading `fake_character.lua`, and `fake_widgetstate.lua`'s `M.setFrames` resets `focused = nil` so a new fake client starts with clean focus and never mutates a previous client's pointer state.
- `entry_runner.lua` checks `needs9` for `spec.state` when `level < 9` (reporting `"state needs offline level 9"`) and wraps `replayState(st)` in `pcall` inside `load()` so an invalid state reports a load failure and still runs `stopLoad()` and `restoreGlobals()`.
