## Why

Both source inventories omit settings overrides and notification pools. A failed client override can change a fallback method. Lua-created template instances lose their XML size (#758).

## What Changes

Load selected overrides, isolate client patches and reuse existing notification templates. Load Forever battleground and follower helpers. Apply inherited sizes when templates create frames.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` applies level 9 template sizes and isolates client override files.

## Impact

Offline harness, local UI loader and fixtures. No addon or plan format changes.
