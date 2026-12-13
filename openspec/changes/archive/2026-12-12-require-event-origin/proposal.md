## Why

A test could synthesize the recovery event instead of exercising combat exit (#527). The static coverage probe labeled even absent event names as measured (#528).

## What Changes

- Let authors constrain the origin of each required delivery while retaining plain event names.
- Apply origin checks to examples and seeded controls.
- Separate static event catalog membership from lifecycle support and observed scenario deliveries.

## Capabilities

### Modified Capabilities

- `scenario-coverage` distinguishes injected events, simulator deliveries and static catalog entries.

## Impact

The test runner, verifier, coverage tool, example scenarios, seeded controls and author documentation change. No game code changes.
