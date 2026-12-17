## Why
Era bank controls lacked four engine calls. Additional inbound messages and minimap listeners could not exercise their normal paths.
## What Changes
Reuse bank state, route typed incoming packets and signal minimap changes.
## Capabilities
### Modified Capabilities
- offline-entry-runner
## Impact
Level 9 fixtures, integration doc 63 and event probe.
