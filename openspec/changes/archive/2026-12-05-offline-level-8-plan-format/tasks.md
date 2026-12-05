## 1. Format

- [x] 1.1 `schema/test-plan.schema.json`: `level` enum 1 to 8 and its description.
- [x] 1.2 `tools/entry_runner.lua`: `Runner.LEVEL = 8`; `tests/test_entries.lua` names level 9 as the unknown level.
- [x] 1.3 `tools/ct.py`: `OFFLINE_LEVEL_WARNING` names level 8; `tools/test_ct.py` checks the schema, the runner and the warning agree.
