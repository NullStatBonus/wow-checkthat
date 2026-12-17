## Why

Both builds return placeholder timers. A nonempty zero tuple can keep the stock timer loop running indefinitely (#806).

## What Changes

Allow timed aura scenarios to specify a power bar. Expose ordered timer data, texture lookup and update events to addons and the existing stock manager.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supports optional aura power bar timers at level 9.

## Impact

Both client profiles, the character state model and integration guide revision 33. No addon changes.
