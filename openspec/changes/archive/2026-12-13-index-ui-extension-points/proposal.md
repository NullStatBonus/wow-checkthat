## Why

Both client sources explicitly identify empty methods that derived mixins should supply. Per-method maintenance repeats this information and leaves false gaps (#794).

## What Changes

Index explicit extension instructions once per source tree. Verify installed methods against their declaring file, line and bytecode before observing direct calls.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` recognizes explicitly documented Blizzard mixin extension points.

## Impact

Optional UI source at level 9, direct default reports and inventory classification.
