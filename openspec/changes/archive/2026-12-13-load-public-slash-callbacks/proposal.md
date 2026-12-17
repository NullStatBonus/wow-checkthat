## Why
Blizzard moves public command handlers to a proxy. Direct iteration misses them (#787). Stock pet commands expose gaps in empty argument parsing and dismissal (#788).

## What Changes
Resolve reviewed callbacks after other providers, preserve existing registrations and correct the two shared engine behaviors.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` resolves captured public command handlers in level 9 source runs.

## Impact
Trusted offline tests only. Plan validation and live commands stay unchanged.
