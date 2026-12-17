## Why

Custom dependencies may need a replay hook. The verifier omitted hooks and could accept a partial replay (#523).

## What Changes

Accept an explicit trusted hook path for full and focused verification. Require final passing results per selected client step.

## Capabilities

### Modified Capabilities

- `addon-verification` checks the final run records from both replays.

## Impact

Maintainer CLI, Lua replay, tests, author guide and integration contract doc 11.
