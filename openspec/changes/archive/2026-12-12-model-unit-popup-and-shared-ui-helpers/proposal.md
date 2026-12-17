## Why

The packaged level 9 client lacks shared unit menu methods and several helpers used by two addon families. The local UI tree can mask these gaps.

## What Changes

- Provide menu registration, button inheritance, inline groups and description callbacks.
- Model floating chat controls, tooltip and dropdown helpers, binding labels, numeric settings, scrolling and formatting.
- Compare packaged getter values and return counts against both UI trees.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` adds observable UI behavior at level 9.

## Impact

Offline fixtures, tests, probe attribution and documentation. No change to the shipped addon or saved formats.
