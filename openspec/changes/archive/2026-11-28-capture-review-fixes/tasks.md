## 1. Fixes

- [x] 1.1 Retry a call refused in combat (`callWait`), auto and player steps; tests in `test_entry_api` and `test_replay`.
- [x] 1.2 Captures from pass or partial only; tests in `test_run`.
- [x] 1.3 Filled values compare by the target's type; tests in `test_evidence`.
- [x] 1.4 Pattern limit with filled values; tests in `test_plan`, `test_evidence`, `tools/test_ct.py`.
- [x] 1.5 Login self-check: auto steps only, skip steps that read captures; tests in `test_selfcheck`.
- [x] 1.6 `ct replay` reads the run's own value; plan reorder and locale-neutral check.
