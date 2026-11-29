## Why

Two gaps in the offline tools, found while checking three addons against the agent integration contract:

- #338: when `offline.toc` (or `offline.tocs.<client>`) does not resolve under `--addons`, `ct offline` loads with no TOC and fails every group with "savedVariables names <Var>, which the TOC does not declare", and the Forever case reports interface 11509. Nothing says the path is wrong.
- #339: `ct test` offers `checkThat = "early"`, `"late"` and `"missing"`. An addon cannot test its guard for one function a tester's older CheckThat lacks (`Commands` came in API 4, `OnRun` in 3), which the contract asks it to guard by name.

## What Changes

- `ct offline` (and `ct drift`, which runs the same block) exits 2 with `offline.toc <path> was not found under --addons <dir>` before the runner starts.
- `ct test` accepts `checkThat = { api = n }`: CheckThat's real API with only the functions of levels 1 to `n`, and `API_VERSION` `n`. The runner keeps the level of each function in `Runner.API_SINCE`.
- `docs/agent-integration.md` (raised to doc 4) names the option in Tests and Upgrades and says that a name longer than 32 characters, as well as one with `.` or `!`, gets `false` from `Report`, `Entry`, `OnRun` and `ActiveRun` but not from `Commands` (#337). Its drift test checks the API table's "Since api" column against `Runner.API_SINCE`.

## Capabilities

### Modified Capabilities
- `offline-entry-runner`: the offline command's TOC check and the `ct test` `checkThat` option.

## Impact

`tools/ct.py`, `tools/entry_runner.lua`, `tools/addon_test.lua`, `tools/test_ct.py`, `docs/addon-tests.md`, `docs/offline-and-recordings.md`, `docs/agent-integration.md`. Tools and docs only: no addon code, no version bump. Existing `checkThat` values and plans keep working.
