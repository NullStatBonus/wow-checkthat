## Why

The loaded Lua report misses binding scripts and unloaded source. Movement, vehicle and profile calls cannot drive related state, and several stock functions are absent from the loader.

## What Changes

Cross-reference all unresolved entries against Lua definitions and binding callers. Use existing state to handle input, seat changes and profile edits. Load stock button pulse and combat menu code. Recognize documented extension hooks.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supplies additional transitions and source evidence.

## Impact

Offline level 9 and developer reports only. Refs #547, #606, #617, #774, #824, #841, #842.
