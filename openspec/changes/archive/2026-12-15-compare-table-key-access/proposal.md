## Why
Both clients expose a table security option, but the native errors for ordinary and raw accesses have no paired observations (#864).

## What Changes
Add an isolated, manual CTProbe command and compare its operation flags against the same probe in the offline client.

## Impact
Developer tooling only. No change to automatic scans, measurements or release credit.
