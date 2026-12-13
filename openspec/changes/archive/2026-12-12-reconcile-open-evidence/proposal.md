## Why

Two release checks accepted incomplete evidence (#520). A newer unreadable revision could hide a regression. An earlier pass hid a conflicting open attempt.

## What Changes

Require a finished match for each prediction and include conflicting open attempts. Direct the player back to an open conflict before offering a new import.

## Capabilities

### Modified Capabilities

- `drift-evidence` checks finished and open attempts together.
- `addon-verification` gives open conflicts priority during handoff.

## Impact

Strict evidence mode, verification report format 3 and generated review instructions. Ordinary scoring stays unchanged.
