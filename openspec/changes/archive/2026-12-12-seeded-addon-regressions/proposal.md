## Why
#495 asks which known addon failures the offline environment catches on each client.
## What Changes
Add a hermetic behavioral corpus with clean controls and isolated seeded changes. Keep static scans separate.
## Capabilities
### New Capabilities
- `seeded-regressions` reports defect detection by case and client.
### Modified Capabilities
None.
## Impact
Fixtures, maintainer tooling, CI tests and documentation.
