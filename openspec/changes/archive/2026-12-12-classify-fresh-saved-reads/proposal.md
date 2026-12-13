## Why
#498 records a false PARTIAL result for initialization of a fresh database.
## What Changes
Identify observed initializations while preserving raw nil reads.
## Capabilities
### New Capabilities
- `fresh-saved-reads` separates first use from unknown globals in confidence.
### Modified Capabilities
None.
## Impact
Test runner, harness, reports and author documentation.
