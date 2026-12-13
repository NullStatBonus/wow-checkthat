## Why

Blizzard benchmark loops skip addon code when MeasureCall is a stub (#792).

## What Changes

Run callback measurements, track nested event snapshots and recognize reviewed empty benchmark hooks on Era and Forever.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supports measured calls in level 9.

## Impact

Offline profiler, stock benchmark execution, coverage inventory and documentation.
