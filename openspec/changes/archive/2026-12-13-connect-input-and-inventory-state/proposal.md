## Why

Stock UI and addons can request camera changes or inspect gear and cursor state while level 9 still answers with stubs (#767).

## What Changes

Use existing character, device, equipment, macro and CVar state for the missing engine calls.

## Capabilities

### Modified Capabilities

- offline-entry-runner

## Impact

Both level 9 clients and their targeted tests.
