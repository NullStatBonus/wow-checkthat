## 1. Escapes (#375)

- [x] 1.1 `tools/lua51_check.lua`: report unknown escapes, `M.isWarning`, `M.fixText`.
- [x] 1.2 `tools/entry_runner.lua` `compileToc`: warnings do not fail the load; the file loads from `fixText`; result `warnings`.
- [x] 1.3 Tests: `tests/test_lua51.lua`, `tests/test_entries.lua` with fixture `Escapes.toc` (broken `isWarning` fails it).

## 2. Answered nothing (#372)

- [x] 2.1 `tests/harness.lua`: the stub calls `st.onEmpty`; `H.recordEmptyCalls` attributes calls to the addon folder, test code left out, lost tail-call frames counted.
- [x] 2.2 Runner result `emptyCalls`; `tools/addon_test.lua` merges them and the warnings.
- [x] 2.3 `tools/ct.py`: report in `ct test` and `ct offline`; `ct recordings --suggest`.
- [x] 2.4 Tests: `tests/test_entries.lua` (counts, args, mocks, hook file; broken source filter fails it), `tools/test_ct.py` `EmptyCalls` and `ct test` output.

## 3. Docs

- [x] 3.1 `docs/offline-and-recordings.md`, `docs/addon-tests.md`, `docs/commands.md`, `docs/troubleshooting.md`.
