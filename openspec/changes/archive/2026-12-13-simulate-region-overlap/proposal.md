## Why

A default false intersection misses overlapping map pins. Layout setters, delegated drags and scripted focus need observable results in offline tests.

## What Changes

Use scaled widget geometry, stored flags and script dispatch at level 9. Model drag transfer and abort during the existing synchronous drag.

## Capabilities

### Modified Capabilities

- offline-entry-runner

## Impact

Offline simulator, coverage tests and documentation only.
