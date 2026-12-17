## Why
Late-loaded mixins inherit a wrapped callback function. Its file location hides the original source and leaves packaged rows without working registration.

## What Changes
Record original callback identities during inspection. Generate verified inheritance for matching methods and remove redundant manual bindings.

## Capabilities
### Modified Capabilities
- offline-entry-runner

## Impact
Offline source inspection, inheritance manifests, bank and reputation fixtures. No shipped code.
