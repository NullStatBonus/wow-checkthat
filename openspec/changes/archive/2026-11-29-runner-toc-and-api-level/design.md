## Decisions

- **Level map in the runner.** `Runner.API_SINCE = { Report = 1, Entry = 2, OnRun = 3, ActiveRun = 3, Commands = 4 }` lives in `tools/entry_runner.lua`, so no addon code changes. A test fails when `Facts.API()` has a function the map lacks, and when the contract's "Since api" column differs from it.
- **`{ api = n }` loads early.** The option is about which functions exist, not when the global appears. A table with any other key, or an `n` that is not a whole number from 1, fails the file; an `n` above CheckThat's `API_VERSION` fails the test with the highest level.
- **Missing TOC checked in ct.py.** `offline_plan` already resolves and confines the path, so it also checks that the file exists, naming the key (`offline.toc` or `offline.tocs.<client>`).
- **Contract text, not code, for #337.** `Commands` follows the plan's name rule (`Plan.ADDON_NAME`, up to 64 characters with `.` and `!`) because it feeds a plan's Run buttons. The contract documents that instead of narrowing `Commands`.

## Non-Goals

- A stamp check in `ct validate` (#336).
