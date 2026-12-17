## Why
Frozen tables pass through the harness without a marker or mutation checks.

## What Changes
Track frozen table identity and compare shallow snapshots in clean checks.

## Capabilities
### Modified Capabilities
- offline-entry-runner

## Impact
Both level 9 clients. The freeze operation stays defaulted.
