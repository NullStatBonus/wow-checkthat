## 1. Offline TOC check (#338)

- [x] 1.1 `offline_plan` exits 2 when the TOC file is not there, naming the key, the path and `--addons`; test in `tools/test_ct.py`.

## 2. Older CheckThat API in ct test (#339)

- [x] 2.1 `addon_test.lua` accepts `checkThat = { api = n }` and refuses other shapes.
- [x] 2.2 `entry_runner.lua` trims the real API to level `n` with `Runner.API_SINCE` and sets `API_VERSION`; tests in `tools/test_ct.py`.

## 3. Docs (#337)

- [x] 3.1 `docs/addon-tests.md`, `docs/agent-integration.md` (Tests, the name rule), and the drift test for "Since api".
