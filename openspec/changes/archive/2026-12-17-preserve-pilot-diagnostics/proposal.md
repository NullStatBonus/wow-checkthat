# Proposal

## Why

The copied RowCheck gate (#992) blocked the diagnostic guide even when every fault exposed the intended failure and only the original defaults remained.

## What Changes

Distinguish faults that rely on the same assumptions from faults that survive or introduce another blocker. Keep verification strict.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `addon-verification` supports focused diagnosis for a copied pilot.

## Impact

Offline handoff and fault reporting only.
