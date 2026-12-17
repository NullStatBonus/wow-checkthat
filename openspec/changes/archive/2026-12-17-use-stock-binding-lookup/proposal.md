## Why
The character provider overrides stock binding lookup and drops ordinary keyboard input. Missing settings and unavailable expansion caps also return incorrect fallback values (#940, #941).

## What Changes
Restore the stock alias on both pins. Share input lookup without UI source. Preserve missing boolean settings and measured expansion caps.

## Impact
Offline level 9, calibration tests and contract notes. No new player actions.
