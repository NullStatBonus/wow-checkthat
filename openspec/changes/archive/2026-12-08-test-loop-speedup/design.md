## Context

`make test-fast` and `make verify` run on every change. Profiling shows `make test-py-fast` spends 136s at 154% CPU on an 8-core machine because `test_gates.Hook` is a single class taking 154s on one worker while `Repo.__init__` spawns ~10 git subprocesses 77 times and `HookMoves` runs 206 `conftest` subprocesses over identical clean repos. `make build` unconditionally runs 21 sequential `ct.py compile` processes (2.6s). `CLAUDE.md` also places `make verify` before archive, which invalidates `build/verify.json` and forces a second full run.

## Goals

- Cut `make test-py-fast` wall-clock time dramatically by caching a template git repository in `tools/test_gates.py`, splitting `Hook` across multiple test classes, and removing redundant `conftest` invocations in `HookMoves` Cartesian loops.
- Make `make build` incremental so unchanged plans skip recompilation.
- Fix the broken `templateCache` in `tests/fake_uisource.lua` and the O(N) CVar scan in `tests/fake_defaults.lua`.
- Run `make verify` once per change by updating `CLAUDE.md` to run `verifier` after archive.

## Non-Goals

- Fake client bank modeling stays in #412.
- Claude Code hook limits stay in #458.

## Decisions

- `Repo` in `tools/test_gates.py` builds one template git repository lazily per process (cleaned up via `atexit`), then `shutil.copytree` copies it into each test's temp directory. Every test still gets an isolated repository and `GATE_BASE` pointing at its own base commit.
- `test_gates.Hook` is split into focused `unittest.TestCase` subclasses (`HookParser`, `HookStaging`, `HookStamp`, `HookMoves`, `HookHandoff`, `HookPolicy`) with zero test deletions or behavior changes, so `tools/run_py_tests.py` balances them across 8 workers. In `HookMoves`'s three Cartesian-product tests over `moved_repo()`, `gates.check` is verified once against real `conftest` and then patched to `(0, "", "")` so all 206 command/mode/event combinations still exercise `gates.hook` without spawning 203 identical `conftest` runs.
- `Makefile` `build` depends on explicit `build/<plan>.ct` targets with pattern rules `build/%.ct: plans/%.yaml tools/ct.py schema/test-plan.schema.json` and `build/keepthat.ct: tests/fixtures/keepthat.yaml tools/ct.py schema/test-plan.schema.json`.
- `tests/fake_uisource.lua` stores `templateCache` in `package.loaded["checkthat.uiSourceTemplates"]` and includes the sorted `wanted` keys in the cache key so distinct wanted sets never collide.
- `tests/fake_defaults.lua` builds `lowered` via a shared helper `loweredMap()` used by both `GetCVar` and `GetCVarDefault`.
