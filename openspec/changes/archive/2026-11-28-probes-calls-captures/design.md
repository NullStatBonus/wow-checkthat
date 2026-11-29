## Context

The state probes follow the path of the four 1.1.0 probes: `Plan.PROBES`, `Evidence.Probe`, `GAME_READ` (a nil answer is unverified with every operator), the schema enum and `Adapter.Env()`. The entry dispatcher (`Model/Entries.lua`) already runs in `pcall`, outside combat, once per attempt.

## Decisions

- **`in-combat` has its own adapter read.** `env.InCombatLockdown` reads a missing or raising function as in combat, which is right for a guard and wrong for a probe. `env.InCombat` answers nil then, so a probe never guesses. `bind-location` reads `env.BindLocation`, nil for an answer that is not text.
- **`bind-location` saves `observed` with a failed check.** It is the name of an inn's zone, not a personal value, and it is listed nowhere else. The start screen does not list it: it reads no addon variable.
- **A player step's call runs when the attempt opens.** That is the same moment as an auto step, so the card shows the fact as met before the player decides. A reload that keeps the attempt open does not call again.
- **Only names the plan captures are placeholders.** Any other `{text}` stays literal, so a plan without `capture` is unchanged, byte for byte, in the game and in the tools.
- **The value is the first capture on the last matching line.** The last line is the newest one in a window that can hold several. A pattern with no capture keeps the whole match. Only a line `Pattern.Find` already matched in its step budget is matched again with `string.match`, so the second match cannot be slower than the first.
- **Values live on the attempt, not on the run.** `Run.Captures` reads the latest attempt with a result of each step, in run order. Undo removes the attempt and so the value; nothing needs cleaning up, and a run from before this change has none.
- **A value in a pattern is escaped; a whole `value: '{name}'` reads as a fact value.** A captured `5102` then compares with a fact `5102` as a number.
- **Validation:** a name is a letter then letters, digits or `_`, at most 32; `capture` needs a `log` check with a `pattern`, no `absent` and no `count`; a name is captured once in a plan; only a later step reads it.

## Non-Goals

- Capture from a fact, a state probe or a sequence item. A plan can match the fact line with a `log` pattern instead.
- Placeholders in step text the player reads.
