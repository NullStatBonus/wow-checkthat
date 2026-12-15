## Why
Addon global lookups can drift after a global assignment. Several client reads and stock panel loaders lack providers.

## What Changes
Bind addon environments at setup. Use the Forever bootstrap files and explicit per-client fixtures.

## Capabilities
### Modified Capabilities
- offline-entry-runner

## Impact
Level 9 client providers, targeted tests and author documentation.
