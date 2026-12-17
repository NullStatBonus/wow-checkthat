## Why

Widget and player interaction queries still return generic answers after state changes.

## What Changes

Read frame state and simulate group, chat and spell interactions in the offline client.

## Capabilities

### Modified Capabilities

- `offline-entry-runner`: Resolve level 9 widget queries and player interactions.

## Impact

Fake client and targeted tests on both clients.
