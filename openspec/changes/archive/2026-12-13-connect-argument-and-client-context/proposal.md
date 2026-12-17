## Why

Tooltip arguments and frame creation traces lose information. Addons cannot exercise locale, level and targeting branches through the existing fixture state.

## What Changes

Provide argument mapping, copy and table operations. Share source exclusions between widgets and direct calls. Connect unit history, locale, language and level fixtures.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supports additional client state queries and Lua primitives.

## Impact

Offline level 9 only. Refs #547, #598, #602, #626, #635, #639, #640, #766.
