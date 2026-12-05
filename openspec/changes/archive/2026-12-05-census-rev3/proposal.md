## Why

Offline level 8 (#370) answers many client functions with chosen values: CVar defaults from a short built-in list, a 1920x1080 screen, quality colours from the wiki. The same values are measurable in game and are the same for every player (#369). OPie also needs `rtable`, which the census skips because its name starts lower case.

## What Changes

- `/ct census` (rev 3) also records, at the end of the walk: the no-argument answers of a closed list of functions (platform, build, region, screen size and scale, level limits, game mode), every console variable's default (never the player's value), each font object's font, the item quality colours 0 to 8, and the `rtable` table. Private text is left out as for every census value.
- `ct census` writes the rev 3 keys to the manifest; `tools/client_slice.py` carries them to `tools/clients/<client>.json`.
- Offline level 8 answers with the measured values where the slice has them; they win over the chosen ones.
- Release 1.2.0.

## Capabilities

### Modified Capabilities

- `client-census`: a rev 3 requirement.

## Impact

`CheckThat/Core/Adapter.lua` (four guarded reads), `CheckThat/Model/Census.lua`, `tools/ct.py`, `tools/client_slice.py`, `tests/harness.lua`, `tests/fake_defaults.lua`, docs. Additive: readers ignore keys they do not know; a rev 2 census and slice work as before. The committed slices gain the keys after a 1.2.0 census is taken in game (a manual step in the PR).
