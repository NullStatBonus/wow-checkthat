## Why

`make test-fast` currently takes ~2m 55s because `test_gates.Hook` runs ~70+ tests serially on a single core (153.9s alone while 7 cores sit idle), `test_gates.Repo` re-initializes a git repository from scratch 77 times, `HookMoves` runs 206 redundant `conftest` subprocesses on the same clean repository, and `make build` recompiles all 21 `.ct` plans sequentially on every run. In addition, `CLAUDE.md` schedules `make verify` before archive (invalidating the stamp and forcing a second full run), `tests/fake_uisource.lua` loses its template cache across `loadfile()` passes, and `tests/fake_defaults.lua` linearly scans ~1,800 CVars in `GetCVarDefault`.

## What Changes

- Cache an initialized template git repository per worker in `tools/test_gates.py` (`Repo`), split `Hook` into six smaller test classes so `tools/run_py_tests.py` distributes them across cores, and reuse one verified `gates.check` result per `HookMoves` Cartesian-product test.
- Replace the `.PHONY` 21-plan shell loop in `Makefile` (`build`) with incremental Make file targets (`build/%.ct` and `build/keepthat.ct`).
- Persist `templateCache` across `loadfile()` passes in `tests/fake_uisource.lua` (keyed by folder, client, and wanted set) and reuse `GetCVar`'s `lowered` table in `GetCVarDefault` (`tests/fake_defaults.lua`).
- Update `CLAUDE.md` so `verifier` (`make verify`) runs once after archive (before commit/push), avoiding a redundant full run.

## Capabilities

### Modified Capabilities

None (build, test runner, and workflow performance improvements with no contract or spec changes).

## Impact

- Development tooling, tests, `Makefile`, and `CLAUDE.md` only; no files under `CheckThat/` change (no addon version bump).
