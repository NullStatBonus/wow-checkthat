## Why

Both client inventories contain unimplemented Lua library methods. Forever sparse table counts also return the wrong number of values (#766).

## What Changes

Install census-listed methods before loading UI source and verify their behavior with targeted inputs.

## Capabilities

### Modified Capabilities

- offline-entry-runner

## Impact

Level 9 game data, defaults and focused tests.
