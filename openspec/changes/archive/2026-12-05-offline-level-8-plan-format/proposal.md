## Why

Offline level 8 (#367, #368, #370, #371, #374) gives the fake client typed widget methods, dependencies, TOC conditions, XML frames and default answers. A plan opts in to a stricter fake client by its `offline.level` (AGENTS.md, Compatibility), so the plan format must accept `level: 8` before the runner can read it.

## What Changes

- `schema/test-plan.schema.json`: `offline.level` accepts 1 to 8; its description names what level 8 adds.
- `tools/entry_runner.lua`: `Runner.LEVEL = 8` (the schema test requires the schema's newest level to be the runner's). The level 8 answers come with the next change (`offline-level-8`); here level 8 answers as level 7.
- `ct.py offline`: the no-level warning says to add `level: 8`.

## Capabilities

### Modified Capabilities

- `test-plan-format`: the offline block's `level` is 1 to 8.

## Impact

Additive: every plan that validated before still validates and runs as before. No CheckThat/ change.
