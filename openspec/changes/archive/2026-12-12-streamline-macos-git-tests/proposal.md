## Why
Repeated Git startup dominates two gate tests on macOS (#499). The same two cases ran in 17.45 seconds through the launcher and 7.55 seconds with the selected executable.

## What Changes
Resolve the Apple Git launcher once during gate test setup and retain its helper directory. Restore the worker environment after the module.

## Capabilities
### Modified Capabilities
- `test-execution` preserves Git selection while reducing test startup cost.

## Impact
Gate tests and maintainer documentation only. Production gates, policy and addon packaging remain unchanged.
