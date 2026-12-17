## Why

A level 9 test can earn HIGH after an addon returns an unsupported answer. LuaJIT discards the tail caller. The runtime gap trace can also miss calls the confidence report caught (#975).

## What Changes

Retain the actual test callback target across table dispatch and protected calls. Share recovered addon origins with the diagnostic trace.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` preserves attribution across test callbacks.

## Impact

The offline test runner, harness, tests and author documentation change. Client models and coverage classifications stay unchanged.
