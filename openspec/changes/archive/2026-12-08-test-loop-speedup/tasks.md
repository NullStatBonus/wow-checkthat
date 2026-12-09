## 1. Python test suite & Makefile build

- [x] 1.1 Cache a template git repository per worker in `tools/test_gates.py` (`Repo`), split `Hook` into six smaller test classes, and reuse one verified `gates.check` per `HookMoves` Cartesian test.
- [x] 1.2 Switch `Makefile` `build` to incremental file targets (`build/%.ct` and `build/keepthat.ct`).

## 2. Fake-client caches & workflow docs

- [x] 2.1 Persist `templateCache` across `loadfile()` passes in `tests/fake_uisource.lua` with `wanted` in the cache key, and add a test.
- [x] 2.2 Reuse the cached `lowered` map in `GetCVarDefault` in `tests/fake_defaults.lua`.
- [x] 2.3 Update `CLAUDE.md` so `verifier` (`make verify`) runs once after archive.

## 3. Verification

- [x] 3.1 Run `openspec validate --strict`, focused tests (with break-and-restore checks), and measure before/after timings of `make build` and `make test-py-fast`.
