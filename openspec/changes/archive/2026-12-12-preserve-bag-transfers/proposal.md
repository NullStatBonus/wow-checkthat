## Why

Automatic bag placement duplicates items and hides source updates (#544).

## What Changes

Move stacks intact, notify affected bags and reject stale cursor operations.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` – preserve inventory during level 9 cursor transfers.

## Impact

Offline tests only.
