## Why

A partial import can make older API answers appear current (#518).

## What Changes

Preserve each selected answer's source build and check it during verification.

## Capabilities

### Modified Capabilities

- `addon-verification` checks the origin of calls the addon uses.

## Impact

The offline data and verification report use additive format 2 fields. No game changes.
