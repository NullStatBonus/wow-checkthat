## Why
Both clients lack party lock and role restriction queries used by the dungeon finder. Era also lacks the corresponding role status and eligibility queries.

## What Changes
Share existing character providers and expose per-member and per-role restrictions.

## Capabilities
### Modified Capabilities
- offline-entry-runner

## Impact
Level 9 scenarios, integration contract and tests for #821.
