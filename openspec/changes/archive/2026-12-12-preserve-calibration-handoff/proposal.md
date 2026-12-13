## Why

Closing a matching run on a different probe build made the guide ask for the same actions again (#525).

## What Changes

Distinguish collected results awaiting calibration from checks a player still needs to perform.

## Capabilities

### Modified Capabilities

- `addon-verification` retains finished matches in the handoff across client build drift.

## Impact

Python verification report and player guide. No addon or saved data changes.
