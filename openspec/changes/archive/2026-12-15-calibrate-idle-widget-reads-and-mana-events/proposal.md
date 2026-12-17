## Why
Two widget getters relied on typed defaults despite separate W23 measurements. Mana changes had no dedicated callback.

## What Changes
Use W23 for idle widget reads and compare plain Frame against separate live inventory captures. Notify listeners when mana changes.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` handles measured idle reads and mana transitions.
- `scenario-coverage` reports provenance and observes a mana event.

## Impact
Level 9 widgets, unit snapshots, observer, comparison status, documentation and tests.
