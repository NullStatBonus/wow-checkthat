## Why
A configured but unusable UI source can silently yield HIGH confidence. Addon tests also lose the source error flag between Lua and Python and misreport the failure as an unmodeled API.

## What Changes
Expose minimum installed Blizzard Lua name counts per client in level 9 confidence and JUnit. Limit confidence to PARTIAL for zero installations and preserve runtime errors across tests.

## Impact
Author tooling, reporting, skill instructions and documentation. Packaged-only runs keep their existing behavior.
