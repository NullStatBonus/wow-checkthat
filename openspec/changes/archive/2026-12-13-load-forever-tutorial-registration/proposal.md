## Why
Forever startup calls a missing watcher registration function even with the vendor unavailable (#785). Both clients reject the first account tutorial completion flag (#786).

## What Changes
Load the stock definitions on the existing class factory, keep vendor interactions deferred and support independent account flags.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` handles tutorial registration and independent completion flags.

## Impact
Level 9 simulation, source startup and inventory scope. No changes to the addon or saved data.
