## Why
A Forever run recorded selection 12 at offset 191. The player passed it, but the plan expected 192. The game also reported repeated script execution warnings in the error handler during load.
## What Changes
Bound error handling, avoid an idle handler, record warning evidence, correct the pilot and replay the observed programmatic click order.
## Capabilities
### New Capabilities
- `forever-run-diagnostics` covers the Forever 71346 observations.
### Modified Capabilities
None.
## Impact
CheckThat error capture, RowCheck plan, fake button behavior, tests and guides.
