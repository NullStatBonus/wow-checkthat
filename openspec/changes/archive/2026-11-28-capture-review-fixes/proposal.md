## Why

A review of the #225 work found gaps: a call refused in combat was never retried in its attempt, captured values came from attempts without a pass, a filled value always read as a number or boolean, a filled pattern could pass the 200-character limit, and the login self-check called player steps.

## What Changes

- A call refused in combat runs again in the same attempt once combat ends (`callWait` on the attempt).
- Only a step whose result is pass or partial gives its captured value, from the attempt that holds it.
- A filled value compares as the type of what the check reads.
- Validation refuses a pattern that reads a capture and could pass 200 characters once filled.
- The login self-check calls auto steps only and skips a step that reads a captured value.

## Capabilities

### Modified Capabilities
- `test-plan-format`: the call and capture requirements.

## Impact

`CheckThat/Model/{App,Run,Evidence,Plan,Entries}.lua`, `tools/ct.py`, `tools/replay_sv.lua`, the run-results schema, docs, `plans/checkthat-1.1-probes-captures.yaml`.
