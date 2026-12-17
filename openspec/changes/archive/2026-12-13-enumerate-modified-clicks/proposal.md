## Why

Binding enumeration and side-specific Meta queries are missing even though the harness stores held keys and modified clicks (#797).

## What Changes

Read modified click declarations from the selected client XML. Keep equivalent packaged defaults and use the existing held-key state for Meta.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supports ordered modified click queries and Meta input at level 9.

## Impact

Both level 9 clients. No input automation or new fixture fields.
