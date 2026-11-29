## Why

Two issues are left open on the plan format. #67 shipped four of six read-only state probes in 1.1.0; `bind-location` and `in-combat` are missing. #225 found two limits while testing an addon plan: an entry `call` works only on an auto step, so a step the player judges cannot also prove the addon's own answer, and a check cannot refer to a value an earlier step matched, so a plan accepts any value where it should accept the same one.

## What Changes

- Two state probes: `bind-location` reads `GetBindLocation()` (text, cut to 80 characters) and `in-combat` reads `InCombatLockdown()` (true or false). Both read through `Core/Adapter.lua` in `pcall`; a missing, raising or secret answer reads nil, and the check is unverified.
- A player step (not `auto`) may hold `call`. The entry runs once when the step opens, as on an auto step, and its fact is judged with the step's other checks when the player gives a result.
- A `log` check with a `pattern` may give `capture: <name>`. When the check passes in a recorded result, the value its pattern captured on the last matching line is kept on the attempt (`captures`). A later step's check reads it as `{name}` in `equals`, `contains`, `pattern` (escaped) or `value`. Values are scoped to the run and survive `/reload`. A check that reads a capture no step took is unverified.
- Plan revision 4 (`Plan.REV`, `PLAN_REV`, `PLAN_NEEDS`): `ct compile` writes `needs: 4` for a plan that uses either probe, a call on a step that is not auto, or `capture`. A plan that uses none compiles as before.
- Run record `formatRev` 8: the optional `captures` key on an attempt.
- The tools: `ct validate` and the schema check `capture`; `replay-flow` (`tests/replay.lua`) writes the filled line; `ct replay` carries captured values from step to step; `ct lines` looks for the literal part of a line that holds `{name}`.

## Capabilities

### Modified Capabilities
- `test-plan-format`: two probes, `call` on a player step, `capture` and `{name}`, plan revision 4.

## Impact

`CheckThat/Core/Adapter.lua`, `CheckThat/Model/{Plan,Evidence,Run,App}.lua`, `tools/ct.py`, `tools/replay_sv.lua`, `tests/replay.lua`, both schemas, docs, `plans/checkthat-1.1-probes-captures.yaml`.
