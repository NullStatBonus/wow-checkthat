## Decisions

- **Retry at the next look, not on a timer.** `App.Begin` (each card refresh, also the one after `PLAYER_REGEN_ENABLED`), `App.AutoSettle` and `App.Verdict` call a waiting entry once `Entries.InCombat()` is false. Nothing runs in combat, and nothing runs twice: the mark clears when the call is not refused.
- **Type by target.** `Evidence.AsTarget` turns a filled value into a number or a boolean only when the value read is one; `contains`, `matches` and text keep text. This is the same rule for a fact, a probe and a list.
- **The pattern limit is checked at validation.** A pattern that reads `{name}` counts each value at 160 characters (80 kept, escaped). The runtime refusal of a pattern over 200 characters stays as a second guard.
- **`ct replay` takes a value from the run itself** (the newest run of the plan's addon in the fixture), else from the lines after the run's saved start position, else from the whole log.

## Non-Goals

- A retry timer while the card is closed.
