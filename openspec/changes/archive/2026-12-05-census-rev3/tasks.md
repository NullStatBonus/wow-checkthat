## 1. Census

- [x] 1.1 `Adapter.CensusReturns`, `CensusCVarDefaults`, `CensusFonts`, `CensusQualityColors`; `tests/test_adapter.lua`.
- [x] 1.2 `Census.RETURNS`, `Census.LOWER_TABLES`, rev 3 keys and log line; `tests/test_census.lua`.

## 2. Tools and fake client

- [x] 2.1 `ct census` manifest rev 3 keys; `client_slice.game_data`; `tools/test_ct.py`.
- [x] 2.2 Harness reads `returns`, `cvars`, `fonts`, `qualityColors` from the slice at level 8; `tests/test_level8.lua`.

## 3. Release

- [x] 3.1 Docs: features, maintaining, contracts, test-plan §7.
- [x] 3.2 Version 1.2.0 in both TOCs and `docs/agent-integration.md`; `CHANGELOG.md`.
- [ ] 3.3 In game: take a 1.2.0 census on Era and Forever, slice it, commit the slices (test-plan §7).
