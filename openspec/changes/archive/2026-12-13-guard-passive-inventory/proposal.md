## Why

An expanded inventory crashed Classic Era during a native call. The crash trace named only the local function variable.

## What Changes

Keep the 352-query catalog, verify actual dispatch against both prior captures, and retain the current query name and index on the Lua stack.

## Capabilities

### Modified Capabilities

- `client-probe` guards the passive inventory against unreviewed expansion.

## Impact

Development CTProbe and offline tests only. Refs #547, #680, #843, #844.
