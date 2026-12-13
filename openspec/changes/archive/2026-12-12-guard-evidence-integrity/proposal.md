## Why
A retained passing revision could hide a second copy with a different verdict (#541). A broken refusal index could hide a newer unreadable result (#542).

## What Changes
Count revision collisions in both release checks. Preserve the newest refusal, reject unreadable indexes and replace the file atomically. Direct the handoff to evidence review when the folder is unreliable.

## Capabilities
### Modified Capabilities
- `drift-evidence` requires unambiguous stored evidence.

## Impact
Evidence collection, import, status, drift, verification and author documentation. Existing result files and addon behavior are unchanged.
